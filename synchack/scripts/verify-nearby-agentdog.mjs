import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { randomBytes } from 'node:crypto'
import { once } from 'node:events'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { createServer } from 'node:net'
import { homedir, tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { setTimeout as sleep } from 'node:timers/promises'

const runtime = process.env.INVARIANT_VERIFY_RUNTIME ?? fileURLToPath(new URL('../', import.meta.url))
const root = realpathSync(mkdtempSync(join(tmpdir(), 'invariant-nearby-check-')))
const children = []
const discoveryPort = String(40000 + Math.floor(Math.random() * 10000))
const reservation = createServer().listen(0, '127.0.0.1')
await once(reservation, 'listening')
const dogURL = `http://127.0.0.1:${reservation.address().port}`
await new Promise(resolve => reservation.close(resolve))

async function until(label, attempt, timeout = 32_000) {
  const end = Date.now() + timeout
  while (Date.now() < end) {
    const result = await attempt()
    if (result) return result
    await sleep(220)
  }
  throw new Error(label)
}

async function start(name, script, extra) {
  const ready = join(root, name + '.ready')
  const child = spawn(process.execPath, ['client-core/' + script], {
    cwd: runtime, env: { ...process.env, ...extra, INVARIANT_DISCOVERY_PORT: discoveryPort,
      [name === 'host' ? 'INVARIANT_NATIVE_READY' : 'INVARIANT_COMPANION_READY']: ready },
    stdio: ['pipe', 'ignore', 'inherit'],
  })
  children.push({ child, exit: once(child, 'exit') })
  return until(name + ' did not start', () => {
    assert.equal(child.exitCode, null, name + ' exited')
    return existsSync(ready) && readFileSync(ready, 'utf8')
  })
}

try {
  const hostHome = join(root, 'host')
  const clientHome = join(root, 'client')
  const hostFiles = join(root, 'host-files')
  const clientFiles = join(root, 'client-files')
  for (const dir of [hostHome, clientHome, hostFiles, clientFiles]) mkdirSync(dir, { mode: 0o700 })
  const config = process.env.INVARIANT_TEST_AGENTDOG_CONFIG
    ?? join(homedir(), 'Library', 'Application Support', 'INVARIANT', 'SyncHack', 'agentdog.json')
  writeFileSync(join(hostHome, 'agentdog.json'), readFileSync(config), { mode: 0o600 })
  const token = randomBytes(32).toString('hex')
  const [hostPort, clientURL] = await Promise.all([
    start('host', 'invariant-native.ts', { INVARIANT_NATIVE_HOME: hostHome, INVARIANT_NATIVE_TOKEN: token,
      INVARIANT_AGENTDOG_URL: dogURL, INVARIANT_NATIVE_LOOPBACK: '0' }),
    start('companion', 'companion.ts', { INVARIANT_COMPANION_HOME: clientHome, INVARIANT_COMPANION_WORKSPACES: clientFiles }),
  ])
  const ui = new URL(clientURL)
  const auth = new URLSearchParams(ui.hash.slice(1)).get('t')
  assert.ok(auth)
  async function host(action, args = {}) {
    const response = await fetch(`http://127.0.0.1:${hostPort}/${action}`, {
      method: 'POST', headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
      body: JSON.stringify(args), signal: AbortSignal.timeout(35_000),
    })
    const reply = await response.json()
    assert.equal(response.status, 200, reply.error ?? action)
    return reply
  }
  async function client(action, args, expected = 200) {
    const response = await fetch(new URL('/api/' + action, ui), {
      method: 'POST', headers: { 'x-token': auth, 'content-type': 'application/json' },
      body: JSON.stringify(args), signal: AbortSignal.timeout(15_000),
    })
    const reply = await response.json()
    assert.equal(response.status, expected, reply.error ?? action)
    return reply
  }
  async function snapshot() {
    const response = await fetch(new URL('/api/events?t=' + auth, ui), { signal: AbortSignal.timeout(5000) })
    assert.equal(response.status, 200)
    const reader = response.body.getReader()
    try {
      const { value } = await reader.read()
      return JSON.parse(Buffer.from(value).toString().split('\n')[0].slice(6))
    } finally { await reader.cancel() }
  }
  const peer = await until('The host did not discover the companion', async () => (await host('nearby')).devices[0])
  await until('The companion did not discover the host', async () => (await snapshot()).nearby.length)
  const name = 'AgentDoG alpha check'
  const { id } = await host('create', { name, parent: hostFiles, agentdog: 'true' })
  const { code } = await host('invite', { id, peer: peer.id })
  const offer = await until('The companion did not receive the invitation', async () => (await snapshot()).inbox[0])
  assert.equal(offer.project, name)
  await client('accept', { id: offer.id, code: (code.startsWith('A') ? 'B' : 'A') + code.slice(1) }, 400)
  const joined = await client('accept', { id: offer.id, code })
  assert.equal(joined.id, id)
  await until('Both members must appear in the workspace', async () =>
    (await host('details', { id })).members.length === 2)

  const file = 'meeting-notes.md'
  const content = '# Team meeting\nSet the next review for Tuesday.\n'
  writeFileSync(join(hostFiles, name, file), content)
  const event = await until('AgentDoG did not assess the synthetic change', async () =>
    (await host('details', { id })).events.find(event =>
      event.path === file && event.detectorModel === 'AI45Research/AgentDoG-Step-Qwen3.5-0.8B' && event.decision === 'review'))
  assert.ok(event.detectorVerdict)
  assert.equal(existsSync(join(clientFiles, name, file)), false)
  const health = await (await fetch(dogURL + '/healthz')).json()
  assert.equal(health.ready, true)
  assert.equal(health.mock, false)
  await host('workspaceApprove', { id, event: event.id })
  await until('The companion did not receive the approved version', () => existsSync(join(clientFiles, name, file)))
  assert.equal(readFileSync(join(clientFiles, name, file), 'utf8'), content)
  const replyFile = 'companion-notes.md'
  writeFileSync(join(clientFiles, name, replyFile), 'The companion can propose a document.\n')
  const reply = await until('The companion change did not reach AgentDoG', async () =>
    (await host('details', { id })).events.find(event =>
      event.path === replyFile && event.detectorModel === 'AI45Research/AgentDoG-Step-Qwen3.5-0.8B' && event.decision === 'review'))
  assert.equal(existsSync(join(hostFiles, name, replyFile)), false)
  await host('workspaceApprove', { id, event: reply.id })
  await until('The host did not receive the approved member change', () => existsSync(join(hostFiles, name, replyFile)))
  assert.equal(readFileSync(join(hostFiles, name, replyFile), 'utf8'), 'The companion can propose a document.\n')
  console.log(`Nearby discovery, pinned invitation, real AgentDoG (${health.device}, ${event.detectorVerdict}), review and delivery passed.`)
} finally {
  for (const { child } of children) child.kill()
  await Promise.all(children.map(({ exit }) => exit))
  rmSync(root, { recursive: true, force: true })
}

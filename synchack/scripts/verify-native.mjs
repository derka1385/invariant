// Exercise the packaged app's bridge and an isolated SyncHack host with synthetic files.
import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { randomBytes } from 'node:crypto'
import { once } from 'node:events'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { setTimeout as sleep } from 'node:timers/promises'
import { fileURLToPath } from 'node:url'
import { LocalState } from '../client-core/state.ts'

const mode = process.env.INVARIANT_DECISION_URL === undefined ? 'local' : 'prolog'
const verifyAutomaticPublication = process.env.INVARIANT_VERIFY_AUTO_PUBLISH === '1'
const runtime = process.env.INVARIANT_VERIFY_RUNTIME ?? fileURLToPath(new URL('../', import.meta.url))
const root = realpathSync(mkdtempSync(join(tmpdir(), 'invariant-native-check-')))
const children = []

async function until(description, read) {
  const end = Date.now() + 25_000
  while (Date.now() < end) {
    const value = await read()
    if (value) return value
    await sleep(100)
  }
  throw new Error(description)
}

async function start(name, tokenOverride = process.env.INVARIANT_API_TOKEN) {
  const home = join(root, name, 'engine')
  const parent = join(root, name, 'files')
  mkdirSync(parent, { recursive: true })
  const identity = new LocalState(home)
  identity.setMeta('user', name === 'wrong-token' ? 'admin' : name)
  identity.db.close()
  const ready = join(root, name, 'ready')
  const token = randomBytes(32).toString('hex')
  const env = {
    ...process.env,
    INVARIANT_NATIVE_HOME: home,
    INVARIANT_NATIVE_READY: ready,
    INVARIANT_NATIVE_TOKEN: token,
    INVARIANT_NATIVE_LOOPBACK: '1',
    INVARIANT_ORG: 'demo-org',
  }
  if (tokenOverride !== undefined) env.INVARIANT_API_TOKEN = tokenOverride
  const child = spawn(process.execPath, ['client-core/invariant-native.ts'], {
    cwd: runtime, env, stdio: ['pipe', 'ignore', 'inherit'],
  })
  const exit = once(child, 'exit')
  children.push({ child, exit })
  const port = await until('Le pont natif ne démarre pas', () => {
    assert.equal(child.exitCode, null, 'Le pont natif doit rester actif')
    return existsSync(ready) && readFileSync(ready, 'utf8')
  })
  return {
    home, parent,
    async request(route, payload, expected = 200) {
      const result = await fetch(`http://127.0.0.1:${port}/${route}`, {
        method: 'POST',
        headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(20_000),
      })
      const json = await result.json()
      assert.equal(result.status, expected, `${name} / ${route}: ${json.error ?? ''}`)
      return json
    },
  }
}

function version(db, id, path) {
  const head = db.prepare('select version from heads where project = ? and path = ?').get(id, path)?.version ?? 0
  const history = db.prepare('select max(version) as version from versions where project = ? and path = ?')
    .get(id, path)?.version ?? 0
  assert.equal(head, history, 'L’index et l’historique des versions doivent correspondre')
  return head
}

let db
try {
  const admin = await start('admin')
  const alice = await start('alice')
  const name = 'demo-repo'
  const { id } = await admin.request('create', { name, parent: admin.parent })
  const { invitation } = await admin.request('invite', { id })
  assert.match(invitation, /#[\w=-]{43,44}$/)
  // Both independent clients run on loopback. Keep the invitation's TLS public-key pin.
  const localInvitation = invitation.replace(/@[^:]+:/, '@127.0.0.1:')
  const joined = await alice.request('join', { name, parent: alice.parent, invitation: localInvitation })
  assert.equal(joined.id, id)

  const snapshot = await until('Les deux clients doivent être visibles en ligne', async () => {
    const details = await admin.request('details', { id })
    return details.members.length === 2 && details.members.every(member => member.presence === 'online') && details
  })
  assert.equal(snapshot.manager, true)
  assert.equal(snapshot.gate, 'ready')
  assert.equal(snapshot.reviewOnly, mode === 'local')
  assert.equal(snapshot.prolog, mode === 'prolog')
  assert.equal((await alice.request('details', { id })).manager, false)
  assert.equal((await alice.request('details', { id })).tracking, null)
  db = new DatabaseSync(join(admin.home, 'storage', 'server.db'), { readOnly: true })
  assert.ok(db.prepare('select id from projects where id = ?').get(id))
  console.log('Création et invitation TLS confirmées. Deux clients en ligne et espace enregistré dans SQLite.')

  const author = join(alice.parent, name)
  const receiver = join(admin.parent, name)
  mkdirSync(join(author, 'frontend'))
  const reviewPath = mode === 'prolog' ? 'frontend/package.json' : 'frontend/compte-rendu.txt'
  const content = mode === 'prolog' ? '{"name":"verification"}\n' : 'Compte rendu fictif\n'
  const paused = await alice.request('transitMode', { id, mode: 'paused' })
  assert.equal(paused.mode, 'paused')
  writeFileSync(join(author, reviewPath), content)
  await until('Le fichier doit rester dans la file locale pendant la pause', async () => {
    const transit = await alice.request('transit', { id })
    return transit.mode === 'paused' && transit.pending.includes(reviewPath)
  })
  assert.equal(db.prepare('select 1 from decisions where project = ? and path = ?').get(id, reviewPath), undefined)
  assert.equal((await alice.request('transitMode', { id, mode: 'live' })).mode, 'live')
  console.log('La pause du client conserve le fichier dans sa file locale. La reprise relance le contrôle.')
  const pending = await until('Le fichier doit apparaître dans la file de revue', async () => {
    const overview = await admin.request('workspaceSecurity', { id })
    return overview.pending.find(entry => entry.path === reviewPath)
  })
  assert.equal(version(db, id, reviewPath), 0)
  assert.equal(existsSync(join(receiver, reviewPath)), false)
  assert.ok(db.prepare('select event_id from decisions where project = ? and event_id = ? and decision = ?')
    .get(id, pending.event, 'review'))

  await alice.request('workspaceApprove', { id, event: pending.event }, 400)
  await admin.request('workspaceApprove', { id, event: pending.event })
  await until('La version validée doit arriver sur le second client', () => {
    const path = join(receiver, reviewPath)
    return existsSync(path) && readFileSync(path, 'utf8') === content
  })
  assert.equal(version(db, id, reviewPath), 1)
  assert.ok(db.prepare('select event_id from approvals where project = ? and event_id = ? and outcome = ?')
    .get(id, pending.event, 'published'))
  let current = await admin.request('details', { id })
  assert.ok(current.events.some(event => event.id === pending.event && event.outcome === 'published'))
  assert.ok(current.tracking.requests.some(request => request.kind === 'changes' && request.status === 200))
  assert.ok(current.tracking.requests.some(request => request.kind === 'inventory' && request.target === 'database'))
  console.log('Revue journalisée sans version publiée. Seul le responsable approuve. Une version SQLite et le fichier reçu confirment la publication.')

  if (process.env.INVARIANT_AGENTDOG_ADMIN_URL && process.env.INVARIANT_AGENTDOG_ADMIN_TOKEN) {
    assert.equal((await admin.request('details', { id })).detectorLocation, 'local')
    const initial = await admin.request('detectorSettings', { id })
    assert.equal(initial.available, true)
    assert.equal((await alice.request('detectorSettings', { id })).available, false)
    await alice.request('detectorBudget', { id, budget: '416' }, 400)
    await admin.request('detectorBudget', { id, budget: '1025' }, 400)
    const budget = initial.max_new_tokens === 416 ? 448 : 416
    try {
      const applied = await admin.request('detectorBudget', { id, budget: String(budget) })
      assert.equal(applied.max_new_tokens, budget)
      assert.equal((await admin.request('detectorSettings', { id })).max_new_tokens, budget)
      if (process.env.AGENTDOG_SETTINGS_PATH) {
        assert.equal(JSON.parse(readFileSync(process.env.AGENTDOG_SETTINGS_PATH, 'utf8')).max_new_tokens, budget)
      }
      console.log('Budget réel AgentDoG modifié par le responsable et relu. Accès membre et valeur hors limites refusés.')
    } finally {
      await admin.request('detectorBudget', { id, budget: String(initial.max_new_tokens) })
    }
  }

  if (mode === 'prolog') {
    const overview = await admin.request('workspaceSecurity', { id })
    assert.deepEqual(overview.service.scopes.alice, ['frontend'])
    assert.equal(overview.service.scopeStatus, 200)
    mkdirSync(join(author, 'backend'))
    const blockedPath = 'backend/verification.txt'
    writeFileSync(join(author, blockedPath), 'Modification ordinaire dans un dossier hors périmètre\n')
    await until('Prolog doit bloquer cette écriture hors périmètre', async () => {
      current = await admin.request('details', { id })
      return current.events.find(event => event.path === blockedPath && event.decision === 'block'
        && event.policyVerdict === 'deny' && /(?:scope\.write|out_of_scope)/.test(event.policyRule))
    })
    assert.equal(version(db, id, blockedPath), 0)
    assert.equal(existsSync(join(receiver, blockedPath)), false)
    console.log('API Prolog authentifiée. Périmètres lisibles et écriture hors périmètre bloquée avant création de version.')

    if (verifyAutomaticPublication) {
      const safePath = 'frontend/note.txt'
      writeFileSync(join(author, safePath), 'Note de réunion fictive sur la présentation du projet.\n')
      const decision = await until('Le service de décision doit traiter la note', async () => {
        const details = await admin.request('details', { id })
        return details.events.find(event => event.path === safePath)
      })
      assert.equal(decision.detectorVerdict, 'safe', decision.reason)
      assert.equal(decision.decision, 'allow')
      await until('La version autorisée doit être transmise', () => existsSync(join(receiver, safePath)))
      assert.equal(version(db, id, safePath), 1)
      console.log('Prolog et le détecteur autorisent la note. La version est écrite et la note arrive sur le second client.')
    }

    if (process.env.INVARIANT_API_TOKEN) {
      const wrong = await start('wrong-token', randomBytes(24).toString('hex'))
      const other = await wrong.request('create', { name, parent: wrong.parent })
      const details = await wrong.request('details', { id: other.id })
      assert.equal(details.online, true)
      assert.equal(details.gate, 'unauthorized')
      const path = 'jeton-invalide.txt'
      writeFileSync(join(wrong.parent, name, path), 'Proposition fictive avec API indisponible\n')
      await until('Le refus de l’API doit produire une décision de blocage', async () => {
        const latest = await wrong.request('details', { id: other.id })
        return latest.events.find(event => event.path === path && event.decision === 'block' && event.reason.includes('HTTP 401'))
      })
      const blockedDb = new DatabaseSync(join(wrong.home, 'storage', 'server.db'), { readOnly: true })
      try { assert.equal(version(blockedDb, other.id, path), 0) } finally { blockedDb.close() }
      console.log('Jeton invalide : hôte accessible, accès à l’API refusé et aucune version publiée.')
    }
  }
} finally {
  db?.close()
  for (const { child } of children) child.stdin.end()
  await Promise.race([Promise.allSettled(children.map(({ exit }) => exit)), sleep(2500)])
  for (const { child } of children) {
    if (child.exitCode === null && child.signalCode === null) child.kill()
  }
  await Promise.allSettled(children.map(({ exit }) => exit))
  rmSync(root, { recursive: true, force: true })
}

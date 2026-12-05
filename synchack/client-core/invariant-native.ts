// Local, per-launch adapter for the native app. Project credentials remain in the SyncHack engine.
import { timingSafeEqual } from 'node:crypto'
import { mkdirSync, realpathSync, rmdirSync, statSync, writeFileSync } from 'node:fs'
import { createServer, type IncomingMessage } from 'node:http'
import type { AddressInfo } from 'node:net'
import { homedir } from 'node:os'
import { basename, join } from 'node:path'
import { call, NetError, refuseRoot, runsCode } from './engine.ts'
import { AgentDogHost } from './agentdog-host.ts'
import { assertInvariantInvite, Hub, listFiles, refreshInvite } from './hub.ts'
import { hostIdentity } from './net.ts'
import { LocalState, type Project } from './state.ts'
import { type Decide, type DecisionRequest, decisionTokenFromEnv, httpDecide, httpProbe } from '../server/gate.ts'
import { localReview, localReviewProbe } from '../server/invariant-local-policy.ts'
import { startServer } from '../server/server.ts'
import { cleanPath, within } from '../shared/paths.ts'

const ready = process.env.INVARIANT_NATIVE_READY
const secret = process.env.INVARIANT_NATIVE_TOKEN
if (!ready || !secret || !/^[a-f0-9]{64}$/.test(secret)) throw new Error('Native app handshake required')

const state = new LocalState(process.env.INVARIANT_NATIVE_HOME ?? join(homedir(), 'Library', 'Application Support', 'INVARIANT', 'SyncHack'))
const hub = new Hub(state, { server: 'https://127.0.0.1', discover: false,
  invariantDiscovery: process.env.INVARIANT_NATIVE_LOOPBACK !== '1' || process.env.INVARIANT_DISCOVERY_PORT !== undefined })
const dog = new AgentDogHost(state.home)
const decisionURL = process.env.INVARIANT_DECISION_URL
const decisionToken = decisionURL === undefined ? undefined : decisionTokenFromEnv()
const dogAdminURL = process.env.INVARIANT_AGENTDOG_ADMIN_URL
const dogAdminToken = process.env.INVARIANT_AGENTDOG_ADMIN_TOKEN
const usesDog = (id?: string) => id !== undefined && state.meta(`agentdog:${id}`) === 'true'
const defaultDecide = decisionURL === undefined ? localReview : httpDecide(decisionURL, { token: decisionToken })
const defaultProbe = decisionURL === undefined ? localReviewProbe : httpProbe(decisionURL, { token: decisionToken })

async function ensureHost() {
  if (hub.hosting) return
  const tls = hostIdentity(join(state.home, 'tls'))
  if (!tls) throw new Error('Could not create the host certificate. Check that OpenSSL is available.')
  const server = await startServer({
    port: Number(state.meta('native.host.port') || 0),
    host: process.env.INVARIANT_NATIVE_LOOPBACK === '1' ? '127.0.0.1' : undefined,
    dataDir: join(state.home, 'storage'),
    localCreateOnly: true,
    serveInstaller: false,
    tls,
    decide: Object.assign((request: DecisionRequest, project?: string) => usesDog(project) ? dog.decide(request) : defaultDecide(request), { currentPolicyVersion: (defaultDecide as Decide).currentPolicyVersion }),
    probe: (project?: string) => usesDog(project) ? dog.probe() : defaultProbe(),
    org: process.env.INVARIANT_ORG,
  })
  state.setMeta('native.host.port', String(server.port))
  hub.hosting = server
  hub.serverCert = tls.cert
}

await hub.start()
if (state.meta('native.host.port')) await ensureHost().catch(() => undefined)
if (hub.hosting) hub.serverUrl = hub.hosting.url
if (hub.hosting && state.projects().some(p => usesDog(p.id))) void dog.prepare().catch(() => undefined)

function workspace(obj: Record<string, unknown>): Project {
  const p = typeof obj.id === 'string' ? state.project(obj.id) : undefined
  if (!p) throw new Error('This workspace is no longer available on this Mac.')
  return p
}

function field(obj: Record<string, unknown>, key: string, max = 2048) {
  const value = typeof obj[key] === 'string' ? obj[key].trim() : ''
  if (!value || value.length > max) throw new Error(`Enter a valid ${key}.`)
  return value
}

function destination(obj: Record<string, unknown>) {
  const name = field(obj, 'name', 64).normalize('NFC')
  if (basename(name) !== name || /[\\:\u0000-\u001f]/u.test(name) || name.startsWith('.')) {
    throw new Error('Choose a folder name without a slash, colon, or leading dot.')
  }
  const parent = realpathSync(field(obj, 'parent'))
  const path = join(parent, name)
  refuseRoot(path, realpathSync(state.home))
  const overlap = state.projects().some(p => within(p.root, path) || within(path, p.root))
  if (overlap) throw new Error('Choose a folder outside the workspaces already synced on this Mac.')
  return { name, path }
}

async function inNewFolder<T>(path: string, work: () => Promise<T>) {
  try { mkdirSync(path) } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'EEXIST') throw new Error('A folder with that name already exists. Choose a new name.')
    throw error
  }
  try { return await work() } catch (error) {
    try { rmdirSync(path) } catch { /* Preserve any files already written. */ }
    throw error
  }
}

function projects() {
  return state.projects().map(p => ({
    id: p.id, name: p.name, root: p.root, online: hub.engines.get(p.id)?.online ?? false,
  }))
}

type AuditRow = {
  event_id: string; device: string; member: string; path: string; at: number
  decision: string; reason: string; response: string | null; outcome: string
}

function event(row: AuditRow, status?: { action: string; outcome: string }) {
  let response
  try { response = JSON.parse(row.response ?? 'null') } catch { response = null }
  const resolved = status?.action === 'approve' && status.outcome === 'published'
    ? { decision: 'allow', outcome: 'published' }
    : status?.action === 'reject' ? { decision: 'block', outcome: 'rejected' } : row
  return {
    id: row.event_id, memberID: row.device, actor: row.member, path: row.path, at: row.at,
    decision: resolved.decision, reason: row.reason, outcome: resolved.outcome,
    policyVerdict: typeof response?.policy?.verdict === 'string' ? response.policy.verdict : null,
    policyRule: Array.isArray(response?.policy?.rule_ids)
      ? response.policy.rule_ids.filter((rule: unknown) => typeof rule === 'string').join(', ') : null,
    detectorVerdict: typeof response?.detector?.verdict === 'string' ? response.detector.verdict : null,
    detectorModel: typeof response?.detector?.model_version === 'string' ? response.detector.model_version.slice(0, 120) : null,
    latency: Number.isFinite(response?.latency_ms) ? Math.round(response.latency_ms) : null,
  }
}

function detectorLocation(value: unknown) {
  if (typeof value !== 'string' || value === 'none') return 'none'
  try {
    const url = new URL(value)
    if (!['http:', 'https:'].includes(url.protocol)) return 'unknown'
    return ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname) ? 'local' : 'external'
  } catch { return 'unknown' }
}

function transit(p: Project) {
  const sync = hub.engines.get(p.id)
  const counters = sync?.status()
  return {
    mode: sync?.mode ?? p.mode,
    online: sync?.online ?? false,
    available: sync !== undefined,
    transfer: counters?.transfer && { ...counters.transfer, paths: counters.transfer.paths.slice(0, 40) },
    deletionHold: sync?.errors.get('')?.includes('deleted at once') ?? false,
    pending: sync?.editing().slice(0, 40) ?? [],
    conflicts: counters?.conflicts.map(entry => entry.path).slice(0, 40) ?? [],
    errors: [...(sync?.errors ?? [])].slice(0, 20).map(([path, message]) => ({ path, message })),
    journal: (hub.logs.get(p.id) ?? []).slice(-40).reverse(),
  }
}

async function detectorSettings(p: Project, budget?: number) {
  const url = usesDog(p.id) ? dog.url.href : dogAdminURL
  const token = usesDog(p.id) ? dog.admin : dogAdminToken
  if (p.server !== hub.hosting?.url || !url || !token) {
    return { available: false }
  }
  const security = await call(p, 'GET', '/security')
  if (security?.admin !== true) throw new Error('Only the workspace owner on the host Mac can manage AgentDoG.')
  const configured = security.service?.health?.detector
  const admin = new URL(url)
  if (detectorLocation(admin.href) !== 'local' || admin.username || admin.password || admin.search
      || admin.hash || admin.pathname !== '/' || typeof configured !== 'string'
      || configured.replace(/\/+$/, '') !== admin.origin) {
    return { available: false }
  }
  const response = await fetch(new URL('/v1/settings', admin), {
    method: budget === undefined ? 'GET' : 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: budget === undefined ? undefined : JSON.stringify({ max_new_tokens: budget }),
    signal: AbortSignal.timeout(3000),
    redirect: 'error',
  })
  if (!response.ok) throw new Error(`AgentDoG settings are unavailable (HTTP ${response.status}).`)
  return { ...await response.json(), available: true }
}

async function details(p: Project) {
  const [rosterReply, securityReply] = await Promise.allSettled([
    call(p, 'GET', '/members'),
    call(p, 'GET', '/security'),
  ])
  const roster = rosterReply.status === 'fulfilled' ? rosterReply.value : null
  const security = securityReply.status === 'fulfilled' ? securityReply.value : null
  const unreachable = [rosterReply, securityReply].every(reply =>
    reply.status === 'rejected' && reply.reason instanceof NetError && reply.reason.status === undefined)
  const tracking = security?.admin === true ? await call(p, 'GET', '/activity').catch(() => null) : null
  const answers = (security?.answers ?? []) as { event_id: string; action: string; outcome: string }[]
  const scopesRefused = [401, 403].includes(security?.service?.scopeStatus)
  return {
    online: roster !== null,
    unreachable,
    manager: security?.admin === true,
    monitoringAvailable: security !== null,
    mock: security?.service?.health?.mock === true,
    reviewOnly: security?.service?.health?.mode === 'human_review',
    prolog: ['swi-prolog', 'swi-prolog (bhavik)'].includes(security?.service?.health?.engine),
    detectorLocation: detectorLocation(security?.service?.health?.detector),
    gate: security === null ? 'unavailable' : security.stopped ? 'stopped'
      : scopesRefused ? 'unauthorized'
      : security.service?.health?.ready === true ? 'ready'
      : security.service?.health ? 'check' : 'unavailable',
    members: (roster?.members ?? hub.engines.get(p.id)?.members ?? []).map(
      (member: { device: string; name: string; deviceName?: string; online: boolean; owner?: boolean }) => ({
        id: member.device, name: member.name, presence: roster ? member.online ? 'online' : 'offline' : 'unknown',
        deviceName: member.deviceName,
        owner: member.owner === true, you: member.device === state.device,
      }),
    ),
    events: ((security?.events ?? []) as AuditRow[]).slice(0, 100).map(row =>
      event(row, answers.find(answer => answer.event_id === row.event_id))),
    tracking,
  }
}

function folder(p: Project, relative: string) {
  // Only list folders physically under the registered root, including after a rename or symlink.
  const root = realpathSync(p.root)
  if (root !== p.root) throw new Error('The workspace folder has moved. Locate it in Finder before continuing.')
  const candidate = realpathSync(join(root, relative))
  if (!within(root, candidate) || candidate !== join(root, relative) || !statSync(candidate).isDirectory()) {
    throw new Error('This folder is outside the workspace.')
  }
  return listFiles(root, relative)
    .filter(entry => entry.shared && !entry.secret)
    .map(entry => ({ ...entry, runsCode: !entry.dir && runsCode(entry.path) }))
}

let mutations: Promise<unknown> = Promise.resolve()
function mutate<T>(work: () => Promise<T>) {
  const result = mutations.then(work)
  mutations = result.catch(() => {})
  return result
}

async function action(method: string, obj: Record<string, unknown>) {
  switch (method) {
    case 'projects': return { projects: projects() }
    case 'nearby': return {
      devices: hub.invariantDevices(), error: hub.discoveryError ?? null,
      invitations: hub.inbox.map(({ id, from, project }) => ({ id, from, project })),
    }
    case 'dismissInvitation': {
      hub.dismiss(field(obj, 'offer', 32))
      return { ok: true }
    }
    case 'details': return details(workspace(obj))
    case 'transit': return transit(workspace(obj))
    case 'transitMode': {
      const p = workspace(obj)
      const mode = obj.mode
      if (mode !== 'live' && mode !== 'calm' && mode !== 'paused') throw new Error('Invalid transfer mode.')
      const sync = hub.engines.get(p.id)
      if (!sync) throw new Error('The workspace folder is unavailable on this Mac.')
      if (mode !== 'paused' && sync.errors.get('')?.includes('deleted at once') && obj.confirmed !== 'true') {
        throw new Error('Confirm that you want to resume after the detected deletions.')
      }
      sync.setMode(mode)
      return transit(p)
    }
    case 'detectorSettings': return detectorSettings(workspace(obj))
    case 'detectorBudget': {
      const budget = Number(field(obj, 'budget', 4))
      if (!Number.isInteger(budget) || budget < 64 || budget > 1024) throw new Error('Choose a budget between 64 and 1,024 tokens.')
      const settings = await detectorSettings(workspace(obj), budget)
      if (!settings.available) throw new Error('AgentDoG settings are unavailable for this workspace.')
      return settings
    }
    case 'workspaceSecurity': return call(workspace(obj), 'GET', '/security')
    case 'workspacePolicy': return call(workspace(obj), 'GET', '/security/policy')
    case 'workspacePolicyPreview':
    case 'workspacePolicyActivate':
    case 'workspacePolicyRevoke': {
      const step = method === 'workspacePolicyPreview' ? 'preview' : method === 'workspacePolicyActivate' ? 'activate' : 'revoke'
      const { id: _id, ...body } = obj
      return call(workspace(obj), 'POST', `/security/policy/${step}`, body)
    }
    case 'workspaceApprove':
    case 'workspaceReject': {
      const path = method === 'workspaceApprove' ? '/security/approve' : '/security/reject'
      return call(workspace(obj), 'POST', path, { event: field(obj, 'event', 128) })
    }
    case 'workspaceSuspend': {
      if (obj.on !== 'true' && obj.on !== 'false') throw new Error('Choose whether to pause or restore syncing.')
      return call(workspace(obj), 'POST', '/security/suspend', { device: field(obj, 'device', 200), on: obj.on === 'true' })
    }
    case 'files': {
      const relative = typeof obj.path === 'string' && obj.path ? cleanPath(obj.path) : ''
      return { files: folder(workspace(obj), relative) }
    }
    case 'create': return mutate(async () => {
      const { name, path } = destination(obj)
      const withAgentDog = obj.agentdog === 'true'
      if (withAgentDog) await dog.prepare()
      return inNewFolder(path, async () => {
        await ensureHost()
        hub.serverUrl = hub.hosting!.url
        const project = await hub.create(path, name)
        if (withAgentDog) state.setMeta(`agentdog:${project.id}`, 'true')
        return { id: project.id }
      })
    })
    case 'join': return mutate(async () => {
      const offer = typeof obj.offer === 'string' && obj.offer ? field(obj, 'offer', 32) : undefined
      const value = field(obj, 'invitation', 320)
      const invitation = offer ? hub.boundInvitation(offer, value) : value
      await assertInvariantInvite(invitation)
      const { path } = destination(obj)
      return inNewFolder(path, async () => {
        const project = await hub.join(invitation, path)
        if (offer) hub.dismiss(offer)
        return { id: project.id }
      })
    })
    case 'invite': return mutate(async () => {
      const project = workspace(obj)
      if (typeof obj.peer === 'string') return { code: await hub.inviteInvariant(project, field(obj, 'peer', 36)) }
      return { invitation: await refreshInvite(state, project) }
    })
    default: throw new Error('Unknown action.')
  }
}

async function input(req: IncomingMessage): Promise<Record<string, unknown>> {
  const data: Buffer[] = []
  const limit = req.url?.startsWith('/workspacePolicy') ? 128 * 1024 : 16_384
  let size = 0
  for await (const chunk of req as AsyncIterable<Buffer>) {
    size += chunk.length
    if (size > limit) throw new Error('The request is too large.')
    data.push(chunk)
  }
  const parsed = JSON.parse(Buffer.concat(data).toString())
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) throw new Error('Invalid request.')
  return parsed
}

const auth = Buffer.from(`Bearer ${secret}`)
const http = createServer(async (req, res) => {
  res.setHeader('content-type', 'application/json')
  res.setHeader('cache-control', 'no-store')
  const supplied = Buffer.from(req.headers.authorization ?? '')
  if (req.method !== 'POST' || req.headers.host !== `127.0.0.1:${(http.address() as AddressInfo).port}`
    || supplied.length !== auth.length || !timingSafeEqual(supplied, auth)) {
    res.writeHead(403).end('{"error":"Access denied."}')
    return
  }
  try {
    const result = await action((req.url ?? '').slice(1), await input(req))
    res.end(JSON.stringify(result))
  } catch (error) {
    const message = error instanceof Error ? error.message : 'Unexpected error.'
    res.writeHead(400).end(JSON.stringify({ error: message }))
  }
})

await new Promise<void>((resolve, reject) => http.once('error', reject).listen(0, '127.0.0.1', resolve))
writeFileSync(ready, String((http.address() as AddressInfo).port), { flag: 'wx', mode: 0o600 })

let closing = false
async function stop() {
  if (closing) return
  closing = true
  http.close()
  http.closeAllConnections()
  dog.close()
  await hub.close()
  state.db.close()
  process.exit(0)
}
process.stdin.resume()
process.stdin.on('end', () => void stop())
process.on('SIGTERM', () => void stop())
process.on('SIGINT', () => void stop())

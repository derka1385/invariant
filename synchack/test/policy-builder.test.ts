import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test, type TestContext } from 'node:test'
import { verifyAudit, type Decide } from '../server/gate.ts'
import type { PolicyDefinition, PolicyMember } from '../server/policy-definition.ts'
import { startServer } from '../server/server.ts'
import { sha256 } from '../shared/protocol.ts'

type Project = { projectId: string; token: string; code: string }
type Reply = { status: number; body: any }
const expected = (response: Reply, status = 200) => {
  assert.equal(response.status, status, JSON.stringify(response.body))
  return response.body
}

const baseline: Decide = async request => ({
  event_id: request.event_id, policy_version: 'baseline-fixture',
  decision: request.path === 'docs/baseline.txt' ? 'block' : 'allow',
  reason: 'fixture evaluation', policy: { verdict: request.path === 'docs/baseline.txt' ? 'deny' : 'allow' },
  detector: { verdict: 'safe' },
})
baseline.currentPolicyVersion = async () => 'baseline-fixture'

async function fixture(t: TestContext, decide = baseline) {
  const dataDir = mkdtempSync(join(tmpdir(), 'invariant-policy-test-'))
  const boot = () => startServer({ port: 0, host: '127.0.0.1', dataDir, decide })
  let server = await boot()
  t.after(async () => {
    await server.close()
    rmSync(dataDir, { recursive: true, force: true })
  })
  async function api(method: string, route: string, body?: unknown, token?: string): Promise<Reply> {
    const headers: Record<string, string> = {}
    if (token) headers.authorization = `Bearer ${token}`
    if (body !== undefined) headers['content-type'] = 'application/json'
    const response = await fetch(server.url + route, {
      method, headers, body: body === undefined ? undefined : JSON.stringify(body),
    })
    return { status: response.status, body: await response.json().catch(() => null) }
  }
  const who = (device: string) => ({ device, user: device, deviceName: 'Test Mac' })
  async function create(device: string): Promise<Project> {
    return expected(await api('POST', '/api/projects', { name: 'Shared workspace', ...who(device) }))
  }
  const owner = await create('Owner')
  const writer: Project = expected(await api('POST', '/api/join', { code: owner.code, ...who('Writer') }))
  const path = `/api/p/${owner.projectId}`
  const policy = `${path}/security/policy`
  const roster: PolicyMember[] = expected(await api('GET', policy, undefined, owner.token)).members
  const writerId = roster.find(m => m.name === 'Writer')!.id
  const definition: PolicyDefinition = {
    teams: [{ id: 'editorial', name: 'Editorial', members: [writerId] }],
    rules: [
      { subject: 'team', subjectId: 'editorial', kind: 'directory', path: 'docs', operations: ['create', 'modify'], effect: 'allow' },
      { subject: 'member', subjectId: writerId, kind: 'directory', path: 'docs', operations: ['delete'], effect: 'deny' },
    ],
    protections: [
      { kind: 'file', path: 'docs/review.txt', effect: 'review' },
      { kind: 'directory', path: 'docs/locked', effect: 'deny' },
    ],
  }

  async function change(file: string, value: string | null, baseVersion = 0, baseHash: string | null = null) {
    const hash = value === null ? null : sha256(value)
    if (hash) {
      const upload = await fetch(server.url + `${path}/blobs/${hash}`, {
        method: 'PUT', headers: { authorization: `Bearer ${writer.token}` }, body: value!,
      })
      assert.equal(upload.status, 204)
    }
    const result = await api('POST', path + '/ops', { ops: [{ opId: randomUUID(), path: file, baseVersion, baseHash, hash }] }, writer.token)
    return { ...expected(result).results[0], requestedHash: hash }
  }
  const policyPost = (action: string, body: unknown) => api('POST', `${policy}/${action}`, body, owner.token)
  async function preview(definition: PolicyDefinition, expectedRevision = 0, sample = 'docs/review.txt') {
    const submission = { definition, expectedRevision, example: { member: writerId, operation: 'create', path: sample } }
    const result = expected(await policyPost('preview', submission))
    return { result, activation: { ...submission, ticket: result.ticket } }
  }

  return { api, create, owner, writer, writerId, path, policy, definition, change, policyPost, preview, dataDir,
    store: () => server.store,
    async restart() {
      await server.close()
      server = await boot()
    },
  }
}

test('owner previews a team scope with real Prolog and activates publication controls', async t => {
  const f = await fixture(t)
  expected(await f.api('GET', f.policy, undefined, f.writer.token), 403)
  expected(await f.api('POST', f.policy + '/preview', { definition: f.definition, expectedRevision: 0 }, f.writer.token), 403)
  expected(await f.api('GET', f.policy), 401)
  const other = await f.create('Other Owner')
  expected(await f.api('GET', f.policy, undefined, other.token), 401)

  const preview = await f.preview(f.definition)
  assert.equal(preview.result.example.decision, 'review_required')
  assert.match(preview.result.facts, /publication_rule\(/)
  assert.equal(expected(await f.api('GET', f.policy, undefined, f.owner.token)).revision, 0)
  expected(await f.policyPost('activate', { ...preview.activation, ticket: '0'.repeat(64) }), 409)
  const altered = { ...f.definition, protections: [] }
  expected(await f.policyPost('activate', { ...preview.activation, definition: altered }), 409)
  const policy = expected(await f.policyPost('activate', preview.activation))
  assert.equal(policy.status, 'active')
  assert.equal(policy.revision, 1)

  const allowed = await f.change('docs/notes.txt', 'meeting notes')
  assert.equal(allowed.status, 'ok')
  assert.equal((await f.change('docs/notes.txt', 'updated notes', allowed.version, allowed.requestedHash)).status, 'ok')
  assert.match((await f.change('docs/locked/about.txt', 'archived notes')).error, /protected_no_review/)
  assert.match((await f.change('other/notes.txt', 'out of scope')).error, /out_of_scope/)
  assert.match((await f.change('docs/baseline.txt', 'baseline decision still applies')).error, /blocked/)
  const deleteMe = await f.change('docs/retention.txt', 'retention fixture')
  assert.match((await f.change('docs/retention.txt', null, deleteMe.version, deleteMe.requestedHash)).error, /publication_forbidden/)
  assert.match((await f.change('docs/review.txt', 'for sign-off')).error, /held for review/)
  const pending = expected(await f.api('GET', f.path + '/security', undefined, f.owner.token)).pending
  const held = pending.find((row: any) => row.path === 'docs/review.txt')
  expected(await f.api('POST', f.path + '/security/approve', { event: held.event }, f.writer.token), 403)
  expected(await f.api('POST', f.path + '/security/approve', { event: held.event }, f.owner.token))
  expected(await f.api('POST', f.path + '/security/approve', { event: held.event }, f.owner.token), 409)
  const headPaths = expected(await f.api('GET', f.path + '/heads', undefined, f.owner.token)).heads.map((row: any) => row.path)
  assert.deepEqual(new Set(headPaths), new Set(['docs/notes.txt', 'docs/retention.txt', 'docs/review.txt']))
  assert.equal(expected(await f.api('GET', `/api/p/${other.projectId}/security/policy`, undefined, other.token)).status, 'unconfigured')
})

test('contradictions, incomplete forms and stale previews cannot activate a policy', async t => {
  const f = await fixture(t)
  const first = f.definition.rules[0]
  const conflicting = structuredClone(f.definition)
  conflicting.rules.push({ ...first, subject: 'member', subjectId: f.writerId, path: 'DOCS', effect: 'deny' })
  const invalid = (definition: PolicyDefinition) => f.policyPost('preview', { definition, expectedRevision: 0 })
  assert.match(expected(await invalid(conflicting), 400).error, /se contredisent/)
  assert.match(expected(await invalid({ ...f.definition, rules: [{ ...first, path: '' }] }), 400).error, /Chemin invalide/)
  assert.match(expected(await invalid({ ...f.definition, rules: [{ ...first, operations: [] }] }), 400).error, /opération/)
  assert.match(expected(await invalid({ ...f.definition, protections: [{ kind: 'file', path: 'docs//notes.txt', effect: 'review' }] }), 400).error, /Chemin invalide/)
  const { activation } = await f.preview(f.definition)
  expected(await f.api('DELETE', f.path + '/members/Writer', undefined, f.owner.token))
  expected(await f.policyPost('activate', activation), 400)
  assert.equal(expected(await f.api('GET', f.policy, undefined, f.owner.token)).revision, 0)
})

test('a concurrent revision invalidates pending writes and reviews, with durable audit and revocation', async t => {
  const entered = Promise.withResolvers<void>()
  const release = Promise.withResolvers<void>()
  const decide: Decide = async request => {
    if (request.path === 'docs/in-flight.txt') {
      entered.resolve()
      await release.promise
    }
    return baseline(request)
  }
  decide.currentPolicyVersion = baseline.currentPolicyVersion
  const f = await fixture(t, decide)
  const initial = await f.preview(f.definition)
  expected(await f.policyPost('activate', initial.activation))
  assert.match((await f.change('docs/review.txt', 'review before the update')).error, /held for review/)
  const pending = expected(await f.api('GET', f.path + '/security', undefined, f.owner.token)).pending[0]
  const updated = structuredClone(f.definition)
  updated.protections.push({ kind: 'file', path: 'docs/in-flight.txt', effect: 'deny' })
  const next = await f.preview(updated, 1)

  const inFlight = f.change('docs/in-flight.txt', 'waiting for the original decision')
  try {
    await entered.promise
    expected(await f.policyPost('activate', next.activation))
  } finally {
    release.resolve()
  }
  assert.match((await inFlight).error, /policy changed/)
  expected(await f.policyPost('activate', next.activation), 409)
  const staleReview = expected(await f.api('GET', f.path + '/security', undefined, f.owner.token)).pending[0]
  assert.equal(staleReview.event, pending.event)
  assert.equal(staleReview.approvable, false)
  expected(await f.api('POST', f.path + '/security/approve', { event: pending.event }, f.owner.token), 409)
  assert.match((await f.change('docs/in-flight.txt', 'new write')).error, /protected_no_review/)
  expected(await f.policyPost('revoke', { expectedRevision: 2 }))
  await f.restart()
  assert.match((await f.change('docs/after-revoke.txt', 'new notes')).error, /policy_revoked/)
  const state = expected(await f.api('GET', f.policy, undefined, f.owner.token))
  assert.deepEqual(state.history.map((item: any) => [item.revision, item.status]), [[3, 'revoked'], [2, 'active'], [1, 'active']])
  assert.equal(state.history[0].author, 'Owner')
  const audit = () => verifyAudit(f.store().db).find(row => row.table === 'policy_revisions' && row.project === f.owner.projectId)
  assert.equal(audit()?.broken, null)
  assert.equal(audit()?.rows, 3)
  await assert.rejects(startServer({ port: 0, dataDir: f.dataDir }), /need a production INVARIANT gate/)
  f.store().db.prepare('update policy_revisions set author = ? where project = ? and revision = 2').run('Changed', f.owner.projectId)
  assert.equal(typeof audit()?.broken, 'number')
})

test('an active policy blocks publication when SWI-Prolog is unavailable after restart', async t => {
  const f = await fixture(t)
  const { activation } = await f.preview(f.definition)
  expected(await f.policyPost('activate', activation))
  await f.restart()
  const original = process.env.INVARIANT_SWIPL
  process.env.INVARIANT_SWIPL = join(f.dataDir, 'missing-swipl')
  try {
    assert.match((await f.change('docs/notes.txt', 'safe local text')).error, /could not verify/)
  } finally {
    if (original === undefined) delete process.env.INVARIANT_SWIPL
    else process.env.INVARIANT_SWIPL = original
  }
  assert.equal((await f.change('docs/notes.txt', 'safe local text')).status, 'ok')
})

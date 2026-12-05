import { createHash, createHmac, randomBytes, timingSafeEqual } from 'node:crypto'
import { readFileSync, realpathSync } from 'node:fs'
import type { SQLInputValue } from 'node:sqlite'
import type { Device, Store } from './store.ts'
import { compilePolicy, policyError, policyExample, policyObject, type PolicyMember } from './policy-definition.ts'
import { PolicyProlog, policyEnginePath, type PolicyOperation } from './policy-prolog.ts'

type Revision = {
  revision: number
  status: 'active' | 'revoked'
  definition: string
  facts: string
  digest: string
  at: number
  author: string
}
type Worker = { revision: number; engine: PolicyProlog; idle: NodeJS.Timeout }
type LogRevision = (row: SQLInputValue[]) => void
const hash = (value: string) => createHash('sha256').update(value).digest('hex')
const fingerprint = (definition: string, facts: string) => hash(JSON.stringify([definition, facts]))
const stale = () => policyError(409, 'La politique a changé. Recharge les révisions puis refais l’aperçu.')

export const POLICY_AUDIT_COLUMNS = ['project', 'revision', 'status', 'actor', 'author', 'at', 'definition', 'facts', 'digest'] as const

export function hasManagedPolicies(store: Store) {
  return !!store.db.prepare("select 1 from sqlite_master where type = 'table' and name = 'policy_revisions'").get() &&
    !!store.db.prepare('select 1 from policy_revisions limit 1').get()
}

export class PolicyBuilder {
  private readonly store: Store
  private readonly audit: LogRevision
  private readonly previews = randomBytes(32)
  private readonly workers = new Map<string, Worker>()
  private validations = 0

  constructor(store: Store, audit: LogRevision) {
    this.store = store
    this.audit = audit
    store.db.exec(`create table if not exists policy_revisions (
      id integer primary key, project text not null, revision integer not null,
      status text not null check (status in ('active', 'revoked')), actor text not null, author text not null,
      at integer not null, definition text not null, facts text not null, digest text not null,
      chain text not null, unique (project, revision)
    )`)
  }

  requireOwner(me: Device) {
    const key = this.store.memberKey(me.project, me.device)
    if (!key || this.store.owner(me.project) !== me.device) {
      throw policyError(403, 'Seul le responsable de l’espace peut administrer ses politiques.')
    }
    return key
  }

  revision(project: string): number {
    return Number(this.store.db.prepare('select coalesce(max(revision), 0) as revision from policy_revisions where project = ?')
      .get(project)!.revision)
  }

  private members(project: string): PolicyMember[] {
    return this.store.members(project).flatMap(member => {
      const id = this.store.memberKey(project, member.device)
      return id ? [{ id, name: member.name }] : []
    })
  }

  private latest(project: string) {
    return this.store.db.prepare('select * from policy_revisions where project = ? order by revision desc limit 1').get(project) as Revision | undefined
  }

  overview(me: Device) {
    this.requireOwner(me)
    const current = this.latest(me.project)
    return {
      workspaceId: me.project,
      workspace: this.store.projectName(me.project),
      members: this.members(me.project),
      revision: current?.revision ?? 0,
      status: current?.status ?? 'unconfigured',
      definition: current ? JSON.parse(current.definition) : { teams: [], rules: [], protections: [] },
      history: this.store.db.prepare(`select revision, status, author, at, digest from policy_revisions
        where project = ? order by revision desc limit 100`).all(me.project),
    }
  }

  private candidate(me: Device, input: unknown) {
    const actor = this.requireOwner(me)
    const body = policyObject(input)
    const revision = this.revision(me.project) + 1
    if (body.expectedRevision !== revision - 1) throw stale()
    const members = this.members(me.project)
    const folder = realpathSync(this.store.dir)
    const { definition, facts } = compilePolicy(body.definition, members, folder, me.project, revision)
    const data = JSON.stringify(definition)
    const digest = fingerprint(data, facts)
    const engineDigest = hash(readFileSync(policyEnginePath(), 'utf8'))
    const ticket = createHmac('sha256', this.previews)
      .update(JSON.stringify([me.project, actor, revision, digest, engineDigest])).digest('hex')
    return { actor, body, revision, members, folder, definition, data, facts, digest, ticket }
  }

  async preview(me: Device, input: unknown) {
    const candidate = this.candidate(me, input)
    if (this.validations >= 4) throw policyError(503, 'Le validateur est occupé. Réessaie dans un instant.')
    const example = candidate.body.example === undefined ? undefined : policyExample(candidate.body.example, candidate.members)
    this.validations++
    let worker: PolicyProlog | undefined
    try {
      worker = new PolicyProlog(candidate.folder, candidate.revision, candidate.facts)
      const point = example ?? { member: 'policy_probe', operation: 'create', path: 'policy-check.txt' } as const
      const result = await worker.decide(point.member, point.operation, point.path)
      if (this.requireOwner(me) !== candidate.actor || this.revision(me.project) !== candidate.revision - 1) throw stale()
      return { revision: candidate.revision, ticket: candidate.ticket, digest: candidate.digest,
        facts: candidate.facts, example: example ? result : null }
    } finally {
      try { worker?.close() } finally { this.validations-- }
    }
  }

  activate(me: Device, input: unknown) {
    const candidate = this.candidate(me, input)
    const supplied = candidate.body.ticket
    if (typeof supplied !== 'string' || !/^[a-f0-9]{64}$/.test(supplied) ||
        !timingSafeEqual(Buffer.from(supplied), Buffer.from(candidate.ticket))) {
      throw policyError(409, 'L’aperçu ne correspond plus à cette fiche. Refais l’aperçu avant l’activation.')
    }
    this.commit(me, candidate.revision, 'active', candidate.data, candidate.facts, candidate.digest)
    return this.overview(me)
  }

  revoke(me: Device, input: unknown) {
    this.requireOwner(me)
    const current = this.latest(me.project)
    if (!current || current.status !== 'active' || policyObject(input).expectedRevision !== current.revision) throw stale()
    this.commit(me, current.revision + 1, 'revoked', current.definition, '', fingerprint(current.definition, ''))
    return this.overview(me)
  }

  private commit(me: Device, revision: number, status: Revision['status'], data: string, facts: string, digest: string) {
    this.store.db.exec('begin immediate')
    try {
      const actor = this.requireOwner(me)
      if (this.revision(me.project) !== revision - 1) throw stale()
      this.audit([me.project, revision, status, actor, me.name, Date.now(), data, facts, digest])
      this.store.db.exec('commit')
    } catch (error) {
      this.store.db.exec('rollback')
      throw error
    }
    this.closeWorker(me.project)
  }

  async decide(project: string, revision: number, member: string, operation: PolicyOperation, path: string) {
    if (!revision) return undefined
    let worker = this.workers.get(project)
    if (!worker || worker.revision !== revision || worker.engine.closed) {
      const active = this.latest(project)
      if (!active || active.revision !== revision || active.digest !== fingerprint(active.definition, active.facts)) throw stale()
      if (active.status === 'revoked') return { decision: 'deny', reasons: ['policy_revoked'] } as const
      this.closeWorker(project)
      if (this.workers.size >= 16) throw policyError(503, 'Le moteur de politique est occupé. Réessaie dans un instant.')
      const engine = new PolicyProlog(realpathSync(this.store.dir), revision, active.facts)
      const idle = setTimeout(() => this.closeWorker(project), 60_000)
      idle.unref()
      worker = { revision, engine, idle }
      this.workers.set(project, worker)
    }
    worker.idle.refresh()
    return worker.engine.decide(member, operation, path)
  }

  private closeWorker(project: string) {
    const worker = this.workers.get(project)
    if (!worker) return
    this.workers.delete(project)
    clearTimeout(worker.idle)
    worker.engine.close()
  }

  close() {
    for (const project of this.workers.keys()) this.closeWorker(project)
  }
}

import { join } from 'node:path'
import { cleanPath, secret, windowsSafe } from '../shared/paths.ts'
import type { PolicyOperation } from './policy-prolog.ts'

type Kind = 'workspace' | 'file' | 'directory'
type Effect = 'allow' | 'review' | 'deny'
type Scope = { kind: Kind; path: string }
type Team = { id: string; name: string; members: string[] }
type Rule = Scope & { subject: 'member' | 'team'; subjectId: string; operations: PolicyOperation[]; effect: Effect }
type Protection = Scope & { effect: 'review' | 'deny' }
export type PolicyDefinition = { teams: Team[]; rules: Rule[]; protections: Protection[] }
export type PolicyMember = { id: string; name: string }

const OPS = ['create', 'modify', 'delete'] as const
const EFFECTS = ['allow', 'review', 'deny'] as const
const KINDS = ['file', 'directory'] as const
const STRENGTH = { allow: 0, review: 1, deny: 2 }

export const policyError = (status: number, message: string) => Object.assign(new Error(message), { status })

export function policyObject(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw policyError(400, 'Une fiche de politique valide est requise.')
  return value as Record<string, unknown>
}

function list(value: unknown, limit: number, label: string) {
  if (!Array.isArray(value) || value.length > limit) throw policyError(400, `${label} · maximum ${limit} entrées.`)
  return value as unknown[]
}

function choice<const T extends readonly string[]>(value: unknown, options: T, label: string): T[number] {
  if (typeof value !== 'string' || !options.includes(value)) throw policyError(400, `${label} · valeur invalide.`)
  return value
}

export function policyPath(path: unknown): string {
  try {
    const cleaned = cleanPath(path)
    const parts = cleaned.split('/')
    if (!/^[\x20-\x7e]+$/.test(cleaned) || parts.length > 64 ||
        parts.some(part => part.length > 255 || part.startsWith(' ') || !windowsSafe(part)) || secret(cleaned)) throw new Error()
    return cleaned.toLowerCase()
  } catch {
    throw policyError(400, 'Chemin invalide ou réservé. Utilise un chemin relatif dans l’espace, par ex. docs/guide.md.')
  }
}

function scope(input: Record<string, unknown>, rootAllowed: boolean): Scope {
  if (rootAllowed && input.kind === 'workspace' && input.path === '') return { kind: 'workspace', path: '' }
  const kind = choice(input.kind, KINDS, 'Type de portée')
  return { kind, path: policyPath(input.path) }
}

function covers(outer: Scope, inner: Scope) {
  if (outer.kind === 'workspace') return true
  if (outer.kind === 'file') return inner.kind === 'file' && outer.path === inner.path
  return inner.path === outer.path || inner.path.startsWith(outer.path + '/')
}

function conflictingRules(rules: { scope: Scope; effect: Effect; index: number }[], label: string) {
  for (const [i, first] of rules.entries()) {
    for (const second of rules.slice(i + 1)) {
      if (first.effect === second.effect) continue
      const firstCovers = covers(first.scope, second.scope)
      const secondCovers = covers(second.scope, first.scope)
      if ((firstCovers && secondCovers) ||
          (firstCovers && STRENGTH[first.effect] > STRENGTH[second.effect]) ||
          (secondCovers && STRENGTH[second.effect] > STRENGTH[first.effect])) {
        throw policyError(400, `${label} ${first.index + 1} et ${second.index + 1} se contredisent : la portée englobante rend un effet impossible.`)
      }
    }
  }
}

export function compilePolicy(input: unknown, members: PolicyMember[], storage: string, project: string, revision: number) {
  const value = policyObject(input)
  const roster = new Set(members.map(member => member.id))
  const memberId = (id: unknown) => {
    if (typeof id !== 'string' || !/^mk_[\w-]{16}$/.test(id) || !roster.has(id)) {
      throw policyError(400, 'Le membre sélectionné ne fait plus partie de cet espace.')
    }
    return id
  }
  const teams: Team[] = list(value.teams, 12, 'Équipes').map(row => {
    const team = policyObject(row)
    if (typeof team.id !== 'string' || !/^[\w-]{1,64}$/.test(team.id)) throw policyError(400, 'Identifiant d’équipe invalide.')
    const name = typeof team.name === 'string' ? team.name.trim().normalize('NFC') : ''
    if (!name || name.length > 64 || /\p{C}/u.test(name)) throw policyError(400, 'Choisis un nom d’équipe valide (64 caractères maximum).')
    const members = [...new Set(list(team.members, 50, 'Membres d’une équipe').map(memberId))].sort()
    if (!members.length) throw policyError(400, `L’équipe « ${name} » doit avoir au moins un membre.`)
    return { id: team.id, name, members }
  })
  const byTeam = new Map(teams.map(team => [team.id, team]))
  if (byTeam.size !== teams.length || new Set(teams.map(team => team.name.toLowerCase())).size !== teams.length) {
    throw policyError(400, 'Chaque équipe doit avoir un nom et un identifiant distincts.')
  }
  const rules: Rule[] = list(value.rules, 40, 'Règles').map(row => {
    const rule = policyObject(row)
    const subject = choice(rule.subject, ['member', 'team'], 'Sujet de la règle')
    const subjectId = subject === 'member' ? memberId(rule.subjectId) : rule.subjectId
    if (typeof subjectId !== 'string' || (subject === 'team' && !byTeam.has(subjectId))) {
      throw policyError(400, 'L’équipe sélectionnée est introuvable.')
    }
    const selected = list(rule.operations, OPS.length, 'Opérations').map(op => choice(op, OPS, 'Opération'))
    if (!selected.length) throw policyError(400, 'Chaque règle doit porter sur au moins une opération.')
    return { ...scope(rule, true), subject, subjectId, operations: OPS.filter(op => selected.includes(op)),
      effect: choice(rule.effect, EFFECTS, 'Effet') }
  })
  if (!rules.length) throw policyError(400, 'Ajoute une règle ou utilise Révoquer pour bloquer toute publication.')
  const protections: Protection[] = list(value.protections, 30, 'Protections').map(row => {
    const rule = policyObject(row)
    return { ...scope(rule, false), effect: choice(rule.effect, ['review', 'deny'], 'Protection') }
  })
  conflictingRules(protections.map((scope, index) => ({ scope, index, effect: scope.effect })), 'Les protections')
  const groups = new Map<string, { scope: Rule; effect: Effect; index: number }[]>()
  const facts = [
    `policy_revision(${revision}).`,
    'org(policy_org).',
    `workspace(workspace,policy_org,${JSON.stringify(join(storage, 'blobs', project))},case_insensitive).`,
    'managed_workspace(workspace).',
    'role_permits(writer,create).', 'role_permits(writer,write).', 'role_permits(writer,delete).',
  ]
  const subjects = new Set<string>()
  const clauses = new Set<string>()
  for (const [index, rule] of rules.entries()) {
    const ids = rule.subject === 'member' ? [rule.subjectId] : byTeam.get(rule.subjectId)!.members
    const components = JSON.stringify(rule.path ? rule.path.split('/') : [])
    const kind = rule.kind === 'workspace' ? 'directory' : rule.kind
    for (const id of ids) {
      subjects.add(id)
      for (const op of rule.operations) {
        const key = `${id}:${op}`
        const entries = groups.get(key) ?? []
        entries.push({ scope: rule, effect: rule.effect, index })
        groups.set(key, entries)
        clauses.add(`publication_rule('${id}',workspace,${op === 'modify' ? 'write' : op},${kind},${components},${rule.effect}).`)
      }
    }
  }
  for (const entries of groups.values()) conflictingRules(entries, 'Les règles')
  for (const id of [...subjects].sort()) {
    facts.push(`member('${id}',policy_org).`, `agent_state('${id}',active).`, `workspace_member('${id}',workspace,writer).`)
  }
  for (const protection of protections) {
    clauses.add(`publication_protection(workspace,${protection.kind},${JSON.stringify(protection.path.split('/'))},${protection.effect}).`)
  }
  const definition: PolicyDefinition = { teams, rules, protections }
  const generated = [...facts, ...[...clauses].sort()].join('\n') + '\n'
  if (Buffer.byteLength(generated) > 256 * 1024) throw policyError(400, 'La politique génère trop de faits. Réduis le nombre de portées ou de membres concernés.')
  return { definition, facts: generated }
}

export function policyExample(value: unknown, members: PolicyMember[]) {
  const input = policyObject(value)
  const member = input.member
  if (typeof member !== 'string' || !members.some(item => item.id === member)) throw policyError(400, 'Choisis un membre de l’espace pour la simulation.')
  return { member, operation: choice(input.operation, OPS, 'Opération simulée'), path: policyPath(input.path) }
}

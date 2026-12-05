import { spawn, type ChildProcessWithoutNullStreams } from 'node:child_process'
import { existsSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createInterface } from 'node:readline'
import { fileURLToPath } from 'node:url'

const enginePaths = ['../invariant-policy', '../../invariant-policy'].map(path =>
  fileURLToPath(new URL(path + '/policy/policy_engine.pl', import.meta.url)))

export function policyEnginePath() {
  const path = enginePaths.find(candidate => existsSync(candidate))
  if (!path) throw new Error('Bhavik’s Prolog engine is missing from this host.')
  return path
}

export type PolicyOperation = 'create' | 'modify' | 'delete'
export type PrologDecision = { decision: 'allow' | 'review_required' | 'deny'; reasons: string[] }

type Pending = { resolve: (value: PrologDecision) => void; reject: (error: Error) => void; timeout: NodeJS.Timeout }

export class PolicyProlog {
  private readonly child: ChildProcessWithoutNullStreams
  private readonly directory: string
  private readonly version: number
  private readonly pending: Pending[] = []
  closed = false

  constructor(folder: string, version: number, facts: string) {
    const engine = policyEnginePath()
    this.version = version
    this.directory = mkdtempSync(join(folder, '.policy-'))
    const path = join(this.directory, 'facts.pl')
    try {
      writeFileSync(path, facts, { mode: 0o600, flag: 'wx' })
      const command = process.env.INVARIANT_SWIPL || (existsSync('/opt/homebrew/bin/swipl') ? '/opt/homebrew/bin/swipl' : 'swipl')
      this.child = spawn(command, ['-q', '-g', 'invariant_policy:main', '-t', 'halt', engine, '--', '--facts', path])
    } catch (error) {
      rmSync(this.directory, { recursive: true, force: true })
      throw error
    }
    this.child.stderr.resume()
    this.child.on('error', () => this.close())
    this.child.on('exit', () => this.close())
    this.child.stdin.on('error', () => this.close())
    this.child.stdout.on('error', () => this.close())
    createInterface({ input: this.child.stdout }).on('line', line => this.receive(line)).on('close', () => this.close())
  }

  decide(member: string, operation: PolicyOperation, path: string): Promise<PrologDecision> {
    if (this.closed || this.pending.length >= 128) return Promise.reject(new Error('The workspace policy engine is unavailable.'))
    const request = JSON.stringify({
      agent: member, workspace: 'workspace', op: operation === 'modify' ? 'write' : operation,
      target: { components: path.split('/'), symlink: false, ambiguous: false },
    })
    return new Promise((resolve, reject) => {
      const timeout = setTimeout(() => this.close(), 3000)
      this.pending.push({ resolve, reject, timeout })
      this.child.stdin.write(request + '\n')
    })
  }

  private receive(line: string) {
    try {
      const response = JSON.parse(line)
      const pending = this.pending[0]
      if (!pending || response.policy_revision !== this.version ||
          !['allow', 'review_required', 'deny'].includes(response.decision) ||
          !Array.isArray(response.reasons) || !response.reasons.every((reason: unknown) => typeof reason === 'string') ||
          response.reasons.some((reason: string) => ['engine_error', 'no_policy_loaded'].includes(reason))) {
        this.close()
        return
      }
      this.pending.shift()
      clearTimeout(pending.timeout)
      pending.resolve({ decision: response.decision, reasons: response.reasons })
    } catch {
      this.close()
    }
  }

  close() {
    if (this.closed) return
    this.closed = true
    this.child.stdin.destroy()
    this.child.kill('SIGKILL')
    for (const pending of this.pending.splice(0)) {
      clearTimeout(pending.timeout)
      pending.reject(new Error('The workspace policy engine could not verify this revision.'))
    }
    // A worker's private directory may have already been removed on host shutdown.
    // Cleanup failure must not change the result of a policy transaction.
    try { rmSync(this.directory, { recursive: true, force: true }) } catch { /* trusted state directory */ }
  }
}

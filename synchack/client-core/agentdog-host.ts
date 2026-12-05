import { spawn, type ChildProcess } from 'node:child_process'
import { randomBytes } from 'node:crypto'
import { closeSync, openSync, readFileSync } from 'node:fs'
import { isAbsolute, join } from 'node:path'
import { setTimeout as sleep } from 'node:timers/promises'
import type { DecisionRequest } from '../server/gate.ts'
import { localReview } from '../server/invariant-local-policy.ts'

const MODEL = 'AI45Research/AgentDoG-Step-Qwen3.5-0.8B'

export class AgentDogHost {
  readonly url = new URL(process.env.INVARIANT_AGENTDOG_URL ?? 'http://127.0.0.1:8101')
  readonly token = randomBytes(32).toString('hex')
  private readonly home: string
  private child?: ChildProcess
  private preparing?: Promise<void>

  constructor(home: string) {
    this.home = home
    if (this.url.protocol !== 'http:' || this.url.hostname !== '127.0.0.1' || this.url.pathname !== '/'
      || this.url.username || this.url.password || this.url.search || this.url.hash) {
      throw new Error('AgentDoG must run on the hosting Mac at a loopback HTTP address.')
    }
  }

  get admin() { return this.child ? this.token : undefined }

  private async read(path: '/healthz' | '/v1/assess', request?: DecisionRequest) {
    const response = await fetch(new URL(path, this.url), {
      method: request ? 'POST' : 'GET',
      headers: request ? { 'content-type': 'application/json' } : undefined,
      body: request ? JSON.stringify(request) : undefined,
      signal: AbortSignal.timeout(request ? 15_000 : 1000), redirect: 'error',
    })
    if (!response.ok) throw new Error(`AgentDoG HTTP ${response.status}`)
    const data = await response.json()
    if (data?.model_version !== MODEL) throw new Error('Unexpected AgentDoG model.')
    return data
  }

  async health() {
    return this.read('/healthz').catch(() => null)
  }

  prepare() {
    if (this.preparing) return this.preparing
    this.preparing = this.start().finally(() => { this.preparing = undefined })
    return this.preparing
  }

  private async start() {
    const existing = await this.health()
    if (existing?.ready === true && existing.mock === false) return
    if (!this.child && !existing) {
      let config
      try { config = JSON.parse(readFileSync(join(this.home, 'agentdog.json'), 'utf8')) } catch {
        throw new Error('AgentDoG is unavailable on this Mac. Install the local engine or start its service.')
      }
      if (![config.python, config.adapter, config.model].every(value => typeof value === 'string' && isAbsolute(value))) {
        throw new Error('The local AgentDoG configuration is invalid.')
      }
      const log = openSync(join(this.home, 'agentdog.log'), 'a', 0o600)
      try {
        const child = spawn(config.python, ['-m', 'uvicorn', 'adapter:app', '--app-dir', config.adapter,
          '--host', '127.0.0.1', '--port', this.url.port || '80'], {
          stdio: ['ignore', log, log],
          env: { ...process.env, INVARIANT_AGENTDOG_MODEL_DIR: config.model,
            INVARIANT_AGENTDOG_ADMIN_TOKEN: this.token, AGENTDOG_SETTINGS_PATH: join(this.home, 'agentdog-settings.json') },
        })
        this.child = child
        const clear = () => { if (this.child === child) this.child = undefined }
        child.once('error', clear)
        child.once('exit', clear)
      } finally { closeSync(log) }
    }
    const deadline = Date.now() + 24_000
    while (Date.now() < deadline) {
      const health = await this.health()
      if (health?.ready === true && health.mock === false) return
      if (health?.error || (health && health.mock !== false) || (!health && !this.child && !existing)) break
      await sleep(350)
    }
    throw new Error('AgentDoG is not ready. Check its log on the host Mac and try again.')
  }

  async decide(request: DecisionRequest) {
    const policy = await localReview(request) as {
      decision: string; detector: { verdict: string; reason?: string; model_version?: string }; reason: string; policy_version: string;
    }
    if (policy.decision !== 'review') return policy
    const result = await this.read('/v1/assess', request)
    if (result.event_id !== request.event_id || !['safe', 'risky', 'unknown'].includes(result.verdict)) {
      throw new Error('AgentDoG returned an invalid verdict.')
    }
    policy.detector = { verdict: result.verdict, model_version: MODEL, reason: String(result.reason ?? '').slice(0, 300) }
    return { ...policy, policy_version: 'local-agentdog-review-1', decided_by: 'local+agentdog',
      reason: `AgentDoG reported ${result.verdict}. Owner approval required.` }
  }

  async probe() {
    const health = await this.health()
    return { health: { ok: health !== null, ready: health?.ready === true && health.mock === false,
      mock: false, mode: 'human_review', detector: this.url.origin }, scopes: null }
  }

  close() { this.child?.kill() }
}

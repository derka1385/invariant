// The gated SyncHack host: `npm run invariant:host`. This is the only entry point with the gate;
// `synchack` and `npm run server` behave as before. Separate port and data from the everyday synchack.

import { homedir } from 'node:os'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { startServer } from './server.ts'
import { decisionTokenFromEnv, httpDecide, httpProbe } from './gate.ts'
import { within } from '../shared/paths.ts'

const dataDir = resolve(process.env.INVARIANT_HOME ?? join(homedir(), '.invariant-host'))
// host state (tokens, quarantined content, audit log) must never be inside the synced project
if (within(fileURLToPath(new URL('../..', import.meta.url)), dataDir)) throw new Error(`INVARIANT_HOME must be outside the project folder, not ${dataDir}`)

const url = process.env.INVARIANT_DECISION_URL ?? 'http://127.0.0.1:8102'
const token = decisionTokenFromEnv()
const s = await startServer({
  port: Number(process.env.INVARIANT_PORT ?? 8788),
  dataDir,
  decide: httpDecide(url, { timeoutMs: Number(process.env.INVARIANT_TIMEOUT_MS) || undefined, token }),
  org: process.env.INVARIANT_ORG,
  probe: httpProbe(url, { token }),
  log: line => console.log(`${new Date().toISOString()} ${line}`),
})
console.log(`INVARIANT host on port ${s.port} (plain HTTP: synthetic data only), data in ${dataDir}, decisions from ${url}`)

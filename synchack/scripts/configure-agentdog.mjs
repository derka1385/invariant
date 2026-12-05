import { mkdirSync, readFileSync, realpathSync, statSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const [python, model] = process.argv.slice(2)
if (!python || !model) throw new Error('Usage: node synchack/scripts/configure-agentdog.mjs PYTHON MODEL_DIRECTORY')
// Preserve the virtual environment path rather than resolving its interpreter symlink.
const configuration = {
  python: resolve(python),
  adapter: realpathSync(fileURLToPath(new URL('../../agentdog/', import.meta.url))),
  model: realpathSync(model),
}
if (!statSync(configuration.python).isFile()
  || !statSync(join(configuration.model, 'model-main.safetensors')).isFile()
  || !statSync(join(configuration.model, 'step_inference.py')).isFile()) {
  throw new Error('AgentDoG requires its Python environment, model weights and inference helper.')
}
const home = process.env.INVARIANT_NATIVE_HOME ?? join(homedir(), 'Library', 'Application Support', 'INVARIANT', 'SyncHack')
mkdirSync(home, { recursive: true, mode: 0o700 })
const path = join(home, 'agentdog.json')
const expected = JSON.stringify(configuration, null, 2) + '\n'
try {
  writeFileSync(path, expected, { flag: 'wx', mode: 0o600 })
} catch (error) {
  if (error.code !== 'EEXIST' || readFileSync(path, 'utf8') !== expected) throw error
}
console.log(path)

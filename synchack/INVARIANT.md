# The INVARIANT gate in SyncHack

A copy of SyncHack (see `BASELINE.md` for what existed before) with a server-side gate. Node 24+.

## Run

```sh
cd synchack
npm install
npm test                      # all tests, including test/gate.test.ts
./scripts/two-client-demo.sh  # macOS/Linux: real host, mock service, two clients, temp folders
```

## Demo in one command

```sh
scripts/demo.sh play    # starts everything, plays demo steps 1, 2, 4, 5 with checks, then stops
scripts/demo.sh start   # starts everything and leaves it running, for the live demo
scripts/demo.sh stop    # stops what it started
scripts/demo.sh reset   # stops, and deletes the demo folder
```

It runs the gated host (port 8788), the MOCK decision service (8102) and three CLI clients, `admin`,
`alice` (frontend/) and `bob` (backend/), in `$TMPDIR/invariant-demo`. `start` also writes
`connection.json` there and prints how to open the Security Center on it. `play` checks that:
bob has the project; alice's frontend edit reaches bob; her backend edit and a protected
`frontend/package.json` do not, and the block is logged; after the admin stops her writes her next safe
edit does not reach bob, and after restoring it does. Ports and folder: `INVARIANT_PORT`,
`INVARIANT_MOCK_PORT`, `INVARIANT_DEMO`. Step 3 (prompt injection) and step 6 (measurements) need the
real detector and are not in it. Every decision comes from the mock.

By hand, in two terminals:

```sh
npm run invariant:mock   # MOCK decisions on 127.0.0.1:8102, no Prolog, no model
npm run invariant:host   # gated host on port 8788, data in ~/.invariant-host
```

Clients point at the gated host with `SYNCHACK_SERVER=http://<host>:8788`, and use their own
`SYNCHACK_HOME` so their everyday synchack is left alone. Never run a client on this INVARIANT folder.

**Only `invariant:host` is gated.** `synchack` and `npm run server` are not.

## Security Center (macOS app)

For a native workspace, open INVARIANT and choose **Create a workspace** or **Join a workspace**.
The host's invitation identifies the TLS server. The owner can follow workspace requests under
**Workspace activity** and approve, reject or suspend writes under **Changes**.

On the same local network, open the macOS app or the Windows companion on each device. In a workspace
you own, choose **Invite nearby devices**, select the device and give the recipient the displayed code.
The recipient selects the invitation in the app and enters the code. The host's TLS key is bound to
that code. If multicast discovery is unavailable, use **Copy invitation** and send the full
invitation privately. Windows joins and syncs files while the Mac hosts the workspace.

For an AgentDoG workspace, configure the local model on the Mac that will host it.

```sh
node synchack/scripts/configure-agentdog.mjs /path/to/venv/bin/python /path/to/AgentDoG-model
```

In **Create a workspace**, leave **Analyze changes with AgentDoG** selected. The app starts the
local adapter and checks model readiness before creating the space. The detector's verdict appears in
the decision log. An inspectable change still requires owner approval. If the detector stops
answering, the publication gate withholds the change. macOS and Windows members use the same gate.
Run `node synchack/scripts/verify-nearby-agentdog.mjs` to verify discovery and publication with the
configured real model and isolated test workspaces.

The App can ship with its Node runtime by setting `INVARIANT_NODE_DISTRIBUTION` to an official Node.js
distribution root (containing `bin/node` and `LICENSE`) when running `macos/build-app.sh`.

Workspaces with the default manual policy hold inspectable changes for the owner and block
unreviewable changes, including binary or oversized diffs and conflicts. The app also accepts a
separately configured decision service through `INVARIANT_DECISION_URL` for those workspaces.

Run `node synchack/scripts/verify-native.mjs` from the repository root to verify the app bridge with two
isolated clients and a temporary SQLite database. With `INVARIANT_DECISION_URL` and the matching
`INVARIANT_API_TOKEN`, use the Prolog demo workspace and facts. Set `INVARIANT_VERIFY_AUTO_PUBLISH=1`
when AgentDoG is running to also check publication without human review for a benign edit.
External Prolog facts must already authorize the workspace and members. The app creates the SyncHack
workspace and uses those facts for decisions when an external service is configured.

The **Transfers** tab uses the local SyncHack engine's live, calm and paused modes. A pause applies
to that client. An exchange already under way can finish. The overview's AI route reflects the
detector destination reported by the decision service and, on a selected decision, any detector
attempt recorded by the host. An external provider must be connected through an adapter.

For **IT settings** on the hosting Mac, the app configures its managed AgentDoG adapter automatically.
For a separately managed adapter, run AgentDoG on loopback. Set
`INVARIANT_AGENTDOG_ADMIN_TOKEN` to the same private token for AgentDoG and the native host.
Set `INVARIANT_AGENTDOG_ADMIN_URL` on the native host to that loopback origin, which must match the
detector address advertised by the decision service. Optionally set `AGENTDOG_SETTINGS_PATH` on the
adapter to a private JSON file outside shared workspaces to persist the inference budget across
restarts. The settings route requires both the local workspace owner and the adapter token.

For a host managed through the CLI, on the workspace creator's Mac:

```sh
SYNCHACK_HOME=<the creator's SYNCHACK_HOME> npm run invariant:admin [projectName]
../macos/build-app.sh && open ../macos/dist/INVARIANT.app
```

The first command writes `~/.invariant-admin.json` (an admin token, mode 0600, never inside the project).
The app lists decisions, approves or rejects reviews, stops one member's writes or all writes, and
shows whether the decision service is a mock. Quit an older copy of the app before opening the new one.

## Visual Policy Builder

Open a hosted workspace as its owner and choose **Politiques**. Create a team from the workspace roster or assign a rule to an individual member. Start from a template and choose create, modify or delete, an exact file or directory scope, and an effect. Choose **Tout l’espace** explicitly for a workspace-wide rule. A path protection applies to all members inside that scope.

Use **Vérifier et prévisualiser** to check the draft. The preview loads the generated facts in Bhavik’s Prolog engine and can simulate one operation. Activate the checked draft to publish a new revision. Reload or reopen the builder to edit that revision. Revocation creates a revision that blocks publication until a replacement is activated. Each lifecycle change is recorded with its author, timestamp and digest in the host’s hash-chained audit log.

An active workspace policy blocks unmatched operations. A narrower restriction can tighten a broader rule. Opposing effects at the same scope or an exception that a stronger ancestor would make impossible are rejected. The workspace policy can add a refusal or a review requirement to the existing publication gate. Automatic publication still needs the applicable base policy and a safe detector. A new workspace revision invalidates pending publication decisions and reviews from the previous revision.

The host needs SWI-Prolog on `PATH` or at `INVARIANT_SWIPL`. The macOS package contains the trusted engine source. On macOS, `brew install swi-prolog` provides the runtime. Team membership and rules belong to a single workspace. The builder uses case-insensitive, portable relative paths and controls future synchronization writes. Existing copies and read access are outside the publication policy.

With SWI-Prolog installed, run `node --test test/policy-builder.test.ts` from `synchack/` for the policy lifecycle regressions.

## Real decision service

`policy/` holds a draft Prolog decision service (to be validated by Bhavik) and `agentdog/` an AgentDoG
adapter (to be validated by person 1). The host uses whichever service `INVARIANT_DECISION_URL` points at:

```sh
(cd ../agentdog && .venv/bin/uvicorn adapter:app --port 8101)
(cd ../policy && INVARIANT_DETECTOR_URL=http://127.0.0.1:8101 .venv/bin/uvicorn service:app --port 8102)
npm run invariant:check-service http://127.0.0.1:8102
```

Setup and limits: `policy/README.md`, `docs/agentdog-setup.md`.

## Audit log and refused content

Each member gets a `member_key` (`mk_…`) from the host when they join: they cannot choose it, it stays the
same when they join again, and it is sent to the decision service with every change.

Decisions and admin answers are hash-chained. Check the chain of a host's data folder:

```sh
npm run invariant:verify-audit ~/.invariant-host
```

Deleting the newest rows or rewriting the whole database leaves a valid chain: note the last link it prints
somewhere else. Refused or held content that was never published is deleted 7 days after it was last sent;
each deletion is logged (`action: purge`). Published content is never deleted.

## Human review

Only the project creator can answer. An approval works once, expires after one hour, is bound to the exact
content and base version, asks the decision service again and requires the same `policy_version`. It cannot
override a hard deny. No answer from the service: nothing is published and the review stays pending.
Rejected content stays blocked if sent again. Both halves of a rename are answered together.

## What is changed

| File | Change |
|---|---|
| `server/gate.ts` | new: asks the decision API, enforces the matrix, hash-chained audit log, purge of refused content |
| `server/store.ts` | dry run before commit, commit only what was judged, `member_key`, deletion of unpublished content only |
| `server/invariant-verify-audit.ts`, `server/invariant-check.ts` | new: check the audit chain, check a decision service |
| `server/server.ts` | `/ops` and conflict resolution go through the gate; refused blobs are not downloadable; `GET …/decisions`, `GET …/security`, `POST …/security/(approve\|reject\|suspend)` |
| `server/invariant-host.ts`, `server/invariant-mock.ts`, `server/invariant-admin.ts` | new: entry points |
| `test/gate.test.ts`, `scripts/two-client-demo.sh` | new: checks |

Mock rules: `admin` writes anywhere, `alice` in `frontend/`, `bob` in `backend/`; `package.json`,
`Makefile`, `.synchackignore`, `.claude/` and `protected/` need review; a diff containing
`INVARIANT-DEMO-RISKY` is "risky".

## Not done yet

- The external Prolog service requires workspace and member facts. A Prolog-only configuration holds
  an allowed change for review when there is no detector verdict.
- A test between two physical machines.
- The Security Center is macOS only.

## Limits

- CLI host launched without TLS: use synthetic data on trusted networks. Native hosts use TLS.
- Renames are linked when the content is identical; a rename that also edits the file is judged as two changes.
  A refused half is remembered for 10 minutes.
- A held change stays in the author's folder and is judged again after a reconnect.
- Refused content stays on the host's disk for 7 days, never served, then is deleted.
- SyncHack bug that predates the gate: on macOS, deleting a file received from a teammate raises no file
  event, so the deletion is only sent at the next rescan (reconnect, restart, pause then live).

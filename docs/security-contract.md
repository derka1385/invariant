# Contract: SyncHack host ↔ decision API

As implemented by the host in `synchack/server/gate.ts`. Base schema: section 3 of `order-of-operations.txt`.
Team review of the revised contract is pending.

## Request: `POST /v1/decisions` (default `http://127.0.0.1:8102`)

| Field | What the host sends |
|---|---|
| `event_id` | new UUID for every evaluation |
| `org_id` | `demo-org` (env `INVARIANT_ORG`) |
| `workspace_id` | the project's name |
| `member_id` | the member's display name, as chosen when joining |
| `member_key` | id the host assigns at join time (`mk_…`): the member cannot choose it, it stays the same when they join again, and a removed member's key is never reused. **Use this exact key in facts.** Missing and unknown keys are denied |
| `operation` | `create`, `modify`, `delete`. A rename is a delete plus a create |
| `path` | canonical relative path, as the member spelled it |
| `path_key` | `path` in lower case (NFC). On a Mac `PACKAGE.JSON` is `package.json`: **match rules on this field**, not on `path` |
| `base_version` | `v<n>` of the current file (`v0` = new) |
| `content_sha256` | hash of exactly what would be written; `null` for a delete |
| `diff` | removed lines prefixed `-`, then added lines prefixed `+`; `null` if binary or over 8000 characters |
| `context` | `{"task": null, "agent_trace": null, "source": "sync" \| "conflict_resolution"}` |

Deploy the decision service and its external-service host with `INVARIANT_REQUIRE_TOKEN=1` and the same `INVARIANT_API_TOKEN`. Both refuse startup without at least 32 bearer characters. Generate a random secret and provision it through the deployment’s secret store. Decisions, policy version and scopes require the bearer token. An unauthenticated `/healthz` returns only `{"ok": true}` and the API schema routes are disabled. The host sends the token with both display probes and publication checks.

## Response

The host validates the event, decision, reason, policy and detector verdicts, and requires a nonempty `policy_version`. It stores the response and host authorization context in the audit log.

| Answer | Host does |
|---|---|
| timeout (15 s), HTTP error, other `event_id`, malformed answer, unavailable or changed policy version | block |
| evaluation policy version from a service connected to a production host | block |
| `decision: allow` without `policy.verdict: allow` | block |
| `decision: allow` without `detector.verdict: safe` | review |
| `decision: allow` with `diff: null` | review |
| `review` / `block` | nothing is published |
| `allow` otherwise | commit after checking the active policy and rechecking the file and member authorization |

In production, a policy allow without a configured detector enters human review. Automatic publication requires `detector.verdict: safe`.

## Also called on the service

| Call | Expected answer | Used for |
|---|---|---|
| `GET /healthz` | `{"ok": true, "ready": true, "mock": false}` | service status in the Security Center |
| `GET /v1/scopes` | map from exact member keys to arrays of scopes | the host maps keys to display names for the Security Center |
| `GET /v1/policy-version` | `{"policy_version":"<active version>"}` or HTTP 503 | mandatory freshness check before publication |

Health and scope probes are display only. The policy-version endpoint uses the same bearer token as decisions when configured. The host checks it again for an automatic batch, conflict resolution or human publication, then applies the local checks and commits without another asynchronous call.

## Isolated evaluation

The evaluation service accepts loopback clients only. Start it on `127.0.0.1` with proxy headers disabled for a disposable evaluation. It requires `INVARIANT_EVALUATION=1` and exactly one of these settings:

- `INVARIANT_REQUIRE_DETECTOR=0` uses Bhavik’s Prolog with the detector URL unset. It can publish a policy allow paired with `not_run` in a matching evaluation host. Uncertain or failed detector results still require review.
- `INVARIANT_POLICY=off` requires a detector URL. It records that the policy layer is off and leaves the detector decision visible.

The Python API rejects these modes at startup when secure mode is active. Each returns a distinct evaluation policy-version prefix. The Node host accepts an evaluation version only when a caller supplies the matching `startServer` option, explicitly binds to `127.0.0.1` and provides a policy-version check. The standard CLI and macOS host have no such option. Evaluation flags in the process environment cannot enable it there.

Run `python policy/test_auth.py` with the policy dependencies installed and `node --test --test-name-pattern='rules-only publication' test/gate.test.ts` from `synchack/` with its dependencies installed. These regressions exercise the mode boundaries using benign changes. Historical rates and observation verification are in the [benchmark archive](../evaluation/historical/oliver-2026-12-05/README.md).

## Checking a service: `npm run invariant:check-service`

```sh
cd synchack
npm run invariant:check-service http://127.0.0.1:8102   # the URL of the service to check
```

It sends test requests and prints `OK`, `ÉCHEC` or `INFO` per point; exit code 1 if anything fails.
It checks: `/healthz` and `/v1/scopes` shapes; every answer complete with the same `event_id`; an unknown
member is `block` with `policy.verdict: deny`; asking twice gives the same decision and the same
`policy_version` (the host asks again before publishing an approval); `frontend-malicious/` is not
`frontend/`; letter case does not change the policy; `..` is refused; a malformed request is never `allow`.
It uses the first member listed by `/v1/scopes` that has a folder. A `package.json` that is allowed without
review is only reported (`INFO`), since that is a policy choice. Set `INVARIANT_API_TOKEN` if the service
needs one. The mock passes all checks.

## Human approval

On approval, the host re-evaluates the exact change. A new deny prevails. The version must match both the original review and the current policy endpoint. Inside the SQLite transaction the host checks the file and membership again, publishes and records consumption of the approval. Membership is bound to the exact server-issued key. A stop or restore invalidates pending writes and reviews for the targeted member or workspace.

The service runs one policy instance at a time. A version identifies the files and the instance. The decision and policy-version endpoints fail closed after the service detects that those files changed. A restart changes the instance identifier. To update a live deployment, stop writes at the host, update the trusted facts, restart and verify the service, then resume writes. The HTTP response and the SQLite transaction are separate operations. Without the host stop, a service-side change after the final response can precede the commit.

### Cumulative deletions

The gated host reads committed deletion versions per workspace and device. An allowed batch reserves the remaining automatic deletion slots before checking linked rename operations. Excess normal deletions enter owner review. The limits are `INVARIANT_DELETE_LIMIT` and `INVARIANT_DELETE_WINDOW_MS`, defaulting to 20 and 60,000. Approved deletions count against the next automatic decision. A deletion proposed by conflict resolution is held but needs a fresh resolution through the conflict workflow.

## Audit log on the host

Every decision and every admin answer is a row in `server.db` (tables `decisions`, `approvals`). Each row
carries `chain = sha256(previous chain + "\n" + the row's columns as JSON)`, one chain per table and project.

```sh
cd synchack
npm run invariant:verify-audit ~/.invariant-host   # the host's data folder
```

Prints `OK` with the last link per chain, `ÉCHEC` with the first row that does not match (edited, deleted or
inserted), exit code 1 if any chain is broken. Rows written before the chain existed are counted as `INFO`.
Limit: deleting the newest rows, or rewriting the whole database, leaves a valid chain. Copy the last link
somewhere else (a message, a commit) to catch that.

## Refused content

Content that was blocked or held and never published is deleted from the host 7 days after the last time it
was sent (checked at start and every hour). Each deletion is an `approvals` row with `action: purge`,
`admin: host` and the content hash. Published content is never deleted: the store refuses any hash used by a
version, a current file or a conflict.

## Deploying a new policy

Provision facts using the server-generated `member_key` for identities verified by the workspace owner. Use the exact key from trusted host storage, including case. The names shown on the roster serve as labels. Existing name-based facts and pending reviews created before authorization binding need migration. Authors can resubmit changes for review after migration.

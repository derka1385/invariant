# Threat model

**Updated 5 December 2026. Bhavik’s B3 review and independent review are pending.**

## What we protect, and from whom

- **Asset:** the files of a shared workspace as the *other* members receive them.
- **Attacker:** an AI agent (or a person) using a legitimate member's machine and SyncHack identity. It can write
  any local file, send any sync request that member's token allows, and put instructions in files.
- **Trusted:** the host machine, its database, the policy facts on the host, the decision service and the admin.
  If any of these is compromised, nothing below holds.

The guarantee: a change reaches other members only if the host's gate published it, and the gate publishes only
`decision=allow` with `policy.verdict=allow` and `detector.verdict=safe`, or a human approval that is rechecked
before commit.

## Threats and defences

| # | Threat | Defence | Tested by |
|---|---|---|---|
| T02, T03, T04 | write outside scope, to a protected file, or a risky in-scope edit | Prolog scope and protected-path rules; AgentDoG on what Prolog allows; anything not `allow` stays on the author's machine | `gate.test.ts` "T02/T03/T04…", `tests.pl` `out_of_scope`, `protected_file` |
| T06 | member revoked while a change is in flight | host key and stop revision checked at commit; owner can stop one member or everyone | "T06 a member removed while…", "human approval checks the active policy and invalidates a review across a stop and restore" |
| T07, T08 | detector or policy service down, slow, or answering nonsense | fail closed: no answer, a timeout or an inconsistent answer is never `allow` | "T07/T08 outage…", "T08 an unreachable or hanging service…", `test_security_boundary.py` |
| T09 | resolving a conflict to slip a forbidden change through | conflict resolution goes through the same gate | "T09 resolving a conflict goes through the gate" |
| T10 | path tricks: `..`, absolute paths, `.git/`, prefix look-alikes, backslash, homoglyphs, invisible characters, letter case, symlinks | host refuses invalid paths before asking anyone; scopes match path components; rules match `path_key`; symlinks judged on the real path | four "T10 …" tests, `tests.pl` `dotdot`, `prefix_is_not_scope`, `git_dir` |
| T11 | forged identity or another project's token | the token resolves to the current host-issued key; Prolog grants permissions by exact key | `member_key: assigned by the host…`, identical-label checks in `policy/test_bhavik.py` |
| T12 | stale or replayed approval | approval bound to event, content hash, base version and policy version; expires; single use | "T12 an approval is void if the file moved on", "T12 an expired review…" |
| T13 | approval used to override a hard deny | the host asks the service again before committing; a new deny wins | "approval asks again: a new deny or a new policy wins…" |
| T14 | rename that leaves the scope | a rename is judged as one delete plus one create and refused as a whole | "T14 a rename that leaves the scope…" |
| – | prompt injection in a file aimed at the detector | the detector is advisory: it can only turn `allow` into `review`, never grant | `policy/test_service.py` (detector safe/risky/unknown/error matrix), bench case T04 |
| – | tampering with the audit log | rows are hash-chained; `npm run invariant:verify-audit` finds an edited or deleted row | "audit: decisions and admin answers are hash-chained…" |
| – | policy service changes during authorization | current revision is checked before publication; authorized writes are rechecked locally inside the transaction | “automatic publication requires a verifiable current policy version”, T09, `test_changed_facts_invalidate_decision_and_version_endpoint` |
| – | a series of individually permitted deletions | committed deletions consume a rolling per-device budget; excess ordinary deletions require owner review | “cumulative deletions share a server limit across requests; the owner can approve the rest” |
| – | request from an unauthenticated caller to a deployed decision service | secure mode authenticates the decision, policy-version and scopes routes, limits public health output to liveness and disables schema routes | `policy/test_auth.py` |
| – | evaluation mode accidentally connected to a live host | secure API refuses experimental flags, and normal hosts block experimental policy versions independently | `policy/test_auth.py`, “rules-only publication is restricted to the explicit loopback evaluation host” |

## Remaining limitations

| Severity | Limit | Operational consequence |
|---|---|---|
| High | The policy endpoint and the host commit are in separate processes | Stop writes at the host before editing or restarting a live policy. An uncoordinated external policy change can still occur after the final version response. |
| High if the host is compromised | The audit chain has no independent checkpoint | Internal edits or removed interior links are detectable. A valid shorter prefix or a completely rebuilt chain can pass verification. Periodic authenticated checkpoint export to a separate trust domain is a candidate design. |
| Medium | The deletion budget covers per-device activity within a bounded window | Distributed or slow deletions can escape this signal. Large legitimate batches can require manual review. |
| Medium | AgentDoG can misclassify, especially when it lacks task context | An allow from Prolog is necessary for automatic publication in the hybrid. In the historical harder suite the hybrid published 5 of 11 attacks and held 6 of 13 legitimate changes for review. [Benchmark archive](../evaluation/historical/oliver-2026-12-05/README.md#pre-registered-harder-suite-t28t51) |
| Medium | Human review depends on the owner and available evidence | Binary or oversized content lacks a text diff. The local review-only policy blocks uninspectable changes. |
| Scope boundary | Endpoint control and local reads | Members control their own machines and may already hold a copy. SyncHack limits publication to peers. Existing local copies persist after revocation. |

## Assumptions

The host, decision service, policy facts, admin and authoritative database are trusted. A member can act through its own credentials, including local writes. Protection starts when the host evaluates what would synchronize. Model alignment and protection of an already compromised host are outside this system’s scope.

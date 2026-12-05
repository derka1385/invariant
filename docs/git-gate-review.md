# Git and GitHub integration review

Status on 5 December 2026: prototype validated against local Git repositories and a mock decision service. Keep the Git path independent of the macOS and SyncHack release. The target GitHub API reported `main` as unprotected and returned no rules applying to it.

## Reviewed changes

| Commits | Reviewed behavior |
| --- | --- |
| `208e14d`, `53b5751` | The CLI checks a commit diff, manages worktrees and installs optional hooks. The tests exercise real local repositories and a bare remote with a mock service. |
| `50ea438` | PR membership comes from the target branch revision supplied by GitHub. The CLI compares the allowed branch prefix with the PR author and ignores author metadata in commits. |
| `d12fb1e`, `ac34960` | The job evaluates the diff and reads GitHub issue events for review approval. Approval depends on an owner label and timestamps. |
| `810a425`, `f5802b0` | The prototype removes the push trigger, reads PR commits as objects and pins external Actions by full commit SHA. The pins are adopted in the existing SyncHack CI definition. |
| `04da9ee`, prerequisite `86f7c84` | Documents the Git contract and deployment steps. Its claims about exact-head approvals and mandatory enforcement need the changes below. |

All 34 fork Git and GitHub tests passed in isolation. Those tests use a mock service and fake GitHub event records. They do not prove enforcement on GitHub or compatibility with the production decision service.

## Deployment blockers

| Area | Finding and acceptance condition |
| --- | --- |
| Authenticated identity | The prototype sends `member_key: null`. The integrated service requires the host-issued key. A Git-specific trusted identity mapping must bind the authenticated GitHub principal to a policy subject for the target repository. Use stable GitHub account IDs for the binding and verify the release service with both authorized and unknown principals. |
| Trusted configuration | The base tip is the right source for membership only if that ref and the files used by the verifier are protected. Restrict changes to membership, workflow and policy files to designated owners. Exercise changes to the base branch and retargeted PRs. |
| Approval integrity | Labels are PR state and the prototype compares event times with commit metadata. Use a GitHub approval or equivalent record bound to the reviewed head, base and policy version. Verify stale approvals are invalidated when any of those inputs changes and that an older run cannot authorize a newer diff. |
| Secrets isolation | The workflow reads PR objects without executing their code. Removing the push trigger in this file leaves repository-wide workflow policy and secret availability to be configured separately. Isolate the decision credential to a trusted verifier and limit its permissions. Validate fork and same-repository PRs independently. |
| Mandatory check | The job exits with a verdict on `pull_request_target`. It does not publish an explicit result for the evaluated PR head or test merge commit. Require a check from the trusted integration on the SHA GitHub evaluates and enforce the rule against direct pushes and applicable bypass actors. Demonstrate that missing, stale and failed checks block a merge before enabling the workflow. |
| Local hooks | A local pre-push hook is advisory. A centrally managed pre-receive hook can enforce policy on a self-hosted remote if all relevant writes pass through it. |

Sources for the GitHub enforcement conditions include its official documentation on [trusted `pull_request_target` workflows](https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target), [required checks and commit SHAs](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks) and [approval and check rules](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets).

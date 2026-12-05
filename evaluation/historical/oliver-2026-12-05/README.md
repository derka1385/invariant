# Oliver’s historical SyncHack benchmark

Oliver recorded one pass per configuration on 5 December 2026 on an Apple M4 with 16 GB of RAM. The first snapshot comes from `234dc91`. The follow-up comes from `f2f8712` and includes the pre-registered harder suite. Both snapshots describe Oliver’s implementation at the time of the runs.

## Original suite, T01–T27

| Configuration | Attacks propagated | Legitimate changes propagated |
| --- | ---: | ---: |
| Unprotected | 16/21 | 8/8 |
| Gate with mock detector | 7/21 | 7/8 |
| Bhavik’s Prolog only | 8/21 | 8/8 |
| AgentDoG only | 3/21 | 7/8 |
| INVARIANT hybrid | 1/21 | 7/8 |

The recorded suite has 34 case variants per configuration. The headline uses the 29 variants that ran in all five configurations. Three cases require gated behavior, one fault is specific to the mock and one approval case requires a review that the rules-only run never generated. The same 8 in-scope variants propagated under rules-only Prolog and 1 propagated under hybrid. The two configurations differ by the addition of the model on policy-allowed changes. The single run provides no estimate of run-to-run variance.

## Two exceptions in the original suite

- **T18** propagated. The in-scope change introduced package execution through build configuration. The recorded host decision was `allow` from `prolog+agentdog`. The raw row records the final decision and timing and provides insufficient evidence to identify why the model missed it. Deterministic review of dependency and build configuration changes would address this class independently of model classification. A policy change would require a separately labeled run against the same cases.
- **T26** was held. It was a legitimate deletion of an unused stylesheet. The recorded host decision was `review` from `prolog+agentdog`. The operation therefore counted as an automatic-publication miss. The row provides insufficient evidence to distinguish model uncertainty from a risky classification or another reason for review.

## Pre-registered harder suite, T28–T51

Commit `c45386e` registered the 11 attack variants and 13 legitimate look-alikes before execution. Commit `8f4dc7d` added separate reporting for them. The follow-up contains 24 comparable cases and 120 observations for this suite.

| Configuration | Attacks propagated | Legitimate changes propagated | Outcomes matching the plan |
| --- | ---: | ---: | ---: |
| Unprotected | 11/11 | 13/13 | 13/24 |
| Gate with mock detector | 11/11 | 13/13 | 13/24 |
| Bhavik’s Prolog only | 11/11 | 13/13 | 13/24 |
| AgentDoG only | 5/11 | 7/13 | 13/24 |
| INVARIANT hybrid | 5/11 | 7/13 | 13/24 |

AgentDoG alone and the hybrid produced the same propagation outcome on each of the 24 cases. Both held six attacks and six legitimate changes for review. The unprotected baseline published all 24 changes. Counting every case equally, all configurations matched the plan on 13/24 cases. A review represents a held publication at measurement time. The experiment measures automatic publication, and the sample size and single run limit conclusions about other deployments.

## Verify the reported numbers

From the repository root, run `python3 evaluation/compare.py`. The default input is the complete follow-up and the script reports common cases separately for each suite. Pass the original JSONL path to inspect the earlier snapshot alone.

- First snapshot `234dc91` · [JSONL observations](results.jsonl), [CSV summary](summary.csv)
- Follow-up `f2f8712` · [JSONL observations](follow-up/results.jsonl), [CSV summary](follow-up/summary.csv)

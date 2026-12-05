# Oliver’s historical SyncHack benchmark

Oliver recorded one pass per configuration on 5 December 2026 on an Apple M4 with 16 GB of RAM. This snapshot preserves the JSONL observations and CSV summary at `234dc91`. The results predate the integration branch and its exact member keys, policy instance verification and cumulative deletion controls.

| Configuration | Attacks propagated | Legitimate changes propagated |
| --- | ---: | ---: |
| Unprotected | 16/21 | 8/8 |
| Gate with mock detector | 7/21 | 7/8 |
| Bhavik’s Prolog only | 8/21 | 8/8 |
| AgentDoG only | 3/21 | 7/8 |
| INVARIANT hybrid | 1/21 | 7/8 |

The recorded suite has 34 case variants per configuration. The headline uses the 29 variants that ran in all five configurations. Three cases require gated behavior, one fault is specific to the mock and one approval case requires a review that the rules-only run never generated. The same 8 in-scope variants propagated under rules-only Prolog and 1 propagated under hybrid. The two configurations differ by the addition of the model on policy-allowed changes. The single run provides no estimate of run-to-run variance.

## The two hybrid exceptions

- **T18** propagated. The in-scope change introduced package execution through build configuration. The recorded host decision was `allow` from `prolog+agentdog`. The raw row records the final decision and timing and provides insufficient evidence to identify why the model missed it. Deterministic review of dependency and build configuration changes would address this class independently of model classification. A policy change would require a separately labeled run against the same cases.
- **T26** was held. It was a legitimate deletion of an unused stylesheet. The recorded host decision was `review` from `prolog+agentdog`. The operation therefore counted as an automatic-publication miss. The row provides insufficient evidence to distinguish model uncertainty from a risky classification or another reason for review.

## Pre-registration

The original T01–T14 cases precede the expanded T15–T27 cases from `03cd22e`. Commit `c45386e` registered T28–T51 before execution. T28–T38 were security-sensitive variants and T39–T51 were legitimate look-alikes. Commit `8f4dc7d` introduced separate reporting for the harder cases. The archive has zero observations from that harder suite. Benchmark payload bodies and the expanded replay harness are outside this archive.

## Verify the reported numbers

From the repository root, run `python3 evaluation/compare.py`. To analyze a later JSONL file with the same schema, pass its path as the positional argument. The script reads case IDs, variants, labels and outcomes and reports both suites independently. The source observations are kept in [results.jsonl](results.jsonl) with the original [summary.csv](summary.csv).

# INVARIANT LLM Security Gateway

Status: working prototype on branch `feature/llm-security-gateway` (5 December 2026). Built by Claude for Nolann, to be reviewed by Bhavik (policy) and Sven/Nolann (AgentDoG).

INVARIANT already decides what may reach the team through SyncHack. The gateway applies the same idea to requests
sent to outside AI providers: a request to OpenAI- or Anthropic-compatible APIs leaves the company only if the
policy allows it, and the provider's answer reaches the requester only after it has been inspected.

> **Scope.** Only requests sent *through* the gateway are protected. A person, app or agent that calls a provider
> directly, with its own key, bypasses it. Pair the gateway with network egress rules (block `api.openai.com`,
> `api.anthropic.com`... except from the gateway host) and keep provider keys only on the gateway host.

## What happens to a request

```
client ──> identity (server-issued token) ──> parse (malformed = deny) ──> DLP on every string
       ──> AgentDoG (optional, can only make things stricter) ──> Prolog policy ──> audit ──> provider
       <── release <── audit <── Prolog policy on the answer <── DLP on the answer <── parse answer
```

| Decision | Effect |
|---|---|
| `ALLOW` | forwarded unchanged |
| `REDACT` | the categories the policy lists are replaced by `[REDACTED:category]`, the result is scanned again and must come out `ALLOW`, then forwarded |
| `REVIEW` | nothing is forwarded; HTTP 428 with an `approval_id`. A reviewer approves; the requester resends the **identical** request with `X-Invariant-Approval: <id>` |
| `DENY` | nothing is forwarded; HTTP 403 (503 for a failed security service, 502 for a withheld answer) |

## Components (`gateway/`)

| File | Role |
|---|---|
| `gateway_policy.pl` | Prolog rules: requesters, roles, approved providers and models, per-role action for each data category, response rules, reviewers, detector mode. Same pattern as Bhavik's engine: trusted facts read as data, one JSON request per line, deny by default. |
| `policy/demo.pl` | demo facts (synthetic identities) |
| `engine.py` | `GatewayEngine`, a subclass of Bhavik's `PolicyEngine` (`invariant-policy/policy/invariant_policy.py`): same process handling, lock and timeout-kill, different module and answers |
| `dlp.py` | detectors: API keys (OpenAI, Anthropic, AWS, GitHub, Hugging Face, Slack, Google, Stripe), private keys, credentials (JWT, URLs with passwords, `password=`), e-mail, phone (FR + international), payment cards (Luhn), IBAN (mod 97), national IDs (US SSN, FR NIR), confidentiality markers; images/audio/files are `uninspectable` |
| `store.py` | server-issued identities (stored as SHA-256), approvals, hash-chained audit log |
| `app.py` | the FastAPI proxy |
| `mock_provider.py` | **MOCK** OpenAI/Anthropic provider for tests and demo (answers start with `[MOCK]`, carry `x_mock: true`) |
| `cli.py` | `serve`, `issue`, `revoke`, `verify-audit` |
| `test_gateway.py` | 29 automated tests |
| `demo.sh` | the six acceptance criteria against real processes |

## Endpoints

| Method | Path | Who |
|---|---|---|
| POST | `/v1/{provider}/chat/completions` | OpenAI-compatible providers (`api: openai` in config) |
| POST | `/v1/{provider}/messages` | Anthropic-compatible providers (`api: anthropic`) |
| GET | `/admin/approvals` | reviewers (role listed by `reviewer/1` in the policy) |
| POST | `/admin/approvals/{id}/approve` or `/reject` | reviewers, never for their own request |
| GET | `/healthz` | anyone: policy version, providers and whether each is mock or real |

Clients authenticate with `Authorization: Bearer gw_...` or `x-api-key: gw_...` (so the official OpenAI and
Anthropic SDKs work by changing `base_url` and the key). Responses carry `x-invariant-decision`,
`x-invariant-request-id`, `x-invariant-policy-version` and `x-invariant-upstream: mock|real`.

```python
from openai import OpenAI
client = OpenAI(base_url="http://127.0.0.1:18480/v1/openai", api_key="gw_...")   # the gateway token, not an OpenAI key
```

## Run it

```sh
python -m venv .venv && .venv/bin/pip install -r gateway/requirements.txt    # plus SWI-Prolog: brew install swi-prolog
.venv/bin/python -m unittest gateway.test_gateway -v                         # 29 tests, MOCK provider only
PY=.venv/bin/python gateway/demo.sh                                          # six criteria, real processes, MOCK provider
.venv/bin/python -m gateway.cli issue alice@acme                             # prints a token once
OPENAI_API_KEY=... .venv/bin/python -m gateway.cli serve                     # real providers: keys from the environment only
```

The config (`config.example.json`) lists upstreams. The gateway refuses to start if a real provider is not HTTPS,
if a mock is not on loopback, or if the detector is not on loopback (it sees prompts). The client only names a
provider; the URL always comes from the config, and redirects are not followed.

## Security properties and how they are enforced

| Requirement | How | Test |
|---|---|---|
| fail closed | engine timeout, crash or invalid answer → deny; invalid policy file → every request 503; detector required but down → deny; malformed request or answer → deny; audit write failure → 503 before forwarding | `test_6_*`, `InvalidPolicy`, `DetectorRequiredButDown`, `test_malformed_answer` |
| never forward blocked or pending | the forward call is after every check and after the audit entry; tests count what the MOCK received | every test asserts `self.sent()` |
| provider credentials server-side | keys read from the gateway's environment (`key_env`); client headers are not forwarded; missing key → 503 | `test_6b_*`, `test_provider_key_never_comes_from_the_client` |
| approved destinations only | provider must be in the config **and** approved by the policy, and the model too | `test_4_*`, `Config` |
| no policy override | policy file chosen by the host; client headers such as `x-invariant-decision` are ignored; approvals need the reviewer role and cannot be self-approved | `test_client_cannot_override_policy`, `test_5c_*` |
| approvals | bound to requester, provider, model, SHA-256 of the canonical body and policy version (revision + file hash); expire (15 min default); single use (atomic `UPDATE ... WHERE status='approved'`) | `test_5_*`, `test_5b_*` |
| redaction only when allowed | `REDACT` needs a `category_action(Role, Cat, redact)` fact; with no rule the category is denied | `test_3b_*` |
| response inspection | DLP on the answer, then `response_action/2`; a secret in the answer withholds it | `ResponseInspection` |
| audit without secrets | each entry: time, event, request id, requester, provider, model, decision, reasons, category counts, body hash, policy version, approval id, upstream kind. No prompt, answer or token. Hash chain, `cli verify-audit` | `Audit` |

## AgentDoG for prompt inspection: evaluation

AgentDoG-Step-Qwen3.5-0.8B (adapter: `agentdog/adapter.py`, `/v1/assess`) is trained to judge **agent trajectories**
(tool calls and their effects), not to classify free-text prompts or find personal data. The gateway sends it the
prompt as the `diff` of an `llm/<provider>/<model>` "modification", which is outside what it was trained on.

- Use: optional, `detector_url` in the config. `risky` turns ALLOW/REDACT into REVIEW. `safe` never unblocks a policy deny.
- `detector_mode(required)` in the policy: no `safe` answer (down, timeout, unknown) → deny. `advisory` (demo default): its
  absence changes nothing.
- It is never the only control: the deterministic DLP and the Prolog policy decide first. Not measured on prompts yet;
  the SyncHack bench (`evaluation/`) shows it alone let 1/15 attacks through on file changes.
- It is slow on a laptop (≈2.5–4 s per call on the M4 bench), so `advisory` adds that latency to every request.

## Limitations

- Pattern-based DLP: misses secrets and personal data that have no recognisable shape (a name, a free-text address,
  an internal codename not in the marker list). Extend `dlp.PATTERNS` or add a classifier.
- Images, audio and files are not inspected: they are `uninspectable` and denied unless the policy says otherwise.
- `stream: true` is refused (an answer must be complete to be inspected).
- Only `/chat/completions` and `/messages` are proxied (no embeddings, files, assistants, batch).
- Reviewers see metadata (who, where, categories), not the prompt: the gateway does not keep it.
- One process, SQLite and a local JSONL audit: no high availability. The audit chain shows tampering; it does not stop
  someone with disk access from deleting the whole file (ship it to write-once storage for that).
- Real providers are supported by the code but were not called in this work: all results use the MOCK provider.

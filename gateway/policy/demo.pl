% Demo gateway policy. Synthetic identities, no real people. Lives with the host, never in a synced workspace.
policy_revision("gw-demo-2026-12-05.1").

requester('alice@acme', engineer, active).
requester('bob@acme', support, active).
requester('agent-ci@acme', agent, active).
requester('mallory@acme', engineer, revoked).
requester('rita@acme', security, active).

reviewer(security).

provider('mock-openai').
provider('mock-anthropic').
provider(openai).
provider(anthropic).
model('mock-openai', 'gpt-4o-mini').
model('mock-anthropic', 'claude-sonnet-5-5').
model(openai, 'gpt-4o-mini').
model(anthropic, 'claude-sonnet-5-5').

may_use(engineer, 'mock-openai').
may_use(engineer, 'mock-anthropic').
may_use(engineer, openai).
may_use(engineer, anthropic).
may_use(support, 'mock-anthropic').
may_use(support, anthropic).
may_use(agent, 'mock-openai').

% Request side: what each role may send. No rule = deny.
category_action(engineer, email, redact).
category_action(engineer, phone, redact).
category_action(engineer, confidential, review).
category_action(support, email, redact).
category_action(support, phone, redact).
category_action(support, payment_card, redact).
category_action(support, confidential, deny).
category_action(agent, confidential, review).
% api_key, private_key, credential, iban, national_id, uninspectable: no rule, so denied for everyone.

% Response side: what may come back to the requester.
response_action(email, allow).
response_action(phone, redact).
response_action(payment_card, redact).
response_action(confidential, allow).
% secrets in a provider answer: no rule, so the answer is withheld.

detector_mode(advisory).

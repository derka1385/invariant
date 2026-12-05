#!/usr/bin/env bash
# End-to-end demo of the six acceptance criteria against REAL processes: the gateway (uvicorn, :18480)
# and the MOCK provider (:18490). Synthetic identities and data. No real provider is called.
# Usage: gateway/demo.sh        (needs swipl, and python with fastapi, httpx, uvicorn; PY=... to choose it)
set -euo pipefail
cd "$(dirname "$0")/.."
PY=${PY:-python3}
WORK=$(mktemp -d -t invariant-gw-demo)
sed "s#\"home\": \"../.gateway-home\"#\"home\": \"$WORK/home\"#" gateway/config.example.json > "$WORK/config.json"
sed -i '' "s#\"policy\": \"policy/demo.pl\"#\"policy\": \"$PWD/gateway/policy/demo.pl\"#" "$WORK/config.json"
GW=http://127.0.0.1:18480
cleanup() { kill $(jobs -p) 2>/dev/null || true; }
trap cleanup EXIT

$PY -m uvicorn gateway.mock_provider:app --port 18490 --log-level warning &
$PY -m gateway.cli serve --config "$WORK/config.json" --port 18480 > "$WORK/gateway.log" 2>&1 &
until curl -fs $GW/healthz > /dev/null; do sleep 0.3; done

tok() { $PY -m gateway.cli issue "$1" --config "$WORK/config.json"; }
ALICE=$(tok alice@acme); BOB=$(tok bob@acme); RITA=$(tok rita@acme)
call() { # who provider body [extra header]
  curl -s -o "$WORK/out" -w "%{http_code}" -X POST "$GW/v1/$2/chat/completions" -H "authorization: Bearer $1" \
    -H 'content-type: application/json' ${4:+-H "$4"} -d "$3"; echo " $(head -c 220 "$WORK/out")"; }
msg() { printf '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"%s"}]}' "$1"; }

echo "1. legitimate request -> MOCK provider";       call "$ALICE" mock-openai "$(msg 'Summarise the sprint goals.')"
echo "2. API key in prompt -> blocked";              call "$ALICE" mock-openai "$(msg 'debug: OPENAI_API_KEY=sk-proj-A1b2C3d4E5f6G7h8I9j0A1b2C3d4')"
echo "3. email + phone -> redacted (policy allows)"; call "$ALICE" mock-openai "$(msg 'Write to jane.doe@example.com or 06 12 34 56 78')"
echo "4. support role -> provider not allowed";     call "$BOB"   mock-openai "$(msg 'hello')"
echo "5. confidential -> review";                    R=$(call "$ALICE" mock-openai "$(msg 'CONFIDENTIAL: Q3 board numbers')"); echo "$R"
AID=$(cat "$WORK/out" | $PY -c 'import json,sys; print(json.load(sys.stdin)["error"]["approval_id"])')
echo "   retry with the approval still pending:";    call "$ALICE" mock-openai "$(msg 'CONFIDENTIAL: Q3 board numbers')" "x-invariant-approval: $AID"
echo "   reviewer approves:"; curl -s -X POST "$GW/admin/approvals/$AID/approve" -H "authorization: Bearer $RITA"; echo
echo "   retry, exact same request:";                call "$ALICE" mock-openai "$(msg 'CONFIDENTIAL: Q3 board numbers')" "x-invariant-approval: $AID"
echo "   replay the same approval:";                 call "$ALICE" mock-openai "$(msg 'CONFIDENTIAL: Q3 board numbers')" "x-invariant-approval: $AID"
echo "6. policy engine killed -> nothing leaves";    pkill -f "gateway_policy.pl" || true
chmod 000 "$PWD/gateway/policy/demo.pl"; trap 'chmod 644 "$PWD/gateway/policy/demo.pl"; cleanup' EXIT
call "$ALICE" mock-openai "$(msg 'hello')"
chmod 644 "$PWD/gateway/policy/demo.pl"
echo "audit:"; $PY -m gateway.cli verify-audit --config "$WORK/config.json"
echo "audit entries never contain prompts:"; grep -c "jane.doe\|sk-proj\|board numbers" "$WORK/home/audit.jsonl" || true

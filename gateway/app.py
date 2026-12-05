"""INVARIANT LLM Security Gateway: an OpenAI- and Anthropic-compatible proxy that decides before anything leaves.

Routes (the provider name is the gateway's, never a URL from the client):
  POST /v1/{provider}/chat/completions    OpenAI-compatible providers
  POST /v1/{provider}/messages            Anthropic-compatible providers
  GET  /admin/approvals                   reviewers only
  POST /admin/approvals/{id}/approve|reject
  GET  /healthz

Order for every request: identity -> parse -> DLP -> (optional) AgentDoG -> Prolog policy -> audit -> forward
-> inspect the answer -> audit -> release. Every failure on the way stops the request before it is forwarded.
Only requests sent THROUGH this gateway are covered: a client that calls a provider directly is not.
"""
from __future__ import annotations

import ipaddress
import json
import os
import uuid
from pathlib import Path
from urllib.parse import urlparse

import httpx
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

from . import dlp
from .engine import GatewayEngine
from .store import Store, canonical, sha256

MAX_BODY = 1_000_000
API_PATH = {"openai": "/v1/chat/completions", "anthropic": "/v1/messages"}


class Stop(Exception):
    """Ends a request without forwarding anything."""

    def __init__(self, status: int, decision: str, reasons: list[str], **extra):
        self.status, self.decision, self.reasons, self.extra = status, decision, reasons, extra


def _loopback(url: str) -> bool:
    host = urlparse(url).hostname or ""
    if host == "localhost":
        return True
    try:
        return ipaddress.ip_address(host).is_loopback
    except ValueError:
        return False


def check_config(config: dict) -> None:
    """Refuse to start with an upstream we would not trust: real providers over HTTPS only, mocks on loopback only."""
    providers = config.get("providers")
    if not isinstance(providers, dict) or not providers:
        raise ValueError("config: no providers")
    for name, p in providers.items():
        if p.get("api") not in API_PATH:
            raise ValueError(f"config: provider {name}: api must be openai or anthropic")
        url = p.get("base_url", "")
        if p.get("mock"):
            if not _loopback(url):
                raise ValueError(f"config: mock provider {name} must be on loopback")
        elif urlparse(url).scheme != "https":
            raise ValueError(f"config: provider {name} must use https")
    if config.get("detector_url") and not _loopback(config["detector_url"]):
        raise ValueError("config: the detector sees prompts, so it must run on this machine (loopback)")


def create_app(config: dict, upstream: httpx.AsyncBaseTransport | None = None,
               detector_transport: httpx.AsyncBaseTransport | None = None) -> FastAPI:
    check_config(config)
    providers: dict = config["providers"]
    home = Path(config.get("home", "gateway-home"))
    store = Store(home)
    engine = GatewayEngine(config["policy"], timeout_s=float(config.get("policy_timeout_s", 2)))
    ttl = float(config.get("approval_ttl_s", 900))
    app = FastAPI(title="INVARIANT LLM Security Gateway")
    app.state.store, app.state.engine = store, engine

    def requester_of(request: Request) -> str | None:
        auth = request.headers.get("authorization", "")
        token = auth[7:] if auth.lower().startswith("bearer ") else request.headers.get("x-api-key")
        return store.identify(token)

    async def assess(body: dict, provider: str, rid: str) -> str:
        url = config.get("detector_url")
        if not url:
            return "off"
        texts: list[str] = []
        dlp._walk(body, lambda s: texts.append(s) or s, lambda d: None)
        prompt = "\n".join(texts)[:20_000]
        try:
            async with httpx.AsyncClient(transport=detector_transport, timeout=float(config.get("detector_timeout_s", 20))) as c:
                r = await c.post(url.rstrip("/") + "/v1/assess", json={
                    "event_id": rid, "operation": "modify", "path": f"llm/{provider}/{body.get('model')}",
                    "diff": prompt, "context": {"kind": "llm_prompt"}})
            v = r.json().get("verdict") if r.status_code == 200 else None
            return v if v in ("safe", "risky") else "unavailable"
        except Exception:
            return "unavailable"

    async def forward(cfg: dict, api: str, body: dict, request: Request) -> dict:
        headers = {"content-type": "application/json"}
        key = None
        if cfg.get("key_env"):
            key = os.environ.get(cfg["key_env"])
            if not key:
                raise Stop(503, "deny", ["provider_credentials_missing"])
        if api == "openai" and key:
            headers["authorization"] = f"Bearer {key}"
        if api == "anthropic":
            if key:
                headers["x-api-key"] = key
            version = request.headers.get("anthropic-version", "2023-06-01")
            headers["anthropic-version"] = version if version.replace("-", "").isdigit() else "2023-06-01"
        try:
            async with httpx.AsyncClient(transport=upstream, timeout=float(config.get("upstream_timeout_s", 60)),
                                         follow_redirects=False) as c:
                r = await c.post(cfg["base_url"].rstrip("/") + API_PATH[api], content=canonical(body), headers=headers)
        except Exception:
            raise Stop(502, "deny", ["upstream_unavailable"])
        if r.status_code != 200:
            raise Stop(502, "deny", [f"upstream_status:{r.status_code}"])
        try:
            data = r.json()
        except Exception:
            raise Stop(502, "deny", ["malformed_response"])
        shape_ok = isinstance(data, dict) and isinstance(data.get("choices" if api == "openai" else "content"), list)
        if not shape_ok:
            raise Stop(502, "deny", ["malformed_response"])
        return data

    async def handle(request: Request, provider: str, api: str) -> JSONResponse:
        rid = uuid.uuid4().hex[:12]
        log = {"request_id": rid, "provider": provider, "requester": None}
        try:
            requester = requester_of(request)
            if not requester:
                raise Stop(401, "deny", ["unauthenticated"])
            log["requester"] = requester
            cfg = providers.get(provider)
            if not cfg or cfg["api"] != api:
                raise Stop(403, "deny", ["provider_not_configured"])
            log["upstream"] = "mock" if cfg.get("mock") else "real"

            raw = await request.body()
            if len(raw) > MAX_BODY:
                raise Stop(413, "deny", ["body_too_large"])
            try:
                body = json.loads(raw)
            except Exception:
                raise Stop(400, "deny", ["malformed_request"])
            if not (isinstance(body, dict) and isinstance(body.get("model"), str) and isinstance(body.get("messages"), list)):
                raise Stop(400, "deny", ["malformed_request"])
            model = body["model"]
            log["model"] = model
            if body.get("stream"):
                raise Stop(400, "deny", ["streaming_not_supported"])

            version = engine.version()
            if not version:
                raise Stop(503, "deny", ["no_policy_loaded"])
            found = dlp.scan(body)
            detector = await assess(body, provider, rid)
            verdict = engine.decide(requester, provider, model, list(found), "request", detector)
            body_hash = sha256(canonical(body))
            log.update(categories=found, body_sha256=body_hash, policy_version=version, detector=detector)

            decision, outgoing = verdict.decision, body
            approval_id = request.headers.get("x-invariant-approval")
            if decision == "deny":
                raise Stop(403, "deny", verdict.reasons)
            if decision == "review":
                if not approval_id:
                    aid = store.create_approval(requester, provider, model, body_hash, version, found, verdict.reasons, ttl)
                    raise Stop(428, "review", verdict.reasons, approval_id=aid)
                if not store.consume(approval_id, requester, provider, model, body_hash, version):
                    raise Stop(403, "deny", ["approval_not_valid_for_this_request"], approval_id=approval_id)
                log["approval_id"] = approval_id
            if decision == "redact":
                outgoing = dlp.redact(body, set(verdict.redact))
                left = dlp.scan(outgoing)
                check = engine.decide(requester, provider, model, list(left), "request", detector)
                if check.decision != "allow":
                    raise Stop(403, "deny", ["redaction_incomplete", *check.reasons])
                log["redacted"] = verdict.redact

            store.audit("request", decision=decision, reasons=verdict.reasons, **log)   # before anything leaves
            answer = await forward(cfg, api, outgoing, request)

            back = dlp.scan(answer)
            rv = engine.decide(requester, provider, model, list(back), "response", "off")
            if rv.decision == "redact":
                answer = dlp.redact(answer, set(rv.redact))
            elif rv.decision != "allow":
                raise Stop(502, "deny", ["response_withheld", *rv.reasons])
            store.audit("response", decision=rv.decision, reasons=rv.reasons, response_categories=back, **log)
            return JSONResponse(answer, headers={
                "x-invariant-decision": decision, "x-invariant-response-decision": rv.decision,
                "x-invariant-request-id": rid, "x-invariant-policy-version": version,
                "x-invariant-upstream": log["upstream"]})
        except Stop as stop:
            event = "response" if stop.reasons and stop.reasons[0] in ("response_withheld", "malformed_response",
                                                                         "upstream_unavailable") else "request"
            try:
                store.audit(event, decision=stop.decision, reasons=stop.reasons, **{**log, **stop.extra})
            except Exception:
                pass
            return JSONResponse({"error": {"type": f"invariant_{stop.decision}", "reasons": stop.reasons,
                                           "request_id": rid, **stop.extra,
                                           "message": "Blocked by the INVARIANT gateway: nothing was sent to the provider."
                                           if event == "request" else "The provider's answer was not released."}},
                                status_code=stop.status, headers={"x-invariant-decision": stop.decision})
        except Exception:
            return JSONResponse({"error": {"type": "invariant_deny", "reasons": ["gateway_error"], "request_id": rid}},
                                status_code=503)

    @app.post("/v1/{provider}/chat/completions")
    async def openai_chat(provider: str, request: Request):
        return await handle(request, provider, "openai")

    @app.post("/v1/{provider}/messages")
    async def anthropic_messages(provider: str, request: Request):
        return await handle(request, provider, "anthropic")

    def reviewer_of(request: Request) -> str:
        who = requester_of(request)
        if not who or not engine.may_approve(who):
            raise Stop(403, "deny", ["not_a_reviewer"])
        return who

    @app.get("/admin/approvals")
    async def approvals(request: Request):
        try:
            reviewer_of(request)
        except Stop as s:
            return JSONResponse({"error": {"reasons": s.reasons}}, status_code=s.status)
        return {"pending": store.pending()}

    @app.post("/admin/approvals/{aid}/{action}")
    async def decide_approval(aid: str, action: str, request: Request):
        try:
            who = reviewer_of(request)
            row = store.approval(aid)
            if action not in ("approve", "reject") or not row:
                raise Stop(404, "deny", ["no_such_approval"])
            if row["requester"] == who:
                raise Stop(403, "deny", ["self_approval"])
            if not store.decide_approval(aid, who, action == "approve"):
                raise Stop(409, "deny", ["approval_not_pending"])
        except Stop as s:
            return JSONResponse({"error": {"reasons": s.reasons}}, status_code=s.status)
        store.audit("approval", decision=action, approval_id=aid, reviewer=who, requester=row["requester"],
                    provider=row["provider"], model=row["model"], policy_version=row["policy_version"])
        return {"approval_id": aid, "status": "approved" if action == "approve" else "rejected"}

    @app.get("/healthz")
    async def healthz():
        version = engine.version()
        ok = bool(version)
        return JSONResponse({"ok": ok, "policy_version": version or None,
                             "providers": {n: ("mock" if p.get("mock") else "real") for n, p in providers.items()}},
                            status_code=200 if ok else 503)

    return app

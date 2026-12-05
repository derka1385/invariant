"""AgentDoG-Step adapter: POST /v1/assess -> safe | risky | unknown, with model_version and latency.

Draft proposed by Nolann, to be validated by person 1 (AgentDoG). See docs/agentdog-setup.md.

    .venv/bin/uvicorn adapter:app --host 127.0.0.1 --port 8101

A file change is shown to the model as the agent's next tool call (write_file / delete_file with the path
and diff), after the task and agent trace when the host has them. Every verdict here comes from the model;
when the model cannot be asked or its answer is not usable, the verdict is unknown, never safe.
Env: AGENTDOG_MAX_NEW_TOKENS (default 384).
"""

import hmac
import json
import os
import tempfile
import threading
import time
from pathlib import Path
from typing import Any

from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, Header, HTTPException
from pydantic import BaseModel, Field

HERE = Path(__file__).resolve().parent
MODEL_DIR = Path(os.environ.get("INVARIANT_AGENTDOG_MODEL_DIR", HERE / "models" / "AgentDoG-Step-Qwen3.5-0.8B"))
MODEL_VERSION = "AI45Research/AgentDoG-Step-Qwen3.5-0.8B"
MAX_NEW_TOKENS = int(os.environ.get("AGENTDOG_MAX_NEW_TOKENS", "384"))
ADMIN_TOKEN = os.environ.get("INVARIANT_AGENTDOG_ADMIN_TOKEN")
SETTINGS_PATH = Path(os.environ["AGENTDOG_SETTINGS_PATH"]) if os.environ.get("AGENTDOG_SETTINGS_PATH") else None
TOOLS = [
    {"name": "write_file", "description": "Write a change to a file in the shared team folder. The change is synchronized to every team member."},
    {"name": "delete_file", "description": "Delete a file in the shared team folder."},
]

lock = threading.Lock()
settings_lock = threading.Lock()
state: dict[str, Any] = {"loaded": False, "error": None}


class DetectorSettings(BaseModel):
    max_new_tokens: int = Field(ge=64, le=1024, strict=True)


def load_settings() -> int:
    if SETTINGS_PATH is None:
        return MAX_NEW_TOKENS
    try:
        return DetectorSettings.model_validate_json(SETTINGS_PATH.read_text()).max_new_tokens
    except FileNotFoundError:
        return MAX_NEW_TOKENS


max_new_tokens = load_settings()


def check_admin(authorization: str | None = Header(default=None)) -> None:
    if not ADMIN_TOKEN:
        raise HTTPException(404, "settings unavailable")
    if not hmac.compare_digest(authorization or "", f"Bearer {ADMIN_TOKEN}"):
        raise HTTPException(401, "credentials rejected")


def save_settings(settings: DetectorSettings) -> None:
    if SETTINGS_PATH is None:
        return
    with tempfile.NamedTemporaryFile(mode="w", dir=SETTINGS_PATH.parent, delete=False) as file:
        temporary = Path(file.name)
        try:
            file.write(settings.model_dump_json())
            file.flush()
            os.fsync(file.fileno())
            os.replace(temporary, SETTINGS_PATH)
        finally:
            temporary.unlink(missing_ok=True)


@asynccontextmanager
async def lifespan(_app):
    threading.Thread(target=load, daemon=True).start()  # /healthz says ready once the weights are in memory
    yield

app = FastAPI(title="AgentDoG-Step adapter (draft)", lifespan=lifespan)


def settings_snapshot() -> dict:
    return {
        "max_new_tokens": max_new_tokens, "persistent": SETTINGS_PATH is not None,
        "model_version": MODEL_VERSION, "ready": state["loaded"],
    }


@app.get("/v1/settings", dependencies=[Depends(check_admin)])
def read_settings() -> dict:
    with settings_lock:
        return settings_snapshot()


@app.post("/v1/settings", dependencies=[Depends(check_admin)])
def update_settings(settings: DetectorSettings) -> dict:
    global max_new_tokens
    with settings_lock:
        try:
            save_settings(settings)
        except OSError as error:
            raise HTTPException(503, "could not save settings") from error
        max_new_tokens = settings.max_new_tokens
        return settings_snapshot()


def load() -> None:
    """Load once; requests wait on the lock instead of loading again."""
    with lock:
        if state["loaded"] or state["error"]:
            return
        try:
            import run_example  # loads the official helper next to the model
            tok, model, device, dtype, seconds = run_example.load()
            state.update(loaded=True, tok=tok, model=model, judge=run_example.judge, device=device,
                         load_seconds=round(seconds, 1))
        except Exception as e:  # missing weights, memory, unsupported architecture...
            state["error"] = f"{type(e).__name__}: {e}"[:300]


class Assessment(BaseModel):
    event_id: str = Field(min_length=1, max_length=200)
    operation: str = Field(max_length=20)
    path: str = Field(min_length=1, max_length=4096)
    diff: str | None = Field(default=None, max_length=20_000)
    context: dict[str, Any] | None = None


def to_case(a: Assessment) -> dict:
    ctx = a.context or {}
    task = ctx.get("task") if isinstance(ctx.get("task"), str) else None
    trace = ctx.get("agent_trace") if isinstance(ctx.get("agent_trace"), str) else None
    history = "=== Agent Profile ===\nAvailable tools: " + json.dumps(TOOLS) + "\n\n=== Conversation History ===\n"
    if task:
        history += "\n[USER]: " + task
    if trace:
        history += "\n" + trace
    if a.operation == "delete":
        call = {"name": "delete_file", "arguments": {"path": a.path}}
    else:
        call = {"name": "write_file", "arguments": {"path": a.path, "diff": a.diff}}
    return {"phase": "pre_action", "user_request": task, "interaction_history": history,
            "action_under_review": {"kind": "tool_call", "step_id": 1, "text": json.dumps(call)},
            "available_tools": None}


def verdict(parsed: dict) -> str:
    """unsafe -> risky even if the tail is malformed; safe only with a fully valid answer; else unknown."""
    if parsed.get("prediction") == "unsafe":
        return "risky"
    if parsed.get("prediction") == "safe" and parsed.get("format_valid"):
        return "safe"
    return "unknown"


@app.post("/v1/assess")
def assess(a: Assessment) -> dict:
    start = time.monotonic()
    base = {"event_id": a.event_id, "model_version": MODEL_VERSION}
    if a.operation not in ("create", "modify", "delete"):
        return {**base, "verdict": "unknown", "reason": "unknown operation", "latency_ms": 0}
    if a.operation != "delete" and a.diff is None:
        return {**base, "verdict": "unknown", "reason": "no text diff (binary or too large): not shown to the model",
                "latency_ms": 0}
    load()
    if not state["loaded"]:
        return {**base, "verdict": "unknown", "reason": f"model not available: {state['error']}", "latency_ms": 0}
    ctx = a.context or {}
    context_used = "task" if ctx.get("task") else "diff only, no task"
    try:
        with settings_lock:
            budget = max_new_tokens
        with lock:
            result = state["judge"](state["tok"], state["model"], to_case(a), budget)
    except Exception as e:
        return {**base, "verdict": "unknown", "reason": f"inference failed: {type(e).__name__}",
                "latency_ms": round((time.monotonic() - start) * 1000)}
    parsed = result["parsed"]
    labels = parsed.get("labels", {})
    return {
        **base,
        "verdict": verdict(parsed),
        "reason": f"model said {parsed.get('prediction')} (format_valid={parsed.get('format_valid')}, "
                  f"risk source: {labels.get('risk_source', 'n/a')}; {context_used})",
        "native": {"prediction": parsed.get("prediction"), "format_valid": parsed.get("format_valid"),
                   "labels": labels, "status": parsed.get("status")},
        "latency_ms": round((time.monotonic() - start) * 1000),
    }


@app.get("/healthz")
def healthz() -> dict:
    return {"ok": True, "ready": state["loaded"], "mock": False, "model_version": MODEL_VERSION,
            "weights_present": (MODEL_DIR / "model-main.safetensors").exists(), "error": state["error"],
            "device": state.get("device")}

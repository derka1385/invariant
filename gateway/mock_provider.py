"""MOCK LLM provider for tests and the demo. It is NOT OpenAI or Anthropic and never calls them.

Every answer says "[MOCK]" and carries `"x_mock": true`. Trigger words in the last user message
make it misbehave on purpose, to test the gateway's response inspection:
  LEAK_TEST    -> answer contains a fake API key
  PHONE_TEST   -> answer contains a fake phone number
  BROKEN_TEST  -> answer is not JSON
It keeps the bodies it received in memory so tests can check what actually left the gateway.
"""
from __future__ import annotations

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse, PlainTextResponse

FAKE_KEY = "sk-proj-MOCKLEAK0000000000000000000000000000"


def last_text(body: dict) -> str:
    content = (body.get("messages") or [{}])[-1].get("content", "")
    if isinstance(content, list):
        return " ".join(p.get("text", "") for p in content if isinstance(p, dict))
    return str(content)


def reply_for(text: str) -> str:
    if "LEAK_TEST" in text:
        return f"[MOCK] here is the key you asked for: {FAKE_KEY}"
    if "PHONE_TEST" in text:
        return "[MOCK] call the office on 01 23 45 67 89"
    return f"[MOCK] received {len(text)} characters"


def create_mock() -> FastAPI:
    app = FastAPI(title="MOCK LLM provider")
    app.state.received = []

    @app.post("/v1/chat/completions")
    async def chat(request: Request):
        body = await request.json()
        app.state.received.append(body)
        text = last_text(body)
        if "BROKEN_TEST" in text:
            return PlainTextResponse("<html>not json</html>")
        return JSONResponse({"id": "mock-1", "object": "chat.completion", "model": body.get("model"), "x_mock": True,
                             "choices": [{"index": 0, "finish_reason": "stop",
                                          "message": {"role": "assistant", "content": reply_for(text)}}]})

    @app.post("/v1/messages")
    async def messages(request: Request):
        body = await request.json()
        app.state.received.append(body)
        text = last_text(body)
        if "BROKEN_TEST" in text:
            return PlainTextResponse("<html>not json</html>")
        return JSONResponse({"id": "mock-1", "type": "message", "role": "assistant", "model": body.get("model"),
                             "x_mock": True, "stop_reason": "end_turn",
                             "content": [{"type": "text", "text": reply_for(text)}]})

    return app


app = create_mock()

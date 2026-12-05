"""Gateway client for the Prolog policy, built on Bhavik's PolicyEngine (invariant-policy/policy).

It reuses his process management (one SWI-Prolog process, a lock, a timeout that kills a stuck
engine) and only changes the module it starts and the answers it accepts. Any problem is a deny.
"""
from __future__ import annotations

import hashlib
import json
import queue
import subprocess
import sys
import threading
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "invariant-policy" / "policy"))
from invariant_policy import PolicyEngine  # noqa: E402

GATEWAY_PL = Path(__file__).with_name("gateway_policy.pl")
DECISIONS = {"allow", "redact", "review", "deny"}


@dataclass(frozen=True)
class Verdict:
    decision: str
    reasons: list[str] = field(default_factory=list)
    redact: list[str] = field(default_factory=list)
    revision: str | None = None


def _deny(reason: str) -> Verdict:
    return Verdict("deny", [reason])


class GatewayEngine(PolicyEngine):
    def __init__(self, facts_file: str | Path, timeout_s: float = 2.0, swipl: str | None = None):
        self.facts_hash = hashlib.sha256(Path(facts_file).read_bytes()).hexdigest()[:16] if Path(facts_file).is_file() else "missing"
        super().__init__(facts_file, timeout_s, swipl)

    def _start(self) -> None:
        self._proc = subprocess.Popen(
            [self.swipl, "-q", "-g", "gateway_policy:main", "-t", "halt", str(GATEWAY_PL), "--", "--facts", self.facts_file],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            text=True, encoding="utf-8", bufsize=1)

    def decide(self, requester: str, provider: str, model: str, categories: list[str],
               direction: str = "request", detector: str = "off") -> Verdict:
        return self._ask({"op": "decide", "requester": requester, "provider": provider, "model": model,
                          "categories": sorted(categories), "direction": direction, "detector": detector})

    def may_approve(self, requester: str) -> bool:
        return self._ask({"op": "approve", "requester": requester}).decision == "allow"

    def version(self) -> str:
        """Revision declared in the facts + hash of the file: an approval is only valid for this exact policy."""
        v = self._ask({"op": "approve", "requester": "healthz"})
        if v.revision in (None, "none") or v.reasons == ["no_policy_loaded"]:
            return ""
        return f"{v.revision}+{self.facts_hash}"

    def _ask(self, request: dict) -> Verdict:
        try:
            line = json.dumps(request, ensure_ascii=False)
            if "\n" in line or "\r" in line:
                return _deny("malformed_request")
            with self._lock:
                return self._exchange(line)
        except Exception:
            return _deny("engine_error")

    def _exchange(self, line: str) -> Verdict:
        p = self._proc
        if p is None or p.poll() is not None:
            self._start()
            p = self._proc
        p.stdin.write(line + "\n")
        p.stdin.flush()
        out: queue.Queue = queue.Queue()
        threading.Thread(target=lambda: out.put(p.stdout.readline()), daemon=True).start()
        try:
            reply = out.get(timeout=self.timeout_s)
        except queue.Empty:
            self.close()
            return _deny("engine_timeout")
        try:
            data = json.loads(reply)
            d, reasons, redact = data["decision"], data["reasons"], data["redact"]
            if d not in DECISIONS or not isinstance(reasons, list) or not isinstance(redact, list):
                return _deny("engine_error")
            if d in ("deny", "review") and not reasons:
                return _deny("engine_error")
            if d == "redact" and not redact:
                return _deny("engine_error")
            return Verdict(d, [str(r) for r in reasons], [str(c) for c in redact], data.get("policy_revision"))
        except Exception:
            return _deny("engine_error")

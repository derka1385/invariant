"""Server-side state: issued identities, approvals, and the hash-chained audit log.

Nothing here stores a prompt, a response or a secret: identities are kept as token hashes,
approvals as a hash of the request body, and audit entries as metadata only.
"""
from __future__ import annotations

import hashlib
import json
import secrets
import sqlite3
import threading
import time
from pathlib import Path

GENESIS = "0" * 64


def sha256(data: bytes | str) -> str:
    return hashlib.sha256(data.encode() if isinstance(data, str) else data).hexdigest()


def canonical(body) -> str:
    return json.dumps(body, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


class Store:
    def __init__(self, home: Path):
        home.mkdir(parents=True, exist_ok=True)
        self.audit_path = home / "audit.jsonl"
        self._lock = threading.Lock()
        lines = self.audit_path.read_text(encoding="utf-8").splitlines() if self.audit_path.exists() else []
        self._prev = json.loads(lines[-1])["hash"] if lines else GENESIS
        self.db = sqlite3.connect(home / "gateway.db", check_same_thread=False, isolation_level=None)
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS identities(token_hash TEXT PRIMARY KEY, requester TEXT NOT NULL,
                issued_at REAL NOT NULL, revoked INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE IF NOT EXISTS approvals(id TEXT PRIMARY KEY, requester TEXT, provider TEXT, model TEXT,
                body_hash TEXT, policy_version TEXT, categories TEXT, reasons TEXT, created REAL, expires REAL,
                status TEXT, decided_by TEXT);
        """)

    # ---------- identities (issued by the server, never chosen by the client) ----------
    def issue(self, requester: str) -> str:
        token = "gw_" + secrets.token_urlsafe(32)
        self.db.execute("INSERT INTO identities VALUES (?,?,?,0)", (sha256(token), requester, time.time()))
        return token

    def revoke(self, requester: str) -> None:
        self.db.execute("UPDATE identities SET revoked=1 WHERE requester=?", (requester,))

    def identify(self, token: str | None) -> str | None:
        if not token or not token.startswith("gw_"):
            return None
        row = self.db.execute("SELECT requester FROM identities WHERE token_hash=? AND revoked=0",
                              (sha256(token),)).fetchone()
        return row[0] if row else None

    # ---------- approvals: bound to request hash, destination and policy version; expiring; single use ----------
    def create_approval(self, requester, provider, model, body_hash, policy_version, categories, reasons, ttl_s) -> str:
        aid = "apr_" + secrets.token_urlsafe(18)
        now = time.time()
        self.db.execute("INSERT INTO approvals VALUES (?,?,?,?,?,?,?,?,?,?,'pending',NULL)",
                        (aid, requester, provider, model, body_hash, policy_version, json.dumps(categories),
                         json.dumps(reasons), now, now + ttl_s))
        return aid

    def approval(self, aid: str) -> dict | None:
        cur = self.db.execute("SELECT * FROM approvals WHERE id=?", (aid,))
        row = cur.fetchone()
        return dict(zip([c[0] for c in cur.description], row)) if row else None

    def pending(self) -> list[dict]:
        cur = self.db.execute("SELECT id, requester, provider, model, categories, reasons, created, expires, status "
                              "FROM approvals WHERE status='pending' AND expires>? ORDER BY created", (time.time(),))
        return [dict(zip([c[0] for c in cur.description], r)) for r in cur.fetchall()]

    def decide_approval(self, aid: str, reviewer: str, approve: bool) -> bool:
        cur = self.db.execute("UPDATE approvals SET status=?, decided_by=? WHERE id=? AND status='pending' AND expires>?",
                              ("approved" if approve else "rejected", reviewer, aid, time.time()))
        return cur.rowcount == 1

    def consume(self, aid: str, requester, provider, model, body_hash, policy_version) -> bool:
        """Atomically use an approval once, only for the exact request it was granted for."""
        cur = self.db.execute(
            "UPDATE approvals SET status='used' WHERE id=? AND status='approved' AND expires>? AND requester=? "
            "AND provider=? AND model=? AND body_hash=? AND policy_version=?",
            (aid, time.time(), requester, provider, model, body_hash, policy_version))
        return cur.rowcount == 1

    # ---------- audit: append-only JSON lines, each entry hashes the previous one ----------
    def audit(self, event: str, **fields) -> None:
        with self._lock:
            prev = self._prev
            entry = {"ts": round(time.time(), 3), "event": event, **fields, "prev": prev}
            entry["hash"] = sha256(prev + canonical(entry))
            with self.audit_path.open("a", encoding="utf-8") as f:
                f.write(canonical(entry) + "\n")
                f.flush()
            self._prev = entry["hash"]

    def verify_audit(self) -> tuple[bool, int]:
        prev, n = GENESIS, 0
        if not self.audit_path.exists():
            return True, 0
        for line in self.audit_path.read_text(encoding="utf-8").splitlines():
            entry = json.loads(line)
            claimed = entry.pop("hash")
            if entry["prev"] != prev or sha256(prev + canonical(entry)) != claimed:
                return False, n
            prev, n = claimed, n + 1
        return True, n

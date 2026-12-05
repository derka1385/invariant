"""Host-side administration. Run on the gateway machine only.

  python -m gateway.cli serve   [--config gateway/config.example.json] [--port 18480]
  python -m gateway.cli issue   <requester>      prints a new token once (store it; it is kept only as a hash)
  python -m gateway.cli revoke  <requester>
  python -m gateway.cli verify-audit
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from .store import Store

DEFAULT_CONFIG = Path(__file__).with_name("config.example.json")


def load(path: str) -> dict:
    config = json.loads(Path(path).read_text())
    base = Path(path).resolve().parent
    for key in ("policy", "home"):
        if key in config and not Path(config[key]).is_absolute():
            config[key] = str((base / config[key]).resolve())
    return config


def main() -> None:
    ap = argparse.ArgumentParser(prog="gateway")
    ap.add_argument("command", choices=["serve", "issue", "revoke", "verify-audit"])
    ap.add_argument("requester", nargs="?")
    ap.add_argument("--config", default=str(DEFAULT_CONFIG))
    ap.add_argument("--port", type=int, default=18480)
    a = ap.parse_args()
    config = load(a.config)
    if a.command == "serve":
        import uvicorn
        from .app import create_app
        uvicorn.run(create_app(config), host="127.0.0.1", port=a.port)
        return
    store = Store(Path(config.get("home", "gateway-home")))
    if a.command == "issue":
        print(store.issue(a.requester))
    elif a.command == "revoke":
        store.revoke(a.requester)
        print(f"revoked all tokens of {a.requester}")
    else:
        ok, n = store.verify_audit()
        print(f"audit chain {'OK' if ok else 'BROKEN'} ({n} entries checked)")
        raise SystemExit(0 if ok else 1)


if __name__ == "__main__":
    main()

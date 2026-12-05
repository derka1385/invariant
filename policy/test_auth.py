"""Exercise the startup environment and protected decision API on the real policy service."""

import os
import subprocess
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOKEN = "a" * 32


def run_service(code="import service", **settings):
    env = {key: value for key, value in os.environ.items() if not key.startswith("INVARIANT_")}
    return subprocess.run([sys.executable, "-c", code], cwd=HERE, env={**env, **settings},
                          capture_output=True, text=True, timeout=30)


class AuthAndEvaluation(unittest.TestCase):
    def test_secure_startup_requires_a_valid_token(self):
        for token in ("", "short", "a" * 31 + "\n"):
            with self.subTest(token_length=len(token)):
                result = run_service(INVARIANT_REQUIRE_TOKEN="1", INVARIANT_API_TOKEN=token)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("32+ bearer characters", result.stderr)

    def test_secure_routes_keep_liveness_public_and_hide_the_schema(self):
        result = run_service('''
from fastapi.testclient import TestClient
import service
client = TestClient(service.app)
auth = {"authorization": f"Bearer {service.TOKEN}"}
for path in ("/docs", "/redoc", "/openapi.json"):
    assert client.get(path).status_code == 404
for path in ("/v1/scopes", "/v1/policy-version"):
    assert client.get(path).status_code == 401
    assert client.get(path, headers=auth).status_code == 200
assert client.post("/v1/decisions", json={}).headers["www-authenticate"] == "Bearer"
assert client.post("/v1/decisions", json={}, headers=auth).status_code == 422
assert client.get("/healthz").json() == {"ok": True}
assert client.get("/healthz", headers={"authorization": "Bearer wrong"}).json() == {"ok": True}
assert client.get("/healthz", headers=auth).json()["ready"] is True
assert not service.token_ok("Bearer é")
''', INVARIANT_REQUIRE_TOKEN="1", INVARIANT_API_TOKEN=TOKEN)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_experimental_flags_cannot_change_a_secure_service(self):
        for config in ({"INVARIANT_REQUIRE_DETECTOR": "0"}, {"INVARIANT_POLICY": "off"}):
            with self.subTest(config=config):
                result = run_service(**config)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("experimental modes require", result.stderr)
                result = run_service(INVARIANT_EVALUATION="1", INVARIANT_REQUIRE_TOKEN="1",
                                     INVARIANT_API_TOKEN=TOKEN, **config)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("experimental modes require", result.stderr)

    def test_rules_only_applies_bhaviks_policy_and_is_loopback_only(self):
        result = run_service('''
from fastapi.testclient import TestClient
import service
remote = TestClient(service.app, client=("192.0.2.1", 1234))
assert remote.get("/healthz").status_code == 403
client = TestClient(service.app, client=("127.0.0.1", 1234))
body = {"event_id": "local-test", "org_id": "demo-org", "workspace_id": "demo-repo",
        "member_id": "Display name", "member_key": "mk_DemoAlice0000000", "operation": "create",
        "path": "frontend/notes.txt", "diff": "+meeting notes"}
answer = client.post("/v1/decisions", json=body).json()
assert answer["decision"] == "allow", answer
assert answer["detector"]["verdict"] == "not_run"
assert answer["policy_version"].startswith("evaluation-rules-only-")
assert client.get("/v1/policy-version").json()["policy_version"] == answer["policy_version"]
assert client.post("/v1/decisions", json={**body, "member_key": None}).json()["decision"] == "block"
''', INVARIANT_EVALUATION="1", INVARIANT_REQUIRE_DETECTOR="0")
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)

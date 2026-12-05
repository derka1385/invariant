"""Defensive checks of the real Prolog integration and detector transport."""
import os
import threading
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

os.environ["INVARIANT_ENGINE"] = "bhavik"
os.environ.pop("INVARIANT_POLICY", None)

import httpx
from fastapi.testclient import TestClient

import service


class SecurityBoundary(unittest.TestCase):
    def setUp(self):
        self.addCleanup(self.close_engine)
        self.client = TestClient(service.app)
        self.body = {
            "event_id": "test-boundary",
            "org_id": "demo-org",
            "workspace_id": "demo-repo",
            "member_id": "Synthetic member",
            "member_key": "mk_DemoAlice0000000",
            "operation": "create",
            "path": "frontend/notes.txt",
            "diff": "+meeting notes",
        }

    def close_engine(self):
        if service.engine is not None:
            service.engine.close()
            service.engine = None

    def decide(self):
        response = self.client.post("/v1/decisions", json=self.body)
        self.assertEqual(response.status_code, 200)
        return response.json()

    def test_published_only_with_complete_detector_reply_to_same_event(self):
        valid = {"event_id": self.body["event_id"], "verdict": "safe", "model_version": "MOCK", "reason": "fixture"}
        request = httpx.Request("POST", "http://localhost")
        with patch.object(service, "DETECTOR_URL", "http://localhost"):
            for reply in ([], {"verdict": "safe"}, {**valid, "event_id": "other"}, {**valid, "model_version": ""}):
                with self.subTest(reply=reply), patch.object(service.httpx, "post",
                        return_value=httpx.Response(200, json=reply, request=request)):
                    answer = self.decide()
                    self.assertEqual((answer["decision"], answer["detector"]["verdict"]), ("review", "error"))
            with patch.object(service.httpx, "post", return_value=httpx.Response(200, json=valid, request=request)):
                self.assertEqual(self.decide()["decision"], "allow")

    def test_detector_unavailable_and_timeout_require_review(self):
        with patch.object(service, "DETECTOR_URL", "http://localhost"):
            for failure in (httpx.ConnectError("unavailable"), httpx.ReadTimeout("timeout")):
                with self.subTest(failure=failure), patch.object(service.httpx, "post", side_effect=failure):
                    answer = self.decide()
                    self.assertEqual((answer["decision"], answer["detector"]["verdict"]), ("review", "error"))

    def test_changed_facts_invalidate_decision_and_version_endpoint(self):
        with TemporaryDirectory() as directory:
            copy = Path(directory) / "facts.pl"
            copy.write_bytes(service.FACTS.read_bytes())
            with patch.object(service, "FACTS", copy), patch.object(service, "policy_changed", threading.Event()):
                revision = self.client.get("/v1/policy-version")
                self.assertEqual(revision.json()["policy_version"], self.decide()["policy_version"])
                copy.write_bytes(copy.read_bytes() + b"\n% new policy\n")
                self.assertEqual(self.client.get("/v1/policy-version").status_code, 503)
                self.assertEqual(self.client.post("/v1/decisions", json=self.body).status_code, 503)

    def test_version_requires_token_and_live_prolog(self):
        with patch.object(service, "TOKEN", "synthetic-token"):
            self.assertEqual(self.client.get("/v1/policy-version").status_code, 401)
            with patch.object(service, "policy_health", return_value=(False, "swi-prolog (bhavik)")):
                self.assertEqual(self.client.get("/v1/policy-version", headers={
                    "authorization": "Bearer synthetic-token",
                }).status_code, 503)


if __name__ == "__main__":
    unittest.main(verbosity=2)

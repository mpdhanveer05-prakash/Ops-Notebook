"""API test suite for the Brewbase stand-ins (used by the CI run in C12-L14).

Runs against a live stack through the web proxy. Exit code 0 only if every test passes.
Environment: BASE_URL (default http://web).
"""
import json
import os
import sys
import time
import unittest
import urllib.request

BASE = os.environ.get("BASE_URL", "http://web").rstrip("/")


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=5) as resp:
        return resp.status, json.loads(resp.read())


class OrderFlow(unittest.TestCase):
    def test_web_is_up(self):
        status, _ = call("GET", "/healthz")
        self.assertEqual(status, 200)

    def test_order_is_created_pending_or_later(self):
        status, body = call("POST", "/api/orders", {"item": "latte", "qty": 1})
        self.assertEqual(status, 201)
        self.assertIn(body["status"], ("PENDING", "CONFIRMED"))

    def test_order_reaches_confirmed_within_10_seconds(self):
        _, body = call("POST", "/api/orders", {"item": "espresso", "qty": 2})
        deadline = time.time() + 10
        status = None
        while time.time() < deadline:
            _, order = call("GET", f"/api/orders/{body['id']}")
            status = order["status"]
            if status == "CONFIRMED":
                break
            time.sleep(0.5)
        self.assertEqual(status, "CONFIRMED")


if __name__ == "__main__":
    unittest.main(verbosity=2)

#!/usr/bin/env python3
"""mock_inventory_api.py - mock Brewbase inventory API for C05-LAB13 (standard library only, 127.0.0.1 only).

Usage: python3 mock_inventory_api.py [--port 8130] [--seed 1] [--limit 50] [--rate 3] [--fail 0.2]

GET /items?limit=N&cursor=C   {"items": [...], "next_cursor": "c-100" | null}      (needs Authorization: Bearer lab-token-123)
GET /_truth                   {"count": n}        what the dashboard shows (no auth)
GET /_stats                   request-log summary: requests, 429s, 503s, and "violations" (requests that came
                              back too soon after a 429 or 503). Violations are what a request storm looks like.
GET /healthz                  200

Behaviour:
  * cursor pagination: next_cursor is null on the last page (also when the last page is exactly full);
  * rate limit: more than --rate requests in any 1-second window get 429 with "Retry-After: 1";
  * intermittent failure: with probability --fail a request gets 503 (deterministic for a given --seed and request order);
  * item count depends on the seed: seed 2 gives 200 items, seed 4 gives 50 (one full page), others 101 + 37 * seed.
"""
import argparse
import json
import random
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

TOKEN = "lab-token-123"
LOCK = threading.Lock()
S = {}          # server state, filled in main()
SOFT_GAP = 0.1   # a retry sooner than this after a 503 counts as a storm request


def item_count(seed):
    return {2: 200, 4: 50}.get(seed, 101 + 37 * seed)


class Handler(BaseHTTPRequestHandler):
    server_version = "brewbase-inventory-mock/1.0"

    def log_message(self, fmt, *args):
        pass

    def send_json(self, status, payload, headers=None):
        body = (json.dumps(payload) + "\n").encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        url = urlsplit(self.path)
        q = parse_qs(url.query)
        if url.path == "/healthz":
            return self.send_json(200, {"status": "ok"})
        if url.path == "/_truth":
            return self.send_json(200, {"count": S["count"]})
        if url.path == "/_stats":
            with LOCK:
                return self.send_json(200, dict(S["stats"], log=S["log"][-200:]))
        if url.path != "/items":
            return self.send_json(404, {"error": "no such route"})
        if self.headers.get("Authorization") != f"Bearer {TOKEN}":
            return self.send_json(401, {"error": "bad token"})
        now = time.monotonic()
        with LOCK:
            st = S["stats"]
            st["requests"] += 1
            # violation: arrived before the previous answer's "wait" had passed
            if S["not_before"] and now < S["not_before"]:
                st["violations"] += 1
            S["not_before"] = 0
            S["window"] = [t for t in S["window"] if now - t < 1.0]
            if len(S["window"]) >= S["rate"]:
                st["429"] += 1
                S["not_before"] = now + 0.95      # Retry-After: 1 (5% tolerance for timer jitter)
                S["log"].append({"t": round(now - S["t0"], 3), "status": 429})
                status = 429
            else:
                S["window"].append(now)
                if S["rng"].random() < S["fail"]:
                    st["503"] += 1
                    S["not_before"] = now + SOFT_GAP
                    S["log"].append({"t": round(now - S["t0"], 3), "status": 503})
                    status = 503
                else:
                    S["log"].append({"t": round(now - S["t0"], 3), "status": 200})
                    status = 200
        if status == 429:
            return self.send_json(429, {"error": "rate limit exceeded"}, {"Retry-After": "1"})
        if status == 503:
            return self.send_json(503, {"error": "temporarily unavailable"})
        try:
            limit = max(1, min(int(q.get("limit", [S["limit"]])[0]), 100))
            start = int(q["cursor"][0][2:]) if "cursor" in q else 0
        except (ValueError, IndexError):
            return self.send_json(400, {"error": "bad limit or cursor"})
        end = min(start + limit, S["count"])
        items = [{"id": i + 1, "sku": f"SKU-{i + 1:04d}", "on_hand": (i * 7) % 40} for i in range(start, end)]
        return self.send_json(200, {"items": items, "next_cursor": f"c-{end}" if end < S["count"] else None})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8130)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--limit", type=int, default=50)
    ap.add_argument("--rate", type=int, default=3)
    ap.add_argument("--fail", type=float, default=0.2)
    a = ap.parse_args()
    S.update(count=item_count(a.seed), rng=random.Random(a.seed), limit=a.limit, rate=a.rate, fail=a.fail,
             window=[], not_before=0, log=[], t0=time.monotonic(),
             stats={"requests": 0, "429": 0, "503": 0, "violations": 0})
    httpd = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
    httpd.daemon_threads = True
    print(f"mock inventory-api on http://127.0.0.1:{a.port} (seed {a.seed}, {S['count']} items)", file=sys.stderr, flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

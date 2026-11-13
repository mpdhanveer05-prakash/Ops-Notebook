#!/usr/bin/env python3
"""A mock fleet of 200 health endpoints for C05-LAB19 (standard library only).

  python3 mock_fleet.py [PORT]        default port 3190, listens on 127.0.0.1 only

Endpoints (n is 0..199):
  GET /svc/<n>/healthz   answers after a delay, with a status that depends on n:
                           n % 29 == 0 and n > 0   hangs for 3 s (a hung host: clients should time out)
                           n % 17 == 0             HTTP 503 (an unhealthy host)
                           n % 10 == 0             slow: 220 ms instead of 20 ms (a loaded host)
                           anything else           HTTP 200 after 20 ms
  GET /_stats            {"in_flight", "max_in_flight", "total"}: the server's own view of concurrency
  POST /_reset           zero the counters
  GET /_truth            {"failing": [...], "timeouts": [...], "slow": [...]} computed from the rules above
"""

import json
import select
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

COUNT = 200
LOCK = threading.Lock()
STATE = {"in_flight": 0, "max_in_flight": 0, "total": 0}


def behaviour(n: int) -> tuple[int, float]:
    """Return (status, delay in seconds) for endpoint n."""
    if n > 0 and n % 29 == 0:
        return 200, 3.0  # a hang: the status is never seen by a client with a shorter timeout
    if n % 17 == 0:
        return 503, 0.02
    if n % 10 == 0:
        return 200, 0.22
    return 200, 0.02


def truth() -> dict:
    timeouts = [n for n in range(COUNT) if n > 0 and n % 29 == 0]
    failing = [n for n in range(COUNT) if n % 17 == 0 and n not in timeouts]
    slow = [n for n in range(COUNT) if n % 10 == 0 and n % 17 != 0 and n not in timeouts]
    return {"failing": failing, "timeouts": timeouts, "slow": slow}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _json(self, code: int, body: dict) -> None:
        raw = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        try:
            self.wfile.write(raw)
        except OSError:  # the client gave up (a timeout closed the connection): not an error here
            pass

    def do_GET(self):
        if self.path == "/_stats":
            with LOCK:
                return self._json(200, dict(STATE))
        if self.path == "/_truth":
            return self._json(200, truth())
        parts = self.path.strip("/").split("/")
        if len(parts) == 3 and parts[0] == "svc" and parts[1].isdigit() and parts[2] == "healthz" and int(parts[1]) < COUNT:
            status, delay = behaviour(int(parts[1]))
            with LOCK:
                STATE["in_flight"] += 1
                STATE["total"] += 1
                STATE["max_in_flight"] = max(STATE["max_in_flight"], STATE["in_flight"])
            # Wait for `delay`, but wake at once if the client closes the connection (a client timeout).
            gone, _, _ = select.select([self.connection], [], [], delay)
            with LOCK:  # leave the count BEFORE answering, so a client that reacts instantly is never double counted
                STATE["in_flight"] -= 1
            if not gone:
                self._json(status, {"n": int(parts[1]), "status": "ok" if status == 200 else "unhealthy"})
            return
        self._json(404, {"error": "not found"})

    def do_POST(self):
        if self.path == "/_reset":
            with LOCK:
                STATE.update(in_flight=0, max_in_flight=0, total=0)
            return self._json(200, dict(STATE))
        self._json(404, {"error": "not found"})


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 3190
    ThreadingHTTPServer.request_queue_size = 128  # the default backlog of 5 drops bursts of simultaneous connects
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    server.daemon_threads = True
    print(f"mock fleet on http://127.0.0.1:{port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass

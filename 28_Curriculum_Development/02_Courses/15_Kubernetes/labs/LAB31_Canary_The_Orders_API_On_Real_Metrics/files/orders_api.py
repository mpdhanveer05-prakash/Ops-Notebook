#!/usr/bin/env python3
"""Single-file stand-in for Brewbase orders-api (stdlib only). Not the real service.
GET /healthz, /readyz, /version, /orders (the "work"), /metrics (Prometheus text format).
Env: VERSION (reported by /version), INVENTORY_LATENCY_MS (extra delay per /orders call; a delay
of 500 ms or more is treated as an inventory timeout and answered with 503)."""
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = os.environ.get("VERSION", "v1")
LATENCY_MS = int(os.environ.get("INVENTORY_LATENCY_MS", "0"))
LOCK = threading.Lock()
COUNTS = {}          # status code -> requests
DUR_SUM = 0.0
DUR_COUNT = 0


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _reply(self, code, body, ctype="application/json"):
        data = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        global DUR_SUM, DUR_COUNT
        path = self.path.split("?")[0]
        if path in ("/healthz", "/readyz"):
            return self._reply(200, '{"status":"ok"}')
        if path == "/version":
            return self._reply(200, json.dumps({"version": VERSION}))
        if path == "/metrics":
            with LOCK:
                lines = ["# TYPE orders_http_requests_total counter"]
                for code, n in sorted(COUNTS.items()):
                    lines.append(f'orders_http_requests_total{{code="{code}"}} {n}')
                lines += ["# TYPE orders_http_request_duration_seconds summary",
                          f"orders_http_request_duration_seconds_sum {DUR_SUM:.6f}",
                          f"orders_http_request_duration_seconds_count {DUR_COUNT}",
                          f'orders_build_info{{version="{VERSION}"}} 1']
            return self._reply(200, "\n".join(lines) + "\n", "text/plain; version=0.0.4")
        if path == "/orders":
            start = time.time()
            if LATENCY_MS:
                time.sleep(LATENCY_MS / 1000.0)
            code = 503 if LATENCY_MS >= 500 else 200
            body = '{"error":"inventory timeout"}' if code == 503 else json.dumps({"orders": [], "version": VERSION})
            self._reply(code, body)
            with LOCK:
                COUNTS[code] = COUNTS.get(code, 0) + 1
                DUR_SUM += time.time() - start
                DUR_COUNT += 1
            return
        self._reply(404, '{"error":"not found"}')

    def log_message(self, fmt, *args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()

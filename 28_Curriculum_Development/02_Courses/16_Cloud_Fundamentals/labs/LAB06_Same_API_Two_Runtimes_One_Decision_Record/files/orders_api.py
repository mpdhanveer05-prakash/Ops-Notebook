#!/usr/bin/env python3
"""A tiny stand-in for the Brewbase orders-api (C16-LAB06). Standard library only.

The real orders-api is Node.js (see Reference_Application.md). This stand-in has the same
contract for the lab: /healthz, /readyz, GET and POST /orders (kept in memory) on PORT (default 3000).
It waits READY_DELAY seconds before it reports ready, to imitate loading configuration.
"""
import json
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

START = time.time()
READY_DELAY = float(os.environ.get("READY_DELAY", "0.5"))
ORDERS = []


class Handler(BaseHTTPRequestHandler):
    def _json(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/healthz":
            return self._json(200, {"status": "ok"})
        if self.path == "/readyz":
            if time.time() - START >= READY_DELAY:
                return self._json(200, {"status": "ready"})
            return self._json(503, {"status": "starting"})
        if self.path == "/orders":
            return self._json(200, ORDERS)
        self._json(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/orders":
            return self._json(404, {"error": "not found"})
        length = int(self.headers.get("Content-Length") or 0)
        try:
            item = json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            return self._json(400, {"error": "invalid JSON"})
        order = {"id": len(ORDERS) + 1, "status": "PENDING", "item": item.get("item", "latte")}
        ORDERS.append(order)
        self._json(201, order)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    port = int(os.environ.get("PORT", "3000"))
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()

#!/usr/bin/env python3
"""Stand-in for the Brewbase inventory-api (the real one is .NET). Standard library only."""
import json
import os
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STOCK = {"espresso": 50, "latte": 40, "cappuccino": 40, "flat-white": 30, "mocha": 20}
LOCK = threading.Lock()


class Handler(BaseHTTPRequestHandler):
    def _send(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):  # structured-ish logs on stdout
        print(json.dumps({"level": "info", "msg": fmt % args}), flush=True)

    def do_GET(self):
        if self.path == "/healthz":
            return self._send(200, {"status": "ok"})
        if self.path == "/readyz":
            return self._send(200, {"status": "ready"})
        if self.path.startswith("/stock/"):
            item = self.path.rsplit("/", 1)[1]
            if item in STOCK:
                return self._send(200, {"item": item, "quantity": STOCK[item]})
        return self._send(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/reservations":
            return self._send(404, {"error": "not found"})
        length = int(self.headers.get("content-length") or 0)
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
            item, qty = body["item"], int(body["quantity"])
        except (ValueError, KeyError, TypeError):
            return self._send(400, {"error": "item and quantity required"})
        with LOCK:
            if item not in STOCK or qty < 1 or STOCK[item] < qty:
                return self._send(409, {"error": "insufficient stock"})
            STOCK[item] -= qty
            return self._send(201, {"item": item, "reserved": qty, "remaining": STOCK[item]})


if __name__ == "__main__":
    port = int(os.environ.get("PORT", "5000"))
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()

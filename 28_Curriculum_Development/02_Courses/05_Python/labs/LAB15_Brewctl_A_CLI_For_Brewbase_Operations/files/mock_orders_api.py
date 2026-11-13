#!/usr/bin/env python3
"""A tiny stand-in for the Brewbase orders-api, for C05-LAB15 (standard library only).

  python3 mock_orders_api.py [PORT]      default port 3100, listens on 127.0.0.1 only
  MOCK_READY=0 python3 mock_orders_api.py   makes /readyz answer 503

Routes: GET /healthz, GET /readyz, GET /orders?page=N&status=S (2 per page),
        POST /orders/<id>/cancel (404 unknown, 409 when not cancellable).
Every /orders and /cancel call needs an "Authorization: Bearer <anything>" header, else 401.
"""

import json
import os
import re
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

ORDERS = [
    {"id": 101, "status": "PENDING", "item": "flat white"},
    {"id": 102, "status": "PENDING", "item": "espresso"},
    {"id": 103, "status": "SHIPPED", "item": "beans 1kg"},
    {"id": 104, "status": "CONFIRMED", "item": "latte"},
    {"id": 105, "status": "PENDING", "item": "cold brew"},
]
PAGE_SIZE = 2


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):  # keep the terminal quiet
        pass

    def _send(self, code: int, body: dict | None = None) -> None:
        raw = json.dumps(body if body is not None else {}).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _authorised(self) -> bool:
        return self.headers.get("Authorization", "").startswith("Bearer ") and len(self.headers["Authorization"]) > 7

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/healthz":
            return self._send(200, {"status": "ok"})
        if url.path == "/readyz":
            ready = os.environ.get("MOCK_READY", "1") != "0"
            return self._send(200 if ready else 503, {"ready": ready})
        if url.path == "/orders":
            if not self._authorised():
                return self._send(401, {"error": "missing token"})
            q = parse_qs(url.query)
            page = int(q.get("page", ["1"])[0])
            items = [o for o in ORDERS if "status" not in q or o["status"] == q["status"][0]]
            chunk = items[(page - 1) * PAGE_SIZE : page * PAGE_SIZE]
            more = page * PAGE_SIZE < len(items)
            return self._send(200, {"items": chunk, "next_page": page + 1 if more else None})
        self._send(404, {"error": "not found"})

    def do_POST(self):
        m = re.fullmatch(r"/orders/(\d+)/cancel", urlparse(self.path).path)
        if not m:
            return self._send(404, {"error": "not found"})
        if not self._authorised():
            return self._send(401, {"error": "missing token"})
        order = next((o for o in ORDERS if o["id"] == int(m.group(1))), None)
        if order is None:
            return self._send(404, {"error": "no such order"})
        if order["status"] in ("SHIPPED", "CANCELLED"):
            return self._send(409, {"error": f"order is {order['status']}"})
        order["status"] = "CANCELLED"
        self._send(200, order)


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 3100
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"mock orders-api on http://127.0.0.1:{port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass

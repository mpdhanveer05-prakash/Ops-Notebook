#!/usr/bin/env python3
"""mock_orders_api.py - a single-file mock of the Brewbase orders-api for C05 labs (standard library only).

Usage: python3 mock_orders_api.py [--port 8070] [--token TOKEN] [--not-ready]
Token: --token, else $BREWBASE_MOCK_TOKEN, else "lab-token-123". Listens on 127.0.0.1 only.

Endpoints (JSON in and out):
  GET    /healthz                 200 {"status": "ok"}                       (no auth)
  GET    /readyz                  200 {"status": "ready"} or 503 with --not-ready (no auth)
  GET    /orders?status=S         200 {"items": [...], "count": n}
  POST   /orders                  201 new order (+ Location header); 422 invalid body
  GET    /orders/{id}             200 order; 404 unknown
  PUT    /orders/{id}             200 replace items of a PENDING order; 409 otherwise
  DELETE /orders/{id}             200 order with status CANCELLED; 409 if PAID or already CANCELLED
  GET    /slow?seconds=N          waits N seconds (default 10), then 200
  GET    /boom                    500, to test error handling
All /orders and /slow, /boom requests need "Authorization: Bearer <token>" (401 otherwise).
Every request is logged to stderr without the token.
"""
import argparse
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

STATUSES = {"PENDING", "PAID", "PREPARING", "READY", "CANCELLED"}
LOCK = threading.Lock()
ORDERS = {}


def seed():
    data = [
        (1001, "ana@example.test", "PAID", [("LATTE-M", 2)]),
        (1002, "bo@example.test", "PENDING", [("FLAT-WHITE", 1), ("CROISSANT", 1)]),
        (1003, "chen@example.test", "READY", [("ESPRESSO", 1)]),
        (1004, "dee@example.test", "PENDING", [("CAPPUCCINO-L", 1)]),
        (1005, "eli@example.test", "CANCELLED", [("MOCHA-M", 1)]),
        (1006, "fay@example.test", "PAID", [("LATTE-L", 1), ("MUFFIN", 2)]),
    ]
    for oid, customer, status, items in data:
        ORDERS[oid] = {"id": oid, "customer": customer, "status": status,
                       "items": [{"sku": s, "qty": q} for s, q in items],
                       "created_at": f"2026-11-12T08:{oid - 1000:02d}:00Z"}


def validate_items(body):
    errors = []
    items = body.get("items") if isinstance(body, dict) else None
    if not isinstance(items, list) or not items:
        errors.append("items: must be a non-empty list")
    else:
        for i, it in enumerate(items):
            if not isinstance(it, dict) or not isinstance(it.get("sku"), str) or not it.get("sku"):
                errors.append(f"items[{i}].sku: must be a non-empty string")
            q = it.get("qty") if isinstance(it, dict) else None
            if not isinstance(q, int) or isinstance(q, bool) or not 1 <= q <= 20:
                errors.append(f"items[{i}].qty: must be an integer from 1 to 20")
    return errors


class Handler(BaseHTTPRequestHandler):
    server_version = "brewbase-orders-mock/1.0"
    token = "lab-token-123"
    ready = True

    def log_message(self, fmt, *args):  # one line per request, never the token
        sys.stderr.write(f"{self.log_date_time_string()} {self.command} {self.path} -> {args[1] if len(args) > 1 else ''}\n")

    def send_json(self, status, payload, headers=None):
        body = (json.dumps(payload) + "\n").encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def read_json(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length) if length else b""
        if self.headers.get_content_type() != "application/json":
            raise ValueError("Content-Type must be application/json")
        return json.loads(raw or b"null")

    def authorised(self):
        if self.headers.get("Authorization", "") == f"Bearer {self.token}":
            return True
        self.send_json(401, {"error": "missing or invalid bearer token"}, {"WWW-Authenticate": "Bearer"})
        return False

    def route(self, method):
        url = urlsplit(self.path)
        parts = [p for p in url.path.split("/") if p]
        query = parse_qs(url.query)
        if method == "GET" and parts == ["healthz"]:
            return self.send_json(200, {"status": "ok"})
        if method == "GET" and parts == ["readyz"]:
            return self.send_json(200 if self.ready else 503, {"status": "ready" if self.ready else "not ready"})
        if not parts or parts[0] not in ("orders", "slow", "boom"):
            return self.send_json(404, {"error": f"no route for {url.path}"})
        if not self.authorised():
            return None
        if parts == ["slow"]:
            time.sleep(float(query.get("seconds", ["10"])[0]))
            return self.send_json(200, {"status": "finally"})
        if parts == ["boom"]:
            return self.send_json(500, {"error": "internal error (simulated)"})
        if parts == ["orders"] and method == "GET":
            status = query.get("status", [None])[0]
            with LOCK:
                items = [o for o in sorted(ORDERS.values(), key=lambda o: o["id"])
                         if status is None or o["status"] == status]
            return self.send_json(200, {"items": items, "count": len(items)})
        if parts == ["orders"] and method == "POST":
            try:
                body = self.read_json()
            except ValueError as e:
                return self.send_json(400, {"error": f"invalid JSON body: {e}"})
            errors = validate_items(body)
            if not isinstance(body, dict) or not isinstance(body.get("customer"), str):
                errors.insert(0, "customer: must be a string")
            if errors:
                return self.send_json(422, {"error": "validation failed", "details": errors})
            with LOCK:
                oid = max(ORDERS) + 1
                ORDERS[oid] = {"id": oid, "customer": body["customer"], "status": "PENDING",
                               "items": body["items"], "created_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}
                order = dict(ORDERS[oid])
            return self.send_json(201, order, {"Location": f"/orders/{oid}"})
        if len(parts) == 2 and parts[0] == "orders":
            try:
                oid = int(parts[1])
            except ValueError:
                return self.send_json(404, {"error": f"order {parts[1]} not found"})
            with LOCK:
                order = ORDERS.get(oid)
                if order is None:
                    return self.send_json(404, {"error": f"order {oid} not found"})
                if method == "GET":
                    return self.send_json(200, order)
                if method == "PUT":
                    try:
                        body = self.read_json()
                    except ValueError as e:
                        return self.send_json(400, {"error": f"invalid JSON body: {e}"})
                    errors = validate_items(body)
                    if errors:
                        return self.send_json(422, {"error": "validation failed", "details": errors})
                    if order["status"] != "PENDING":
                        return self.send_json(409, {"error": f"order {oid} is {order['status']}; only PENDING orders can change"})
                    order["items"] = body["items"]
                    return self.send_json(200, order)
                if method == "DELETE":
                    if order["status"] in ("PAID", "CANCELLED"):
                        return self.send_json(409, {"error": f"order {oid} is {order['status']} and cannot be cancelled"})
                    order["status"] = "CANCELLED"
                    return self.send_json(200, order)
        return self.send_json(405, {"error": f"{method} not allowed on {url.path}"})

    def do_GET(self):
        self.route("GET")

    def do_POST(self):
        self.route("POST")

    def do_PUT(self):
        self.route("PUT")

    def do_DELETE(self):
        self.route("DELETE")


def main():
    ap = argparse.ArgumentParser(description="Mock Brewbase orders-api")
    ap.add_argument("--port", type=int, default=8070)
    ap.add_argument("--token", default=os.environ.get("BREWBASE_MOCK_TOKEN", "lab-token-123"))
    ap.add_argument("--not-ready", action="store_true", help="answer /readyz with 503")
    a = ap.parse_args()
    seed()
    Handler.token, Handler.ready = a.token, not a.not_ready
    httpd = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
    httpd.daemon_threads = True
    print(f"mock orders-api listening on http://127.0.0.1:{a.port}", file=sys.stderr, flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

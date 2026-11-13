#!/usr/bin/env python3
"""mock_brewbase.py - a single-file stand-in for Brewbase for C05-LAB22 (standard library only, no Docker).

Usage: python3 mock_brewbase.py [--base-port 18080] [--token lab-token-123]

Four listeners on 127.0.0.1:
  base+0  orders-api      GET /healthz, /readyz (503 while DROP_READINESS is on),
                          GET /orders?status=PENDING&page=N  (Bearer token, 2 orders per page, {"items", "next_page"})
  base+1  kitchen-worker  GET /healthz (HTTP 500 with probability WORKER_CRASH_RATE)
  base+2  storefront      GET /healthz
  base+3  webhook sink    POST /hook (stores the JSON body), GET /messages, DELETE /messages,
                          POST /admin/switches {"DROP_READINESS": true, "WORKER_CRASH_RATE": 1.0}

Failure switches start from the environment (DROP_READINESS=1, WORKER_CRASH_RATE=0.0 to 1.0) and can be changed
at run time through /admin/switches. Orders are created relative to start time, so the same two are always stuck.
"""
import argparse
import json
import os
import random
import threading
from datetime import UTC, datetime, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

STATE = {
    "switches": {
        "DROP_READINESS": os.environ.get("DROP_READINESS", "0") not in ("", "0", "false", "False"),
        "WORKER_CRASH_RATE": float(os.environ.get("WORKER_CRASH_RATE", "0") or 0),
    },
    "messages": [],
    "orders": [],
    "token": "lab-token-123",
}
LOCK = threading.Lock()
RNG = random.Random(42)
PAGE_SIZE = 2


def seed_orders(now):
    spec = [(2001, "PAID", 90), (2002, "PENDING", 5), (2003, "PENDING", 45), (2004, "READY", 20), (2005, "PENDING", 180)]
    return [{"id": oid, "status": status, "customer": f"customer{oid}@example.test",
             "created_at": (now - timedelta(minutes=age)).strftime("%Y-%m-%dT%H:%M:%SZ")} for oid, status, age in spec]


class Base(BaseHTTPRequestHandler):
    def log_message(self, *args):  # keep the terminal quiet
        pass

    def send_json(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def read_json(self):
        length = int(self.headers.get("Content-Length") or 0)
        try:
            return json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            return None


class OrdersApi(Base):
    def do_GET(self):
        url = urlsplit(self.path)
        if url.path == "/healthz":
            return self.send_json(200, {"status": "ok"})
        if url.path == "/readyz":
            if STATE["switches"]["DROP_READINESS"]:
                return self.send_json(503, {"status": "not ready", "reason": "database connection pool exhausted"})
            return self.send_json(200, {"status": "ready"})
        if url.path == "/orders":
            if self.headers.get("Authorization") != f"Bearer {STATE['token']}":
                return self.send_json(401, {"error": "unauthorized"})
            q = parse_qs(url.query)
            status = q.get("status", [None])[0]
            page = int(q.get("page", ["1"])[0])
            rows = [o for o in STATE["orders"] if status in (None, o["status"])]
            chunk = rows[(page - 1) * PAGE_SIZE: page * PAGE_SIZE]
            more = page * PAGE_SIZE < len(rows)
            return self.send_json(200, {"items": chunk, "next_page": page + 1 if more else None})
        self.send_json(404, {"error": "not found"})


class Worker(Base):
    def do_GET(self):
        if self.path == "/healthz":
            with LOCK:
                crash = RNG.random() < STATE["switches"]["WORKER_CRASH_RATE"]
            return self.send_json(500 if crash else 200, {"status": "crashed" if crash else "ok"})
        self.send_json(404, {"error": "not found"})


class Storefront(Base):
    def do_GET(self):
        if self.path == "/healthz":
            return self.send_json(200, {"status": "ok"})
        self.send_json(404, {"error": "not found"})


class Sink(Base):
    def do_POST(self):
        body = self.read_json()
        if body is None:
            return self.send_json(400, {"error": "invalid JSON"})
        if self.path == "/hook":
            with LOCK:
                STATE["messages"].append(body)
            return self.send_json(200, {"ok": True})
        if self.path == "/admin/switches":
            with LOCK:
                for key in ("DROP_READINESS", "WORKER_CRASH_RATE"):
                    if key in body:
                        STATE["switches"][key] = body[key]
            return self.send_json(200, STATE["switches"])
        self.send_json(404, {"error": "not found"})

    def do_GET(self):
        if self.path == "/messages":
            with LOCK:
                return self.send_json(200, list(STATE["messages"]))
        self.send_json(404, {"error": "not found"})

    def do_DELETE(self):
        if self.path == "/messages":
            with LOCK:
                STATE["messages"].clear()
            return self.send_json(200, {"ok": True})
        self.send_json(404, {"error": "not found"})


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--base-port", type=int, default=18080)
    ap.add_argument("--token", default=os.environ.get("BREWBASE_MOCK_TOKEN", "lab-token-123"))
    args = ap.parse_args()
    STATE["token"] = args.token
    STATE["orders"] = seed_orders(datetime.now(UTC))
    servers = [ThreadingHTTPServer(("127.0.0.1", args.base_port + i), h)
               for i, h in enumerate((OrdersApi, Worker, Storefront, Sink))]
    for s in servers[1:]:
        threading.Thread(target=s.serve_forever, daemon=True).start()
    print(f"mock Brewbase ready: orders-api :{args.base_port}, worker :{args.base_port + 1}, "
          f"storefront :{args.base_port + 2}, webhook sink :{args.base_port + 3}", flush=True)
    try:
        servers[0].serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

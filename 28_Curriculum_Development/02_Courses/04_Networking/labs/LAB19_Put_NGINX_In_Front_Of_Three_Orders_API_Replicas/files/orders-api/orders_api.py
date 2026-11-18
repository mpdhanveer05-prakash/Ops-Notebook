#!/usr/bin/env python3
"""orders-api stand-in for the C04 Networking labs (L19 NGINX, L20 HAProxy, L21 CDN edge).

The real Brewbase orders-api (01_Master_Curriculum/Reference_Application.md) is a later deliverable.
This single file imitates its HTTP contract closely enough to put proxies in front of it.
Python 3 standard library only; written for this course.

Settings (environment variables):
  INSTANCE              name printed in replies, the X-Served-By header and logs (default: hostname)
  PORT                  TCP port to listen on (default 3000)
  DROP_READINESS        "true" makes GET /readyz answer 503 while /healthz stays 200 (failure switch)
  INVENTORY_LATENCY_MS  extra delay added to every /orders request, as if inventory were slow (failure switch)
  RESPONSE_DELAY_MS     extra delay added to every response except /healthz and /readyz (a "far away" origin)
  MENU_CACHE_CONTROL    Cache-Control value sent with GET /menu (default: no header at all)
  STATIC_DIR            if set, other GET paths are served as files from this folder
  ASSET_CACHE_CONTROL   Cache-Control for static files under /assets/ (default: no header)
  HTML_CACHE_CONTROL    Cache-Control for other static files (default: no header)

Endpoints: GET /healthz, GET /readyz, GET /menu (with ETag), GET /orders, POST /orders {"item_id": n},
GET /whoami (what the proxy told us), GET /slow?ms=N, GET /me (personalised; never cacheable).
Every request is logged to stdout as one JSON line.
"""
import hashlib
import json
import mimetypes
import os
import socket
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

INSTANCE = os.environ.get("INSTANCE") or socket.gethostname()
PORT = int(os.environ.get("PORT", "3000"))
STATIC_DIR = os.environ.get("STATIC_DIR", "")

MENU = [
    {"id": 1, "name": "Espresso", "price_cents": 240},
    {"id": 2, "name": "Flat white", "price_cents": 340},
    {"id": 3, "name": "Masala chai", "price_cents": 310},
    {"id": 4, "name": "Almond croissant", "price_cents": 290},
]
MENU_BODY = json.dumps(MENU).encode("utf-8")
MENU_ETAG = '"menu-' + hashlib.sha256(MENU_BODY).hexdigest()[:16] + '"'
ORDERS = []
LOCK = threading.Lock()


def setting_ms(name):
    """Read a delay setting in milliseconds; an empty or invalid value means 0."""
    text = os.environ.get(name, "0").strip() or "0"
    return int(text) if text.isdigit() else 0


def flag(name):
    return os.environ.get(name, "").strip().lower() in ("1", "true", "yes", "on")


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"          # keep-alive capable, so proxies can reuse connections
    server_version = "brewbase-orders-standin/1"

    def log_message(self, fmt, *args):     # silence the default access log; we print JSON instead
        pass

    def send(self, status, body, ctype="application/json", headers=None):
        if isinstance(body, (dict, list)):
            body = json.dumps(body).encode("utf-8")
        elif isinstance(body, str):
            body = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Served-By", INSTANCE)
        for name, value in (headers or {}).items():
            if value:
                self.send_header(name, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)
        self.status_sent = status

    def log_json(self, started):
        print(json.dumps({
            "time": time.strftime("%Y-%m-%dT%H:%M:%S"), "instance": INSTANCE,
            "method": self.command, "path": self.path, "status": getattr(self, "status_sent", 0),
            "peer": self.client_address[0],
            "x_forwarded_for": self.headers.get("X-Forwarded-For", ""),
            "x_real_ip": self.headers.get("X-Real-IP", ""),
            "ms": round((time.monotonic() - started) * 1000),
        }), flush=True)

    def delay(self, path):
        if path not in ("/healthz", "/readyz"):
            time.sleep(setting_ms("RESPONSE_DELAY_MS") / 1000)
        if path == "/orders":
            time.sleep(setting_ms("INVENTORY_LATENCY_MS") / 1000)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        started = time.monotonic()
        url = urlsplit(self.path)
        path = url.path
        try:
            self.delay(path)
            if path == "/healthz":
                self.send(200, {"status": "ok", "instance": INSTANCE})
            elif path == "/readyz":
                if flag("DROP_READINESS"):
                    self.send(503, {"status": "not ready", "instance": INSTANCE, "reason": "DROP_READINESS is set"})
                else:
                    self.send(200, {"status": "ready", "instance": INSTANCE})
            elif path == "/menu":
                cache = os.environ.get("MENU_CACHE_CONTROL", "")
                if self.headers.get("If-None-Match") == MENU_ETAG:
                    self.send(304, b"", headers={"ETag": MENU_ETAG, "Cache-Control": cache})
                else:
                    self.send(200, MENU_BODY, headers={"ETag": MENU_ETAG, "Cache-Control": cache})
            elif path == "/orders":
                with LOCK:
                    self.send(200, list(ORDERS))
            elif path == "/whoami":
                self.send(200, {
                    "instance": INSTANCE, "peer": self.client_address[0],
                    "host": self.headers.get("Host", ""),
                    "x_real_ip": self.headers.get("X-Real-IP", ""),
                    "x_forwarded_for": self.headers.get("X-Forwarded-For", ""),
                    "x_forwarded_proto": self.headers.get("X-Forwarded-Proto", ""),
                })
            elif path == "/slow":
                ms = parse_qs(url.query).get("ms", ["1000"])[0]
                time.sleep((int(ms) if ms.isdigit() else 1000) / 1000)
                self.send(200, {"instance": INSTANCE, "slept_ms": int(ms) if ms.isdigit() else 1000})
            elif path == "/me":
                customer = "guest"
                for part in self.headers.get("Cookie", "").split(";"):
                    name, _, value = part.strip().partition("=")
                    if name == "bb_customer" and value:
                        customer = value
                self.send(200, {"greeting": f"Welcome back, {customer}", "customer": customer, "instance": INSTANCE},
                          headers={"Cache-Control": "private, no-store"})
            elif STATIC_DIR:
                self.serve_static(path)
            else:
                self.send(404, {"error": "no such path", "path": path, "instance": INSTANCE})
        finally:
            self.log_json(started)

    def serve_static(self, path):
        rel = "index.html" if path in ("", "/") else path.lstrip("/")
        full = os.path.realpath(os.path.join(STATIC_DIR, rel))
        root = os.path.realpath(STATIC_DIR)
        if not full.startswith(root + os.sep) or not os.path.isfile(full):
            return self.send(404, {"error": "no such file", "path": path, "instance": INSTANCE})
        with open(full, "rb") as fh:
            data = fh.read()
        ctype = mimetypes.guess_type(full)[0] or "application/octet-stream"
        name = "ASSET_CACHE_CONTROL" if path.startswith("/assets/") else "HTML_CACHE_CONTROL"
        self.send(200, data, ctype, headers={"Cache-Control": os.environ.get(name, "")})

    def do_POST(self):
        started = time.monotonic()
        path = urlsplit(self.path).path
        try:
            self.delay(path)
            if path != "/orders":
                return self.send(405 if path in ("/menu", "/healthz", "/readyz") else 404,
                                 {"error": "use POST only on /orders", "instance": INSTANCE})
            try:
                size = int(self.headers.get("Content-Length", 0))
                item_id = json.loads(self.rfile.read(size))["item_id"]
                item = next(i for i in MENU if i["id"] == item_id)
            except (ValueError, KeyError, TypeError, StopIteration):
                return self.send(400, {"error": 'send JSON like {"item_id": 1}', "instance": INSTANCE})
            with LOCK:
                order = {"id": len(ORDERS) + 1, "item": item["name"], "status": "PENDING", "taken_by": INSTANCE}
                ORDERS.append(order)
            self.send(201, order)
        finally:
            self.log_json(started)


if __name__ == "__main__":
    server = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    server.daemon_threads = True
    print(json.dumps({"event": "listening", "instance": INSTANCE, "port": PORT}), flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        sys.exit(0)

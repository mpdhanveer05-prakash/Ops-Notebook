#!/usr/bin/env python3
"""brewbase-orders: a single-file stand-in for the Brewbase orders API, used by C02 module 4-6 labs.

Standard library only (Python 3.9+). Configuration comes from environment variables, which systemd
fills from EnvironmentFile= and Environment= lines:

  ORDERS_BIND        address to listen on              (default 127.0.0.1)
  ORDERS_PORT        TCP port                          (default 3000)
  ORDERS_LOG_DIR     directory for orders.log          (default /var/log/brewbase)
  ORDERS_LOG_LEVEL   debug | info | warning | error    (default info)
  ORDERS_CACHE_DIR   where each order is also cached   (default: no cache)
  ORDERS_CACHE_MODE  bounded | unbounded               (default bounded; 'unbounded' leaks memory on purpose)

Endpoints: GET /healthz, GET /orders, POST /orders (JSON body {"item": "...", "qty": n}).
The program fails fast: if a setting is invalid or the log directory is not writable it prints a line
starting 'brewbase-orders: FATAL' and exits with status 1, so systemd and the journal show why.
"""
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LEVELS = ("debug", "info", "warning", "error")
VERSION = "c02-stub-1"


def fatal(message):
    print(f"brewbase-orders: FATAL {message}", flush=True)
    sys.exit(1)


def settings():
    bind = os.environ.get("ORDERS_BIND", "127.0.0.1")
    port_text = os.environ.get("ORDERS_PORT", "3000")
    level = os.environ.get("ORDERS_LOG_LEVEL", "info")
    log_dir = os.environ.get("ORDERS_LOG_DIR", "/var/log/brewbase")
    cache_dir = os.environ.get("ORDERS_CACHE_DIR", "")
    cache_mode = os.environ.get("ORDERS_CACHE_MODE", "bounded")
    if not port_text.isdigit() or not 1 <= int(port_text) <= 65535:
        fatal(f"ORDERS_PORT must be a number from 1 to 65535, got {port_text!r}")
    if level not in LEVELS:
        fatal(f"ORDERS_LOG_LEVEL must be one of {', '.join(LEVELS)}, got {level!r}")
    if cache_mode not in ("bounded", "unbounded"):
        fatal(f"ORDERS_CACHE_MODE must be bounded or unbounded, got {cache_mode!r}")
    return bind, int(port_text), level, log_dir, cache_dir, cache_mode


BIND, PORT, LEVEL, LOG_DIR, CACHE_DIR, CACHE_MODE = settings()
LOG_PATH = os.path.join(LOG_DIR, "orders.log")
ORDERS = []
RENDER_CACHE = []          # 'rendered menus' kept in memory; bounded mode keeps the last 8
LOCK = threading.Lock()


def log(level, message):
    if LEVELS.index(level) < LEVELS.index(LEVEL):
        return
    line = f"{time.strftime('%Y-%m-%dT%H:%M:%S')} {level.upper()} {message}"
    print(line, flush=True)
    try:
        with open(LOG_PATH, "a", encoding="utf-8") as fh:
            fh.write(line + "\n")
    except OSError as exc:
        print(f"brewbase-orders: ERROR cannot write {LOG_PATH}: {exc.strerror}", flush=True)


def check_log_dir():
    try:
        with open(LOG_PATH, "a", encoding="utf-8"):
            pass
    except OSError as exc:
        fatal(f"cannot write to {LOG_PATH}: {exc.strerror} (running as uid {os.getuid()})")


def render_menu_forever():
    """Background job that 'pre-renders the menu' every half second (4 MiB per render)."""
    while True:
        page = bytearray(b"m") * (4 * 1024 * 1024)   # filled, so the memory is really used
        with LOCK:
            RENDER_CACHE.append(page)
            if CACHE_MODE == "bounded":
                del RENDER_CACHE[:-8]
        time.sleep(0.5)


class Handler(BaseHTTPRequestHandler):
    server_version = "brewbase-orders/" + VERSION

    def log_message(self, fmt, *args):       # route access logs through our logger
        log("debug", "%s %s" % (self.address_string(), fmt % args))

    def reply(self, code, body):
        data = (json.dumps(body) + "\n").encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/healthz":
            self.reply(200, {"status": "ok", "service": "brewbase-orders", "version": VERSION,
                             "pid": os.getpid(), "cached_renders": len(RENDER_CACHE)})
        elif self.path == "/orders":
            with LOCK:
                self.reply(200, {"orders": ORDERS})
        else:
            self.reply(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/orders":
            self.reply(404, {"error": "not found"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
            order = json.loads(self.rfile.read(length) or b"{}")
            item, qty = str(order["item"]), int(order.get("qty", 1))
        except (ValueError, KeyError, TypeError):
            self.reply(400, {"error": "send JSON like {\"item\": \"flat white\", \"qty\": 1}"})
            return
        with LOCK:
            order_id = len(ORDERS) + 1
            record = {"id": order_id, "item": item, "qty": qty}
            ORDERS.append(record)
        if CACHE_DIR:
            try:
                with open(os.path.join(CACHE_DIR, f"order-{os.getpid()}-{order_id}.json"), "w") as fh:
                    json.dump(record, fh)
            except OSError as exc:
                log("error", f"order {order_id} not cached: {exc.strerror}")
                self.reply(500, {"error": f"order cache write failed: {exc.strerror}"})
                return
        log("info", f"order {order_id}: {qty} x {item}")
        self.reply(201, record)


def main():
    check_log_dir()
    try:
        server = ThreadingHTTPServer((BIND, PORT), Handler)
    except OSError as exc:
        fatal(f"cannot listen on {BIND}:{PORT}: {exc.strerror}")
    threading.Thread(target=render_menu_forever, daemon=True).start()
    log("info", f"brewbase-orders {VERSION} listening on http://{BIND}:{PORT} "
                f"(log level {LEVEL}, cache {CACHE_MODE})")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

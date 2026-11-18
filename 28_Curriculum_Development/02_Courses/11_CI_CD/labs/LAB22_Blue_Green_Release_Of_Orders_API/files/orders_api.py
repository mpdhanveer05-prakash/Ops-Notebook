#!/usr/bin/env python3
"""orders-api stand-in for the C11 deployment labs (L21 to L24, L28).

Written for this course, in the style of the C02 and C04 stand-ins (Python standard library only).
It imitates the parts of the Brewbase orders-api contract that a deployment pipeline touches.

Settings (environment variables):
  VERSION               version string returned by /version and the X-Version header (default "dev")
  INSTANCE              name used in X-Served-By and logs (default: hostname)
  PORT                  TCP port (default 3000)
  READY_DELAY_S         seconds after start before /readyz answers 200 (default 0): a slow warm-up
  DROP_READINESS        "true": /readyz always answers 503, /healthz stays 200   (failure switch)
  INVENTORY_LATENCY_MS  extra delay on every /orders request                      (failure switch)
  BAD_CONFIG_KEY        "true": starts and looks healthy, but every /orders request answers
                        500 "missing config key" (a bad release that shallow checks miss) (failure switch)
  DRAIN_S               on SIGTERM, /readyz answers 503 for this many seconds before the server
                        stops accepting connections (default 3)

Endpoints: GET /healthz /readyz /version /orders /events?n=N /metrics, POST /orders {"item": "..."}.
Metrics (Prometheus text format): http_requests_total{method,path,code},
http_request_duration_seconds histogram, app_info{version}.
Every request except /metrics is logged to stdout as one JSON line.
"""
import json
import os
import signal
import socket
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

VERSION = os.environ.get("VERSION", "dev")
INSTANCE = os.environ.get("INSTANCE") or socket.gethostname()
PORT = int(os.environ.get("PORT", "3000"))
STARTED = time.monotonic()
BUCKETS = (0.05, 0.1, 0.25, 0.5, 1.0, 2.5)
KNOWN_PATHS = {"/healthz", "/readyz", "/version", "/orders", "/events", "/metrics"}
LOCK = threading.Lock()
ORDERS = []
COUNTS = {}                                   # (method, path, code) -> n
HIST = {"buckets": [0] * len(BUCKETS), "inf": 0, "sum": 0.0, "count": 0}
STATE = {"draining": False, "inflight": 0}


def flag(name):
    return os.environ.get(name, "").strip().lower() in ("1", "true", "yes", "on")


def ms_setting(name):
    text = os.environ.get(name, "0").strip() or "0"
    return int(text) if text.isdigit() else 0


def ready():
    if STATE["draining"] or flag("DROP_READINESS"):
        return False
    return time.monotonic() - STARTED >= float(os.environ.get("READY_DELAY_S", "0") or 0)


def observe(method, path, code, seconds):
    label = path if path in KNOWN_PATHS else "other"
    with LOCK:
        COUNTS[(method, label, code)] = COUNTS.get((method, label, code), 0) + 1
        if label == "/metrics":
            return
        HIST["sum"] += seconds
        HIST["count"] += 1
        for i, upper in enumerate(BUCKETS):
            if seconds <= upper:
                HIST["buckets"][i] += 1
        HIST["inf"] += 1


def render_metrics():
    lines = ["# TYPE app_info gauge", f'app_info{{version="{VERSION}",instance="{INSTANCE}"}} 1',
             "# TYPE http_requests_total counter"]
    with LOCK:
        for (method, path, code), n in sorted(COUNTS.items()):
            lines.append(f'http_requests_total{{method="{method}",path="{path}",code="{code}"}} {n}')
        lines.append("# TYPE http_request_duration_seconds histogram")
        for upper, n in zip(BUCKETS, HIST["buckets"]):
            lines.append(f'http_request_duration_seconds_bucket{{le="{upper}"}} {n}')
        lines.append(f'http_request_duration_seconds_bucket{{le="+Inf"}} {HIST["inf"]}')
        lines.append(f'http_request_duration_seconds_sum {HIST["sum"]:.6f}')
        lines.append(f'http_request_duration_seconds_count {HIST["count"]}')
    return "\n".join(lines) + "\n"


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "brewbase-orders-standin/c11"

    def log_message(self, fmt, *args):
        pass

    def send(self, status, body, ctype="application/json"):
        if isinstance(body, str):
            data = body.encode()
        else:
            data = (json.dumps(body) + "\n").encode()
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("X-Version", VERSION)
        self.send_header("X-Served-By", INSTANCE)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)
        self.code = status

    def handle_any(self):
        started = time.monotonic()
        url = urlsplit(self.path)
        path = url.path
        self.code = 0
        with LOCK:
            STATE["inflight"] += 1
        try:
            if path == "/healthz":
                self.send(200, {"status": "ok", "instance": INSTANCE})
            elif path == "/readyz":
                if ready():
                    self.send(200, {"status": "ready", "version": VERSION, "instance": INSTANCE})
                else:
                    self.send(503, {"status": "not ready", "version": VERSION, "instance": INSTANCE})
            elif path == "/version":
                self.send(200, {"version": VERSION, "instance": INSTANCE})
            elif path == "/metrics":
                self.send(200, render_metrics(), "text/plain; version=0.0.4")
            elif path == "/events" and self.command == "GET":
                self.stream(int(parse_qs(url.query).get("n", ["5"])[0]))
            elif path == "/orders":
                self.orders()
            else:
                self.send(404, {"error": "no such path", "path": path})
        except (BrokenPipeError, ConnectionResetError):
            self.close_connection = True
        finally:
            with LOCK:
                STATE["inflight"] -= 1
            observe(self.command, path, str(self.code or 499), time.monotonic() - started)
            if path != "/metrics":
                print(json.dumps({"time": time.strftime("%Y-%m-%dT%H:%M:%S"), "instance": INSTANCE, "version": VERSION,
                                  "method": self.command, "path": self.path, "status": self.code,
                                  "ms": round((time.monotonic() - started) * 1000)}), flush=True)

    def orders(self):
        time.sleep(ms_setting("INVENTORY_LATENCY_MS") / 1000)
        if flag("BAD_CONFIG_KEY"):
            return self.send(500, {"error": "missing config key INVENTORY_URL"})
        if self.command == "GET":
            with LOCK:
                return self.send(200, list(ORDERS))
        if self.command == "POST":
            try:
                size = int(self.headers.get("Content-Length", 0))
                item = str(json.loads(self.rfile.read(size))["item"])
            except (ValueError, KeyError, TypeError):
                return self.send(400, {"error": "send JSON like {\"item\": \"flat white\"}"})
            with LOCK:
                order = {"id": len(ORDERS) + 1, "item": item, "taken_by": INSTANCE, "version": VERSION}
                ORDERS.append(order)
            return self.send(201, order)
        self.send(405, {"error": "method not allowed"})

    def stream(self, count):
        """A long-lived response: one line per half second, like a server-sent-events feed."""
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("X-Version", VERSION)
        self.send_header("Connection", "close")
        self.end_headers()
        self.code = 200
        self.close_connection = True
        for i in range(count):
            self.wfile.write(f"data: {json.dumps({'version': VERSION, 'tick': i})}\n\n".encode())
            self.wfile.flush()
            time.sleep(0.5)

    do_GET = do_POST = do_HEAD = handle_any


def main():
    server = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    server.daemon_threads = True              # idle keep-alive connections must not block exit

    def on_term(signum, frame):
        def shutdown():
            STATE["draining"] = True
            time.sleep(float(os.environ.get("DRAIN_S", "3") or 0))
            server.shutdown()
        threading.Thread(target=shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, on_term)
    print(json.dumps({"event": "listening", "instance": INSTANCE, "version": VERSION, "port": PORT}), flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    deadline = time.monotonic() + 10          # wait for requests that are still being served
    while STATE["inflight"] > 0 and time.monotonic() < deadline:
        time.sleep(0.05)
    server.server_close()
    sys.exit(0)


if __name__ == "__main__":
    main()

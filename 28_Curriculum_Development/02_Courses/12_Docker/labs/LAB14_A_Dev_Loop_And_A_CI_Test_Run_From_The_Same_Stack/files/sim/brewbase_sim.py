"""Brewbase stand-in services for the C12 labs.

One file, four roles chosen by the ROLE environment variable:
  orders-api, inventory-api, worker, migrate.
These are teaching stand-ins written with the Python standard library plus psycopg.
They are NOT the real Brewbase code (the reference application is a specification only).
The message queue is used through the RabbitMQ management HTTP API to avoid an AMQP library.
"""
import base64
import json
import os
import random
import socket
import sys
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROLE = os.environ.get("ROLE", "orders-api")


def secret(name, default=""):
    """Read NAME_FILE (a Compose secret) if set, else NAME, else the default."""
    path = os.environ.get(name + "_FILE")
    if path:
        with open(path, encoding="utf-8") as handle:
            return handle.read().strip()
    return os.environ.get(name, default)


def log(**fields):
    print(json.dumps({"ts": time.strftime("%Y-%m-%dT%H:%M:%S"), "role": ROLE, **fields}), flush=True)


# --- configuration -----------------------------------------------------------------
# Failure switch BAD_CONFIG_KEY: the database host is looked up under the wrong key.
DB_HOST = os.environ.get("DB_HOSTNAME" if os.environ.get("BAD_CONFIG_KEY") else "DB_HOST", "localhost")
DB_NAME = os.environ.get("DB_NAME", "brewbase")
DB_USER = os.environ.get("DB_USER", "brewbase")
CACHE_HOST = os.environ.get("CACHE_HOST", "cache")
QUEUE_HOST = os.environ.get("QUEUE_HOST", "queue")
QUEUE_USER = os.environ.get("QUEUE_USER", "brewbase")
INVENTORY_URL = os.environ.get("INVENTORY_URL", "http://inventory-api:5000")
QUEUE_NAME = "order-processing"
VERSION_FILE = os.environ.get("VERSION_FILE", "/app/VERSION")
DROP_READINESS = bool(os.environ.get("DROP_READINESS"))
LEAK = []  # ORDERS_MEMORY_LEAK keeps one MiB per order here

# Failure switch FAIL_DB_POOL_SIZE: only this many requests may use the database at once.
POOL_SIZE = int(os.environ.get("FAIL_DB_POOL_SIZE") or 10)
POOL = threading.BoundedSemaphore(max(POOL_SIZE, 1))


class PoolExhausted(Exception):
    pass


def db_connect():
    import psycopg  # imported late so tests can run without the package
    return psycopg.connect(host=DB_HOST, dbname=DB_NAME, user=DB_USER,
                           password=secret("DB_PASSWORD"), connect_timeout=3, autocommit=True)


class Pooled:
    """Context manager: take a pool slot, open a connection, release both on exit."""

    def __enter__(self):
        if not POOL.acquire(timeout=0.2):
            raise PoolExhausted()
        try:
            self.conn = db_connect()
        except Exception:
            POOL.release()
            raise
        if os.environ.get("FAIL_DB_POOL_SIZE"):
            time.sleep(0.3)  # the simulated slow query that makes a tiny pool visible
        return self.conn

    def __exit__(self, *exc):
        try:
            self.conn.close()
        finally:
            POOL.release()


def cache_ping():
    with socket.create_connection((CACHE_HOST, int(os.environ.get("CACHE_PORT", "6379"))), timeout=2) as sock:
        sock.sendall(b"PING\r\n")
        return sock.recv(64).startswith(b"+PONG")


def mq(method, path, body=None):
    password = secret("QUEUE_PASSWORD")
    token = base64.b64encode(f"{QUEUE_USER}:{password}".encode()).decode()
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(f"http://{QUEUE_HOST}:15672/api{path}", data=data, method=method,
                                 headers={"Content-Type": "application/json", "Authorization": "Basic " + token})
    with urllib.request.urlopen(req, timeout=5) as resp:
        raw = resp.read()
        return json.loads(raw) if raw else None


def declare_queue():
    mq("PUT", f"/queues/%2F/{QUEUE_NAME}", {"durable": True})


def publish_order(order_id):
    result = mq("POST", "/exchanges/%2F/amq.default/publish",
                {"properties": {}, "routing_key": QUEUE_NAME, "payload": json.dumps({"order_id": order_id}),
                 "payload_encoding": "string"})
    return bool(result and result.get("routed"))


def http_json(method, url, body=None, timeout=5):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, json.loads(resp.read() or b"null")
    except urllib.error.HTTPError as err:
        return err.code, None


STOCK = {"espresso": 100000, "latte": 100000, "cold-brew": 100000, "croissant": 100000}
STOCK_LOCK = threading.Lock()


# --- HTTP plumbing -----------------------------------------------------------------
class Handler(BaseHTTPRequestHandler):
    server_version = "brewbase-sim"

    def log_message(self, fmt, *args):
        log(msg="request", line=self.requestline, status=args[1] if len(args) > 1 else "-")

    def send_json(self, status, payload):
        raw = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def read_json(self):
        length = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(length) or b"{}")

    def do_GET(self):
        self.route("GET")

    def do_POST(self):
        self.route("POST")

    def route(self, method):
        try:
            self.handle_route(method)
        except PoolExhausted:
            log(msg="database pool exhausted, dropping the connection", pool=POOL_SIZE)
            self.close_connection = True  # no reply at all: a reverse proxy reports 502
        except Exception as err:  # noqa: BLE001 - a teaching service reports every failure
            log(msg="request failed", error=repr(err))
            self.send_json(500, {"error": str(err)})

    def handle_route(self, method):
        path = self.path.split("?")[0]
        if method == "GET" and path == "/healthz":
            return self.send_json(200, {"status": "ok"})
        if method == "GET" and path == "/readyz":
            return self.readyz()
        if ROLE == "orders-api":
            return self.orders(method, path)
        if ROLE == "inventory-api":
            return self.inventory(method, path)
        return self.send_json(404, {"error": "not found"})

    def readyz(self):
        if DROP_READINESS:
            return self.send_json(503, {"ready": False, "reason": "DROP_READINESS is set"})
        problems = []
        if ROLE == "orders-api":
            try:
                with Pooled() as conn:
                    conn.execute("SELECT 1")
            except PoolExhausted:
                raise
            except Exception as err:  # noqa: BLE001
                problems.append("database: " + repr(err))
            try:
                if not cache_ping():
                    problems.append("cache: no PONG")
            except OSError as err:
                problems.append("cache: " + repr(err))
        if problems:
            return self.send_json(503, {"ready": False, "problems": problems})
        return self.send_json(200, {"ready": True})

    def orders(self, method, path):
        if method == "GET" and path == "/version":
            with open(VERSION_FILE, encoding="utf-8") as handle:
                return self.send_json(200, {"version": handle.read().strip()})
        if method == "POST" and path == "/orders":
            body = self.read_json()
            item, qty = str(body.get("item", "espresso")), int(body.get("qty", 1))
            if os.environ.get("ORDERS_MEMORY_LEAK"):
                LEAK.append(b"x" * (1024 * 1024))
            with Pooled() as conn:
                row = conn.execute("INSERT INTO orders (item, qty) VALUES (%s, %s) RETURNING id",
                                   (item, qty)).fetchone()
            order_id = row[0]
            declare_queue()
            publish_order(order_id)
            return self.send_json(201, {"id": order_id, "status": "PENDING"})
        if method == "GET" and path.startswith("/orders/"):
            with Pooled() as conn:
                row = conn.execute("SELECT id, item, qty, status FROM orders WHERE id = %s",
                                   (int(path.rsplit("/", 1)[1]),)).fetchone()
            if not row:
                return self.send_json(404, {"error": "no such order"})
            return self.send_json(200, {"id": row[0], "item": row[1], "qty": row[2], "status": row[3]})
        return self.send_json(404, {"error": "not found"})

    def inventory(self, method, path):
        if method == "POST" and path == "/reservations":
            body = self.read_json()
            time.sleep(int(os.environ.get("INVENTORY_LATENCY_MS") or 0) / 1000)
            item, qty = str(body.get("item", "espresso")), int(body.get("qty", 1))
            with STOCK_LOCK:
                have = STOCK.get(item, 0)
                if qty > have:
                    return self.send_json(409, {"reserved": False, "reason": "insufficient stock"})
                STOCK[item] = have - qty
            return self.send_json(200, {"reserved": True})
        return self.send_json(404, {"error": "not found"})


# --- roles -------------------------------------------------------------------------
def serve(default_port):
    port = int(os.environ.get("PORT", default_port))
    log(msg="listening", port=port, db_host=DB_HOST)
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()


def process_one(order_id):
    status, _ = http_json("POST", INVENTORY_URL + "/reservations", {"item": "espresso", "qty": 1})
    outcome = "CONFIRMED" if status == 200 else "REJECTED"
    with Pooled() as conn:
        conn.execute("UPDATE orders SET status = %s WHERE id = %s", (outcome, order_id))
    log(msg="order processed", order_id=order_id, status=outcome)


def worker():
    heartbeat = os.environ.get("HEARTBEAT_FILE", "/tmp/heartbeat")
    crash_rate = float(os.environ.get("WORKER_CRASH_RATE") or 0)
    log(msg="worker starting", queue_host=QUEUE_HOST, crash_rate=crash_rate)
    while True:
        try:
            declare_queue()
            messages = mq("POST", f"/queues/%2F/{QUEUE_NAME}/get",
                          {"count": 1, "ackmode": "ack_requeue_false", "encoding": "auto"})
            with open(heartbeat, "w", encoding="utf-8") as handle:
                handle.write(str(time.time()))
            if not messages:
                time.sleep(0.5)
                continue
            for message in messages:
                if random.random() < crash_rate:
                    log(msg="WORKER_CRASH_RATE triggered, exiting")
                    sys.exit(1)
                process_one(json.loads(message["payload"])["order_id"])
        except Exception as err:  # noqa: BLE001
            log(msg="worker error", error=repr(err))
            time.sleep(2)


def migrate():
    for attempt in range(1, 6):
        try:
            with Pooled() as conn:
                conn.execute("CREATE TABLE IF NOT EXISTS orders (id serial PRIMARY KEY, item text NOT NULL,"
                             " qty integer NOT NULL, status text NOT NULL DEFAULT 'PENDING',"
                             " created_at timestamptz NOT NULL DEFAULT now())")
            log(msg="migration finished")
            return
        except Exception as err:  # noqa: BLE001
            log(msg="migration attempt failed", attempt=attempt, error=repr(err))
            time.sleep(2)
    sys.exit(1)


if __name__ == "__main__":
    {"orders-api": lambda: serve(3000), "inventory-api": lambda: serve(5000),
     "worker": worker, "migrate": migrate}[ROLE]()

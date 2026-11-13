#!/usr/bin/env python3
"""minicloud: a tiny offline stand-in for cloud building blocks, standard library only.

Used by C16 labs 19-23. Each piece is an ordinary local process on 127.0.0.1:
  db         a key-value "database" node with primary/replica roles and replication lag
  inventory  a stub inventory-api
  api        a stand-in for Brewbase orders-api (/healthz /readyz /metrics, JSON logs)
  lb         a health-checking round-robin load balancer
  alerts     a miniature alert evaluator (threshold, duration, missing data)
  load       a load generator that places and re-reads orders
  stack      start, stop and kill the processes listed in a stack.json file
It models behaviour (health checks, lag, failover); it is not a performance model of real services.
"""
import argparse, json, os, queue, signal, subprocess, sys, threading, time, uuid
from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib import request as urlrequest, error as urlerror

LOCK = threading.Lock()


def jget(url, timeout=1.0):
    with urlrequest.urlopen(url, timeout=timeout) as r:
        return r.status, json.loads(r.read() or b"null")


def jpost(url, body=None, timeout=1.0):
    data = json.dumps(body if body is not None else {}).encode()
    req = urlrequest.Request(url, data=data, method="POST", headers={"Content-Type": "application/json"})
    try:
        with urlrequest.urlopen(req, timeout=timeout) as r:
            return r.status, json.loads(r.read() or b"null")
    except urlerror.HTTPError as e:
        try:
            return e.code, json.loads(e.read() or b"null")
        except Exception:
            return e.code, None


class Base(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):  # silence default access log
        pass

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n) if n else b""
        try:
            return json.loads(raw) if raw else {}
        except ValueError:
            return {}

    def send(self, code, obj=None, text=None, ctype=None):
        if text is None:
            text = json.dumps(obj)
            ctype = ctype or "application/json"
        data = text.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype or "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def run_server(handler, port):
    srv = ThreadingHTTPServer(("127.0.0.1", port), handler)
    srv.daemon_threads = True
    srv.request_queue_size = 128
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


# ---------------------------------------------------------------- db
def cmd_db(a):
    state = {"role": a.role, "docs": {}, "peer": a.peer}
    q = queue.Queue()

    def shipper():
        while True:
            ts, key, doc = q.get()
            wait = ts + a.lag - time.time()
            if wait > 0:
                time.sleep(wait)
            if state["peer"]:
                try:
                    jpost(state["peer"] + "/apply", {"id": key, "doc": doc}, timeout=1.0)
                except Exception:
                    pass

    threading.Thread(target=shipper, daemon=True).start()

    class H(Base):
        def do_GET(self):
            p = self.path
            if p == "/healthz":
                return self.send(200, text="ok")
            if p == "/status":
                with LOCK:
                    return self.send(200, {"role": state["role"], "count": len(state["docs"]), "lag_s": a.lag})
            if p.startswith("/read?id="):
                with LOCK:
                    doc = state["docs"].get(p.split("=", 1)[1])
                return self.send(200, doc) if doc else self.send(404, {"error": "not found"})
            self.send(404, {"error": "no route"})

        def do_POST(self):
            b = self.body()
            if self.path == "/write":
                with LOCK:
                    if state["role"] != "primary":
                        return self.send(409, {"error": "read-only replica"})
                    state["docs"][b["id"]] = b["doc"]
                q.put((time.time(), b["id"], b["doc"]))
                return self.send(200, {"ok": True})
            if self.path == "/apply":
                with LOCK:
                    state["docs"][b["id"]] = b["doc"]
                return self.send(200, {"ok": True})
            if self.path == "/promote":
                with LOCK:
                    state["role"] = "primary"
                    state["peer"] = None
                return self.send(200, {"role": "primary"})
            self.send(404, {"error": "no route"})

    run_server(H, a.port)


# ---------------------------------------------------------------- inventory
def cmd_inventory(a):
    class H(Base):
        def do_GET(self):
            self.send(200, text="ok")

        def do_POST(self):
            self.body()
            time.sleep(a.latency_ms / 1000.0)
            self.send(200, {"reserved": True})

    run_server(H, a.port)


# ---------------------------------------------------------------- api
def cmd_api(a):
    counts = {}
    dur = {"sum": 0.0, "n": 0}
    inflight = {"n": 0}
    sem = threading.Semaphore(a.capacity)
    logf = open(a.log, "a", buffering=1, encoding="utf-8") if a.log else sys.stdout

    def cluster():
        with open(a.cluster, encoding="utf-8") as f:
            return json.load(f)

    def flag(name):
        return a.flags and os.path.exists(os.path.join(a.flags, name))

    class H(Base):
        def handle_one_request(self):
            self._t0 = time.time()
            super().handle_one_request()

        def reply(self, code, obj=None, text=None, err=None, ctype=None):
            ms = (time.time() - self._t0) * 1000
            with LOCK:
                counts[code] = counts.get(code, 0) + 1
                dur["sum"] += ms / 1000
                dur["n"] += 1
            rec = {"ts": round(time.time(), 3), "level": "error" if code >= 500 else "info", "service": "orders-api",
                   "zone": a.zone, "method": self.command, "path": self.path, "status": code, "ms": round(ms, 1),
                   "request_id": self.headers.get("X-Request-Id", "-")}
            if err:
                rec["error"] = err
            logf.write(json.dumps(rec) + "\n")
            self.send(code, obj, text, ctype)

        def route(self):
            p = self.path
            if p in ("/", "/healthz"):
                return self.reply(200, text="orders-api zone %s ok" % a.zone)
            if p == "/metrics":
                lines = ["# TYPE orders_api_requests_total counter"]
                with LOCK:
                    for c, n in sorted(counts.items()):
                        lines.append('orders_api_requests_total{zone="%s",code="%d"} %d' % (a.zone, c, n))
                    lines += ['orders_api_request_seconds_sum{zone="%s"} %.4f' % (a.zone, dur["sum"]),
                              'orders_api_request_seconds_count{zone="%s"} %d' % (a.zone, dur["n"]),
                              'orders_api_inflight{zone="%s"} %d' % (a.zone, inflight["n"])]
                return self.send(200, text="\n".join(lines) + "\n")
            if p == "/readyz":
                if flag("impaired") or flag("not_ready"):
                    return self.reply(503, {"ready": False, "reason": "flag"}, err="not ready by flag")
                try:
                    st, s = jget(cluster()["primary"] + "/status", timeout=0.3)
                    if s.get("role") != "primary":
                        raise RuntimeError("db is not primary")
                except Exception as e:
                    return self.reply(503, {"ready": False, "reason": "database"}, err="db check failed: %s" % e)
                return self.reply(200, {"ready": True})
            if flag("impaired"):
                return self.reply(503, {"error": "zone impaired"}, err="zone impaired")
            if p == "/menu" and self.command == "GET":
                return self.reply(200, {"menu": ["espresso", "latte", "flat white"]})
            with sem:
                with LOCK:
                    inflight["n"] += 1
                try:
                    time.sleep(a.work_ms / 1000.0)
                    return self.orders(p)
                finally:
                    with LOCK:
                        inflight["n"] -= 1

        def orders(self, p):
            try:
                c = cluster()
                if self.command == "POST" and p == "/orders":
                    b = self.body()
                    oid = uuid.uuid4().hex[:10]
                    doc = {"id": oid, "item": b.get("item", "latte"), "status": "PENDING"}
                    st, r = jpost(c["primary"] + "/write", {"id": oid, "doc": doc}, 1.0)
                    if st != 200:
                        return self.reply(500, {"error": "write failed"}, err="db write returned %s" % st)
                    if a.inventory:
                        try:
                            jpost(a.inventory + "/reservations", {"order": oid}, timeout=a.inventory_timeout)
                        except Exception as e:
                            return self.reply(502, {"error": "inventory-api unavailable", "id": oid}, err="inventory call failed: %s" % e)
                    doc["status"] = "CONFIRMED"
                    jpost(c["primary"] + "/write", {"id": oid, "doc": doc}, 1.0)
                    return self.reply(201, {"id": oid, "status": "CONFIRMED"})
                if self.command == "GET" and p.startswith("/orders/"):
                    oid = p.rsplit("/", 1)[1]
                    use_primary = c.get("order_reads", "primary") == "primary" or not c.get("replica")
                    src = c["primary"] if use_primary else c["replica"]
                    st, doc = jget(src + "/read?id=" + oid, timeout=1.0)
                    return self.reply(200, doc)
            except urlerror.HTTPError as e:
                return self.reply(404 if e.code == 404 else 502, {"error": "upstream %s" % e.code}, err="upstream %s" % e.code)
            except Exception as e:
                return self.reply(500, {"error": "backend failure"}, err="%s: %s" % (type(e).__name__, e))
            self.reply(404, {"error": "no route"})

        do_GET = do_POST = route

    run_server(H, a.port)

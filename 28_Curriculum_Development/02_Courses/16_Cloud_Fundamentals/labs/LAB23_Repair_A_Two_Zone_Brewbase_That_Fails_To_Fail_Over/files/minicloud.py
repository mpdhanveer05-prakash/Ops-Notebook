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


# ---------------------------------------------------------------- lb
def cmd_lb(a):
    """Round-robin load balancer. Config (JSON, re-read every health cycle):
    {"backends":[{"name":"api-a","url":"http://127.0.0.1:18001","zone":"A"}],
     "health":{"path":"/readyz","interval_s":0.5,"timeout_s":0.4,"unhealthy_threshold":3,"healthy_threshold":2}}"""
    st = {"cfg": None, "b": {}, "rr": 0}
    stats = deque()

    def load_cfg():
        with open(a.config, encoding="utf-8") as f:
            cfg = json.load(f)
        with LOCK:
            st["cfg"] = cfg
            names = {b["name"] for b in cfg["backends"]}
            for b in cfg["backends"]:
                cur = st["b"].get(b["name"])
                if cur is None or cur["url"] != b["url"]:
                    st["b"][b["name"]] = {"url": b["url"], "zone": b.get("zone", "-"), "healthy": False, "ok": 0, "bad": 0, "since": time.time()}
            for n in list(st["b"]):
                if n not in names:
                    del st["b"][n]

    def probe(name, url, path, timeout):
        ok = False
        try:
            with urlrequest.urlopen(url + path, timeout=timeout) as r:
                ok = 200 <= r.status < 300
        except Exception:
            ok = False
        with LOCK:
            b = st["b"].get(name)
            if not b:
                return
            h = st["cfg"]["health"]
            if ok:
                b["ok"] += 1
                b["bad"] = 0
                if not b["healthy"] and b["ok"] >= h["healthy_threshold"]:
                    b["healthy"], b["since"] = True, time.time()
            else:
                b["bad"] += 1
                b["ok"] = 0
                if b["healthy"] and b["bad"] >= h["unhealthy_threshold"]:
                    b["healthy"], b["since"] = False, time.time()

    def health_loop():
        while True:
            try:
                load_cfg()
                h = st["cfg"]["health"]
                ths = []
                with LOCK:
                    items = [(n, b["url"]) for n, b in st["b"].items()]
                for n, u in items:
                    t = threading.Thread(target=probe, args=(n, u, h["path"], h["timeout_s"]), daemon=True)
                    t.start()
                    ths.append(t)
                for t in ths:
                    t.join(h["timeout_s"] + 0.5)
                time.sleep(h["interval_s"])
            except Exception as e:
                sys.stderr.write("lb health loop: %s\n" % e)
                time.sleep(0.5)

    load_cfg()
    threading.Thread(target=health_loop, daemon=True).start()

    def pick():
        with LOCK:
            healthy = [n for n, b in sorted(st["b"].items()) if b["healthy"]]
            if not healthy:
                return None
            st["rr"] += 1
            n = healthy[st["rr"] % len(healthy)]
            return n, st["b"][n]["url"]

    class H(Base):
        def route(self):
            if self.path == "/lb/healthz":
                return self.send(200, text="ok")
            if self.path == "/lb/status":
                now = time.time()
                with LOCK:
                    while stats and stats[0][0] < now - 5:
                        stats.popleft()
                    recent = list(stats)
                    bs = {n: {"zone": b["zone"], "healthy": b["healthy"], "consecutive_ok": b["ok"], "consecutive_bad": b["bad"]} for n, b in st["b"].items()}
                lat = [r[1] for r in recent]
                return self.send(200, {"backends": bs, "window_s": 5, "rps": round(len(recent) / 5.0, 2),
                                       "avg_ms": round(sum(lat) / len(lat), 1) if lat else 0.0,
                                       "p95_ms": round(sorted(lat)[int(0.95 * (len(lat) - 1))], 1) if lat else 0.0,
                                       "errors_5xx": sum(1 for r in recent if r[2] >= 500), "requests": len(recent),
                                       "health": st["cfg"]["health"]})
            t0 = time.time()
            choice = pick()
            if choice is None:
                code, out = 503, b'{"error":"no healthy backends"}'
            else:
                n, url = choice
                try:
                    n_in = int(self.headers.get("Content-Length") or 0)
                    data = self.rfile.read(n_in) if n_in else None
                    req = urlrequest.Request(url + self.path, data=data, method=self.command,
                                             headers={"Content-Type": "application/json", "X-Request-Id": uuid.uuid4().hex[:8]})
                    try:
                        with urlrequest.urlopen(req, timeout=a.timeout) as r:
                            code, out = r.status, r.read()
                    except urlerror.HTTPError as e:
                        code, out = e.code, e.read()
                except Exception:
                    code, out = 502, b'{"error":"bad gateway"}'
            with LOCK:
                stats.append((time.time(), (time.time() - t0) * 1000, code))
            self.send(code, text=out.decode("utf-8", "replace"), ctype="application/json")

        do_GET = do_POST = route

    run_server(H, a.port)


# ---------------------------------------------------------------- alerts
def parse_metrics(text):
    tot = err = 0.0
    for line in text.splitlines():
        if line.startswith("orders_api_requests_total{"):
            code = line.split('code="')[1].split('"')[0]
            val = float(line.rsplit(" ", 1)[1])
            tot += val
            if code.startswith("5"):
                err += val
    return tot, err


def cmd_alerts(a):
    """Miniature alert evaluator: error ratio over a window, a 'for' duration, and a missing-data policy."""
    def load_cfg():
        with open(a.rules, encoding="utf-8") as f:
            return json.load(f)

    cfg = load_cfg()
    samples = {t: deque() for t in cfg["targets"]}
    rules = {}
    interval = cfg.get("scrape_interval_s", 1.0)

    def emit(name, state, detail):
        line = "%s %-8s %s %s" % (time.strftime("%H:%M:%S"), state, name, detail)
        print(line, flush=True)

    while True:
        now = time.time()
        reachable = 0
        try:
            cfg = load_cfg()  # rules are re-read every cycle, so edits apply without a restart
        except (OSError, ValueError):
            pass
        for r in cfg["rules"]:
            cur = rules.setdefault(r["name"], {"rule": r, "state": "OK", "breach_since": None})
            cur["rule"] = r
        for t in cfg["targets"]:
            try:
                with urlrequest.urlopen(t, timeout=0.8) as r:
                    tot, err = parse_metrics(r.read().decode())
                samples[t].append((now, tot, err))
                reachable += 1
            except Exception:
                pass
        for name, r in rules.items():
            rule = r["rule"]
            w = rule["window_s"]
            d_tot = d_err = 0.0
            for t, dq in samples.items():
                while dq and dq[0][0] < now - w - interval:
                    dq.popleft()
                if len(dq) >= 2 and dq[-1][0] >= now - 2 * interval - 0.5:
                    d_tot += max(0.0, dq[-1][1] - dq[0][1])
                    d_err += max(0.0, dq[-1][2] - dq[0][2])
            if reachable == 0:
                policy = rule.get("missing_data", "notbreaching")
                breaching = {"breaching": True, "notbreaching": False}.get(policy)
                ratio_txt = "no data (policy %s)" % policy
                if breaching is None:  # ignore: keep the current state
                    continue
            else:
                ratio = (d_err / d_tot) if d_tot >= rule.get("min_requests", 5) else 0.0
                breaching = ratio >= rule["threshold"]
                ratio_txt = "error_ratio=%.3f over %ss (%d of %d)" % (ratio, w, d_err, d_tot)
            if breaching:
                if r["breach_since"] is None:
                    r["breach_since"] = now
                if r["state"] != "FIRING" and now - r["breach_since"] >= rule["for_s"]:
                    r["state"] = "FIRING"
                    emit(name, "FIRING", ratio_txt)
                elif r["state"] == "OK":
                    r["state"] = "PENDING"
                    emit(name, "PENDING", ratio_txt)
            else:
                r["breach_since"] = None
                if r["state"] in ("FIRING", "PENDING"):
                    emit(name, "RESOLVED" if r["state"] == "FIRING" else "OK", ratio_txt)
                    r["state"] = "OK"
        if a.state:
            with open(a.state, "w", encoding="utf-8") as f:
                json.dump({n: r["state"] for n, r in rules.items()}, f)
        time.sleep(interval)


# ---------------------------------------------------------------- load
def cmd_load(a):
    """Place orders at a stepped rate and re-read each one. Profile: 'seconds:rps,seconds:rps'."""
    from concurrent.futures import ThreadPoolExecutor
    steps = [tuple(int(x) for x in s.split(":")) for s in a.profile.split(",")]
    res = []
    acked = []
    rl = threading.Lock()
    t_start = time.time()

    def one():
        t0 = time.time()
        kind = "ok"
        try:
            st, r = jpost(a.url + "/orders", {"item": "latte"}, timeout=a.timeout)
            if st != 201:
                kind = "fail"
            else:
                with rl:
                    acked.append(r["id"])
                try:
                    st2, doc = jget(a.url + "/orders/" + r["id"], timeout=a.timeout)
                    if doc.get("status") != "CONFIRMED":
                        kind = "stale"
                except urlerror.HTTPError as e:
                    kind = "stale" if e.code == 404 else "fail"
        except Exception:
            kind = "fail"
        with rl:
            res.append((round(t0 - t_start, 2), kind, round((time.time() - t0) * 1000, 1)))

    pool = ThreadPoolExecutor(max_workers=a.workers)
    n = 0
    base = time.time()
    off = 0.0
    for dur, rps in steps:
        for i in range(dur * rps):
            tgt = base + off + i / float(rps)
            d = tgt - time.time()
            if d > 0:
                time.sleep(d)
            pool.submit(one)
            n += 1
        off += dur
    pool.shutdown(wait=True)
    res.sort()
    total = len(res)
    fails = [r for r in res if r[1] == "fail"]
    stale = [r for r in res if r[1] == "stale"]
    secs = {}
    for t, k, ms in res:
        s = secs.setdefault(int(t), [0, 0])
        s[0] += 1
        s[1] += 1 if k != "ok" else 0
    bad_secs = sorted(s for s, v in secs.items() if v[1])
    out = {"total": total, "failed": len(fails), "stale_reads": len(stale),
           "failed_pct": round(100.0 * len(fails) / total, 2) if total else 0.0,
           "first_bad_s": bad_secs[0] if bad_secs else None, "last_bad_s": bad_secs[-1] if bad_secs else None,
           "outage_window_s": (bad_secs[-1] - bad_secs[0] + 1) if bad_secs else 0,
           "timeline": {str(s): v for s, v in sorted(secs.items())}}
    if a.ids:
        with open(a.ids, "w", encoding="utf-8") as f:
            f.write(chr(10).join(acked) + chr(10))
    if a.out:
        with open(a.out, "w", encoding="utf-8") as f:
            json.dump(out, f, indent=1)
    print(json.dumps({k: v for k, v in out.items() if k != "timeline"}))


# ---------------------------------------------------------------- process helpers and stack
def pid_alive(pid):
    if os.name == "nt":
        import ctypes
        h = ctypes.windll.kernel32.OpenProcess(0x1000, False, pid)
        if not h:
            return False
        code = ctypes.c_ulong()
        ctypes.windll.kernel32.GetExitCodeProcess(h, ctypes.byref(code))
        ctypes.windll.kernel32.CloseHandle(h)
        return code.value == 259
    try:
        with open("/proc/%d/stat" % pid) as f:
            return f.read().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False


def pid_file(d, name):
    return os.path.join(d, "pids", name + ".pid")


def spawn(d, name, argv):
    """Start `python minicloud.py <argv>` detached; log to <d>/logs/<name>.log; record the pid."""
    os.makedirs(os.path.join(d, "pids"), exist_ok=True)
    os.makedirs(os.path.join(d, "logs"), exist_ok=True)
    if is_running(d, name):
        return
    logf = open(os.path.join(d, "logs", name + ".log"), "ab")
    kw = {}
    if os.name == "nt":
        kw["creationflags"] = 0x00000008 | 0x00000200  # DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP
    else:
        kw["start_new_session"] = True
    p = subprocess.Popen([sys.executable, os.path.abspath(__file__)] + [str(x) for x in argv],
                         stdin=subprocess.DEVNULL, stdout=logf, stderr=logf, **kw)
    with open(pid_file(d, name), "w") as f:
        f.write(str(p.pid))


def is_running(d, name):
    try:
        with open(pid_file(d, name)) as f:
            return pid_alive(int(f.read().strip()))
    except (OSError, ValueError):
        return False


def stop(d, name):
    try:
        with open(pid_file(d, name)) as f:
            pid = int(f.read().strip())
        if pid_alive(pid):
            os.kill(pid, signal.SIGTERM)
    except (OSError, ValueError):
        pass
    try:
        os.remove(pid_file(d, name))
    except OSError:
        pass


def wait_port(port, timeout=10.0):
    import socket
    end = time.time() + timeout
    while time.time() < end:
        try:
            socket.create_connection(("127.0.0.1", port), timeout=0.3).close()
            return True
        except OSError:
            time.sleep(0.15)
    return False


def cmd_stack(a):
    d = os.path.abspath(a.dir)
    sj = os.path.join(d, "stack.json")
    procs = []
    if os.path.exists(sj):
        with open(sj, encoding="utf-8") as f:
            procs = json.load(f)["procs"]
    by = {p["name"]: p for p in procs}
    if a.action == "up":
        for p in procs:
            spawn(d, p["name"], p["argv"])
        for p in procs:
            if "--port" in p["argv"]:
                port = int(p["argv"][p["argv"].index("--port") + 1])
                if not wait_port(port):
                    print("FAIL %s did not open port %d (see %s)" % (p["name"], port, os.path.join(d, "logs", p["name"] + ".log")))
                    sys.exit(1)
        print("stack up: %d processes" % len(procs))
    elif a.action == "down":
        pd = os.path.join(d, "pids")
        for f in (os.listdir(pd) if os.path.isdir(pd) else []):
            stop(d, f[:-4])
        print("stack down")
    elif a.action == "ps":
        pd = os.path.join(d, "pids")
        for f in sorted(os.listdir(pd) if os.path.isdir(pd) else []):
            print("%-14s %s" % (f[:-4], "running" if is_running(d, f[:-4]) else "stopped"))
    elif a.action == "kill":
        stop(d, a.name)
        print("killed", a.name)
    elif a.action == "start":
        spawn(d, a.name, by[a.name]["argv"])
        port = int(by[a.name]["argv"][by[a.name]["argv"].index("--port") + 1])
        print("started" if wait_port(port) else "FAILED", a.name)


# ---------------------------------------------------------------- main
def main(argv=None):
    ap = argparse.ArgumentParser(prog="minicloud")
    sp = ap.add_subparsers(dest="cmd", required=True)
    s = sp.add_parser("db"); s.add_argument("--port", type=int, required=True); s.add_argument("--role", default="primary")
    s.add_argument("--peer", default=None); s.add_argument("--lag", type=float, default=0.0); s.set_defaults(f=cmd_db)
    s = sp.add_parser("inventory"); s.add_argument("--port", type=int, required=True); s.add_argument("--latency-ms", type=float, default=5)
    s.set_defaults(f=cmd_inventory)
    s = sp.add_parser("api"); s.add_argument("--port", type=int, required=True); s.add_argument("--zone", default="A")
    s.add_argument("--cluster", required=True); s.add_argument("--log", default=None); s.add_argument("--flags", default=None)
    s.add_argument("--inventory", default=None); s.add_argument("--inventory-timeout", type=float, default=0.5)
    s.add_argument("--work-ms", type=float, default=10); s.add_argument("--capacity", type=int, default=4); s.set_defaults(f=cmd_api)
    s = sp.add_parser("lb"); s.add_argument("--port", type=int, required=True); s.add_argument("--config", required=True)
    s.add_argument("--timeout", type=float, default=3.0); s.set_defaults(f=cmd_lb)
    s = sp.add_parser("alerts"); s.add_argument("--rules", required=True); s.add_argument("--state", default=None); s.set_defaults(f=cmd_alerts)
    s = sp.add_parser("load"); s.add_argument("--url", required=True); s.add_argument("--profile", default="10:5")
    s.add_argument("--workers", type=int, default=48); s.add_argument("--timeout", type=float, default=4.0); s.add_argument("--out", default=None)
    s.add_argument("--ids", default=None); s.set_defaults(f=cmd_load)
    s = sp.add_parser("stack"); s.add_argument("action", choices=["up", "down", "ps", "kill", "start"]); s.add_argument("name", nargs="?")
    s.add_argument("--dir", required=True); s.set_defaults(f=cmd_stack)
    a = ap.parse_args(argv)
    a.f(a)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""brewapp.py: stand-in for Brewbase orders-api plus worker for C16-LAB15.
Places --orders orders with --concurrency parallel requests:
  orders-api part: take a connection from a pool, INSERT the order as PENDING.
  worker part:     PUT a receipt object to the object store, then CONFIRM the order in the database.
Settings come from config.env (KEY=VALUE per line), re-read on every run:
  DB_HOST DB_PORT DB_USER DB_PASSWORD DB_SSLMODE(disable|require) DB_POOL_SIZE FAIL_DB_POOL_SIZE(overrides DB_POOL_SIZE)
  STORE_URL STORE_KEY POOL_TIMEOUT_S
"""
import argparse, queue, socket, ssl, sys, threading, time, urllib.error, urllib.request

def load(path):
    cfg = {}
    for line in open(path):
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1); cfg[k.strip()] = v.strip()
    return cfg

def log(level, msg):
    print("%s level=%s %s" % (time.strftime("%H:%M:%S"), level, msg), flush=True)

class DbError(Exception):
    pass

def connect(cfg):
    host, port = cfg.get("DB_HOST", "127.0.0.1"), int(cfg.get("DB_PORT", "54320"))
    try:
        s = socket.create_connection((host, port), timeout=5)
    except socket.timeout:
        raise DbError("connect ETIMEDOUT %s:%d" % (host, port))
    except OSError as e:
        raise DbError("connect %s %s:%d" % ("ECONNREFUSED" if getattr(e, "winerror", 0) == 10061 or e.errno in (111, 10061) else str(e), host, port))
    if cfg.get("DB_SSLMODE", "disable") == "require":
        s.sendall(b"SSLREQUEST\n")
        if s.recv(2)[:1] != b"S":
            raise DbError("server does not support SSL, but SSL was required")
        ctx = ssl.create_default_context(); ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE   # "require" encrypts but does not verify
        s = ctx.wrap_socket(s, server_hostname=host)
    f = s.makefile("rwb")
    f.write(("STARTUP user=%s password=%s db=brewbase\n" % (cfg.get("DB_USER", "orders"), cfg.get("DB_PASSWORD", ""))).encode()); f.flush()
    r = f.readline().decode().strip()
    if r != "OK":
        raise DbError(r or "connection closed by server")
    return f

class Pool:
    def __init__(self, cfg, size, timeout):
        self.cfg, self.size, self.timeout = cfg, size, timeout
        self.idle, self.made, self.lock, self.waiting = [], 0, threading.Lock(), 0
        self.sem = threading.Semaphore(size)
    def get(self):
        with self.lock:
            self.waiting += 1
        ok = self.sem.acquire(timeout=self.timeout)
        with self.lock:
            self.waiting -= 1
            w = self.waiting
        if not ok:
            raise DbError("timeout exceeded when trying to connect (pool size %d)" % self.size)
        with self.lock:
            if self.idle:
                return self.idle.pop()
        try:
            return connect(self.cfg)
        except Exception:
            self.sem.release(); raise
    def put(self, c):
        with self.lock:
            self.idle.append(c)
        self.sem.release()

def query(pool, text):
    c = pool.get()
    try:
        c.write((text + "\n").encode()); c.flush()
        r = c.readline().decode().strip()
    except OSError as e:
        raise DbError(str(e))
    finally:
        pool.put(c)
    return r

def store_put(cfg, key, data):
    req = urllib.request.Request(cfg["STORE_URL"].rstrip("/") + "/" + key, data=data, method="PUT", headers={"X-Lab-Key": cfg.get("STORE_KEY", "")})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return r.status, ""
    except urllib.error.HTTPError as e:
        body = e.read().decode(errors="replace")
        code = body.split("<Code>")[1].split("</Code>")[0] if "<Code>" in body else ""
        return e.code, code

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default="config.env")
    ap.add_argument("--orders", type=int, default=50)
    ap.add_argument("--concurrency", type=int, default=50)
    a = ap.parse_args()
    cfg = load(a.config)
    size = int(cfg.get("FAIL_DB_POOL_SIZE") or cfg.get("DB_POOL_SIZE", "10"))
    pool = Pool(cfg, size, float(cfg.get("POOL_TIMEOUT_S", "2")))
    log("info", "orders-api starting: db=%s:%s sslmode=%s pool_size=%d store=%s" % (cfg.get("DB_HOST", "127.0.0.1"), cfg.get("DB_PORT", "54320"), cfg.get("DB_SSLMODE", "disable"), size, cfg.get("STORE_URL")))
    try:
        query(pool, "RESET")
    except (DbError, OSError) as e:
        log("error", "orders-api: database unavailable: %s" % e)
        print("RESULT placed=0 confirmed=0 pending=0 failed=%d" % a.orders); return 1
    placed, failed, errors = [], [], {}
    lock, sem = threading.Lock(), threading.Semaphore(a.concurrency)
    def place(n):
        with sem:
            try:
                query(pool, "INSERT order-%d" % n)
                with lock: placed.append(n)
            except (DbError, OSError) as e:
                with lock: failed.append(n); errors[str(e)] = errors.get(str(e), 0) + 1
    ts = [threading.Thread(target=place, args=(n,)) for n in range(1, a.orders + 1)]
    [t.start() for t in ts]; [t.join() for t in ts]
    for msg, c in errors.items():
        log("error", 'orders-api: %d orders failed: %s' % (c, msg))
    confirmed = pending = 0
    for n in sorted(placed):
        status, code = store_put(cfg, "receipts/order-%d.txt" % n, b"receipt for order-%d" % n)
        if status == 200:
            try:
                query(pool, "CONFIRM order-%d" % n); confirmed += 1
            except DbError as e:
                pending += 1; log("error", "worker: confirm order-%d failed: %s" % (n, e))
        else:
            pending += 1
            if pending <= 3:
                log("error", "worker: PUT receipts/order-%d.txt -> HTTP %d %s (order stays PENDING)" % (n, status, code))
    if pending > 3:
        log("error", "worker: ... %d orders stayed PENDING in total because the receipt upload was refused or failed" % pending)
    print("RESULT placed=%d confirmed=%d pending=%d failed=%d" % (len(placed), confirmed, pending, len(failed)))
    return 0 if confirmed == a.orders else 1

if __name__ == "__main__":
    sys.exit(main())

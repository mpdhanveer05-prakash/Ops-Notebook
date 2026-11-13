#!/usr/bin/env python3
"""Generate synthetic, deterministic Brewbase log samples (copied from C06 labs/_shared; C05 adds two modes).

Usage:
  python3 gen_brewbase_logs.py access N OUTFILE [SEED]   NGINX-style access log (combined + request time)
  python3 gen_brewbase_logs.py app N OUTFILE [SEED]      orders-api text log, key=value fields
  python3 gen_brewbase_logs.py orders N OUTFILE [SEED]   orders CSV: order_id,item,qty,status
  python3 gen_brewbase_logs.py access-messy N OUTFILE [SEED]  access log with about 1 malformed line in 1,000 (C05)
  python3 gen_brewbase_logs.py json N OUTFILE [SEED]     orders-api JSON lines with a few malformed lines (C05)

The same arguments always produce byte-identical output (fixed seed, no clock). All IPs are documentation
ranges (RFC 5737), all emails use example.com, all names are invented.
"""
import random
import sys
from datetime import datetime, timedelta, timezone

PATHS = [("/", 14), ("/menu", 18), ("/api/menu", 16), ("/api/orders", 12), ("/api/orders/{id}", 10),
         ("/api/inventory", 6), ("/static/app.js", 9), ("/static/style.css", 8), ("/login", 4),
         ("/healthz", 3)]
METHODS_FOR = {"/api/orders": [("GET", 3), ("POST", 2)], "/login": [("GET", 1), ("POST", 1)]}
AGENTS = [("Mozilla/5.0 (Windows NT 10.0; Win64; x64) Firefox/132.0", 30),
          ("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) Safari/605.1.15", 22),
          ("Mozilla/5.0 (Linux; Android 14) Chrome/130.0 Mobile", 25),
          ("curl/8.5.0", 6), ("BrewbaseMobile/3.2 (iOS 18.1)", 12), ("Go-http-client/1.1", 5)]
STATUS = [(200, 900), (201, 20), (304, 40), (404, 25), (499, 3), (500, 6), (502, 4), (503, 2)]
ITEMS = ["espresso", "flat-white", "cappuccino", "latte", "mocha", "cold-brew", "chai", "croissant"]
LEVELS = [("INFO", 90), ("WARN", 7), ("ERROR", 3)]


def pick(rng, pairs):
    return rng.choices([p[0] for p in pairs], weights=[p[1] for p in pairs])[0]


def ips(rng):
    pool = [f"203.0.113.{rng.randint(1, 254)}" for _ in range(60)] + \
           [f"198.51.100.{rng.randint(1, 254)}" for _ in range(40)]
    weights = [max(1, int(400 / (i + 1))) for i in range(len(pool))]   # a few heavy clients, a long tail
    return pool, weights


def access(n, out, rng):
    pool, w = ips(rng)
    start = datetime(2026, 11, 10, 0, 0, 0, tzinfo=timezone.utc)
    step = 86400 / n
    with open(out, "w", newline="\n", encoding="utf-8") as f:
        for i in range(n):
            t = start + timedelta(seconds=int(i * step))
            path = pick(rng, PATHS)
            method = pick(rng, METHODS_FOR.get(path, [("GET", 1)]))
            path = path.replace("{id}", str(rng.randint(1000, 9999)))
            hour = t.hour
            status = pick(rng, STATUS)
            if 13 <= hour < 14 and path.startswith("/api") and rng.random() < 0.15:
                status = 502                                            # a bad hour for the API
            size = 0 if status == 304 else rng.randint(180, 48000)
            rt = rng.lognormvariate(-3.0, 0.9)
            if path == "/api/inventory":
                rt *= 6                                                 # the slow endpoint
            ua = pick(rng, AGENTS)
            f.write(f'{rng.choices(pool, w)[0]} - - [{t.strftime("%d/%b/%Y:%H:%M:%S")} +0000] '
                    f'"{method} {path} HTTP/1.1" {status} {size} "-" "{ua}" {rt:.3f}\n')


def app(n, out, rng):
    start = datetime(2026, 11, 10, 8, 0, 0, tzinfo=timezone.utc)
    endpoints = [("GET /api/menu", 40, 35), ("GET /api/orders", 20, 80), ("POST /api/orders", 25, 160),
                 ("GET /api/inventory", 15, 420)]
    with open(out, "w", newline="\n", encoding="utf-8") as f:
        for i in range(n):
            t = start + timedelta(milliseconds=i * 1370 + rng.randint(0, 900))
            ep = rng.choices(endpoints, weights=[e[1] for e in endpoints])[0]
            method, path = ep[0].split()
            lat = max(2, int(rng.gauss(ep[2], ep[2] / 3)))
            if rng.random() < 0.04:
                lat *= 4
            level = pick(rng, LEVELS)
            status = 200 if level != "ERROR" else rng.choice([500, 503])
            if method == "POST" and status == 200:
                status = 201
            order = f"BB-{rng.randint(1, 999999):06d}"
            f.write(f'{t.strftime("%Y-%m-%dT%H:%M:%S")}.{t.microsecond // 1000:03d}Z {level} orders-api '
                    f'req={rng.getrandbits(32):08x} method={method} path={path} status={status} '
                    f'latency_ms={lat} order={order}\n')


def orders(n, out, rng):
    with open(out, "w", newline="\n", encoding="utf-8") as f:
        f.write("order_id,item,qty,status\n")
        for i in range(n):
            st = pick(rng, [("paid", 80), ("refunded", 5), ("cancelled", 6), ("pending", 9)])
            f.write(f"BB-{i + 1:06d},{rng.choice(ITEMS)},{rng.choice([1, 1, 1, 2, 2, 3])},{st}\n")


MALFORMED = ['203.0.113.9 - - [10/Nov/2026:03:14:15 +0000] "GET /api/menu HTTP/1.1" 200',   # truncated write
             '\x16\x03\x01 binary handshake sent to the plain-HTTP port',                       # TLS on port 80
             '198.51.100.77 - - [10/Nov/2026:11:00:00 +0000] "-" 400 0 "-" "-" 0.000',             # empty request
             '']                                                                                   # blank line


def access_messy(n, out, rng):
    """The access log from access(), with a malformed line inserted after every 997th line (C05)."""
    import os
    tmp = out + ".tmp"
    access(n, tmp, rng)
    with open(tmp, encoding="utf-8") as src, open(out, "w", newline="\n", encoding="utf-8") as f:
        for i, line in enumerate(src, 1):
            f.write(line)
            if i % 997 == 0:
                f.write(MALFORMED[(i // 997) % len(MALFORMED)] + "\n")
    os.remove(tmp)


def json_log(n, out, rng):
    """orders-api structured log: one JSON object per line, every 500th line cut off (C05)."""
    import json
    start = datetime(2026, 11, 10, 0, 0, 0, tzinfo=timezone.utc)
    endpoints = [("GET", "/api/menu", 40, 35), ("GET", "/api/orders", 20, 80), ("POST", "/api/orders", 25, 160),
                 ("GET", "/api/inventory", 15, 420)]
    step = 86400 / n
    with open(out, "w", newline="\n", encoding="utf-8") as f:
        for i in range(n):
            t = start + timedelta(seconds=i * step)
            method, path, _, base = rng.choices(endpoints, weights=[e[2] for e in endpoints])[0]
            level = pick(rng, LEVELS)
            if 13 <= t.hour < 14 and rng.random() < 0.2:
                level = "ERROR"                                         # the same bad hour as the access log
            status = {"ERROR": rng.choice([500, 502, 503]), "WARN": 200}.get(level, 201 if method == "POST" else 200)
            rec = {"ts": t.strftime("%Y-%m-%dT%H:%M:%S.") + f"{t.microsecond // 1000:03d}Z", "level": level,
                   "service": "orders-api", "msg": "request failed" if level == "ERROR" else "request",
                   "method": method, "path": path, "status": status,
                   "latency_ms": max(2, int(rng.gauss(base, base / 3))), "order": f"BB-{rng.randint(1, 999999):06d}"}
            line = json.dumps(rec, separators=(",", ":"))
            if i % 500 == 499:
                line = line[: len(line) // 2]                           # a line cut off mid-write
            f.write(line + "\n")


if __name__ == "__main__":
    if len(sys.argv) not in (4, 5) or sys.argv[1] not in ("access", "app", "orders", "access-messy", "json"):
        sys.exit(__doc__)
    kind, count, path = sys.argv[1], int(sys.argv[2]), sys.argv[3]
    r = random.Random(int(sys.argv[4]) if len(sys.argv) == 5 else 2026)
    {"access": access, "app": app, "orders": orders, "access-messy": access_messy, "json": json_log}[kind](count, path, r)

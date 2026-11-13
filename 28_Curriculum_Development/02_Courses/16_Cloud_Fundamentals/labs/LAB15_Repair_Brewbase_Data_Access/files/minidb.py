#!/usr/bin/env python3
"""minidb.py: a tiny stand-in for a PostgreSQL server for C16-LAB15 (it is NOT PostgreSQL).
It copies three behaviours that cause real incidents, with error text modelled on PostgreSQL's wording (real wording varies by version):
  1. TLS can be REQUIRED: a client that does not ask for TLS first is refused (like a pg_hba.conf "hostssl"-only rule).
  2. A connection limit: when --max-conn connections are open, new ones get "sorry, too many clients already".
  3. Authentication: wrong password -> "password authentication failed".
Protocol (one text line per message):
  client -> "SSLREQUEST"          server -> "S" and then a TLS handshake on the same socket (as PostgreSQL's SSLRequest works)
  client -> "STARTUP user=U password=P db=D"      server -> "OK" or "FATAL: ..."
  client -> "INSERT n" | "CONFIRM n" | "COUNT"    server -> "OK ..." (each INSERT takes --work-ms of simulated work)
"""
import argparse, os, socket, ssl, sys, threading, time

LOCK = threading.Lock()
ORDERS = {}
OPEN = 0

def log(msg):
    print(time.strftime("%H:%M:%S ") + msg, flush=True)

def serve(conn, addr, a, ctx):
    global OPEN
    f = None
    counted = False
    try:
        f = conn.makefile("rwb")
        line = f.readline().decode().strip()
        tls = False
        if line == "SSLREQUEST":
            f.write(b"S\n"); f.flush()
            f.close()
            conn = ctx.wrap_socket(conn, server_side=True)
            f = conn.makefile("rwb")
            tls = True
            line = f.readline().decode().strip()
        if not line.startswith("STARTUP"):
            f.write(b"FATAL: invalid startup message\n"); f.flush(); return
        kv = dict(p.split("=", 1) for p in line.split()[1:] if "=" in p)
        if a.require_tls and not tls:
            log('refused %s: no encryption' % addr[0])
            f.write(('FATAL: no pg_hba.conf entry for host "%s", user "%s", database "%s", no encryption\n' % (addr[0], kv.get("user"), kv.get("db"))).encode()); f.flush(); return
        if kv.get("password") != a.password or kv.get("user") != a.user:
            log('refused %s: bad password' % addr[0])
            f.write(('FATAL: password authentication failed for user "%s"\n' % kv.get("user")).encode()); f.flush(); return
        with LOCK:
            if OPEN >= a.max_conn:
                full = True
            else:
                OPEN += 1; counted = True; full = False
        if full:
            log('refused %s: too many clients (%d open)' % (addr[0], a.max_conn))
            f.write(b"FATAL: sorry, too many clients already\n"); f.flush(); return
        f.write(b"OK\n"); f.flush()
        for raw in f:
            cmd = raw.decode().strip().split()
            if not cmd:
                continue
            if cmd[0] == "INSERT":
                time.sleep(a.work_ms / 1000.0)
                with LOCK:
                    ORDERS[cmd[1]] = "PENDING"
                f.write(b"OK inserted\n")
            elif cmd[0] == "CONFIRM":
                with LOCK:
                    if cmd[1] in ORDERS:
                        ORDERS[cmd[1]] = "CONFIRMED"
                f.write(b"OK updated\n")
            elif cmd[0] == "COUNT":
                with LOCK:
                    c = sum(1 for v in ORDERS.values() if v == "CONFIRMED")
                    p = sum(1 for v in ORDERS.values() if v == "PENDING")
                f.write(("OK confirmed=%d pending=%d\n" % (c, p)).encode())
            elif cmd[0] == "RESET":
                with LOCK:
                    ORDERS.clear()
                f.write(b"OK reset\n")
            else:
                f.write(b"ERROR: unknown command\n")
            f.flush()
    except (OSError, ssl.SSLError):
        pass
    finally:
        if counted:
            with LOCK:
                OPEN -= 1
        try:
            if f:
                f.close()
            conn.close()
        except OSError:
            pass

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--port", type=int, default=54320)
    p.add_argument("--cert", required=True)
    p.add_argument("--key", required=True)
    p.add_argument("--require-tls", action="store_true")
    p.add_argument("--max-conn", type=int, default=20)
    p.add_argument("--work-ms", type=int, default=100)
    p.add_argument("--user", default="orders")
    p.add_argument("--password", default="lab-only-password")
    a = p.parse_args()
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(a.cert, a.key)
    s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(("127.0.0.1", a.port)); s.listen(128)
    log("minidb listening on 127.0.0.1:%d (require_tls=%s, max_conn=%d)" % (a.port, a.require_tls, a.max_conn))
    while True:
        c, addr = s.accept()
        threading.Thread(target=serve, args=(c, addr, a, ctx), daemon=True).start()

if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""orders_api.py: stand-in for the Brewbase orders-api database client (C16-LAB11).
Writes --count orders to the database stand-in and prints Node-style error codes on failure."""
import argparse, errno, socket, sys

CODES = {errno.ECONNREFUSED: "ECONNREFUSED", errno.ENETUNREACH: "ENETUNREACH",
         errno.EHOSTUNREACH: "EHOSTUNREACH", errno.ETIMEDOUT: "ETIMEDOUT"}

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--host", default="10.10.3.10")
    p.add_argument("--port", type=int, default=5432)
    p.add_argument("--count", type=int, default=5)
    p.add_argument("--timeout", type=float, default=3.0)
    a = p.parse_args()
    try:
        s = socket.create_connection((a.host, a.port), timeout=a.timeout)
    except socket.timeout:
        print("orders-api: error: connect ETIMEDOUT %s:%d" % (a.host, a.port)); return 1
    except OSError as e:
        print("orders-api: error: connect %s %s:%d" % (CODES.get(e.errno, e.strerror), a.host, a.port)); return 1
    f = s.makefile("rw")
    try:
        for i in range(1, a.count + 1):
            f.write("INSERT order-%d\n" % i); f.flush()
            if not f.readline().startswith("OK"):
                print("orders-api: error: unexpected reply"); return 1
    except socket.timeout:
        print("orders-api: error: read ETIMEDOUT"); return 1
    print("orders-api: wrote %d orders to %s:%d" % (a.count, a.host, a.port)); return 0

if __name__ == "__main__":
    sys.exit(main())

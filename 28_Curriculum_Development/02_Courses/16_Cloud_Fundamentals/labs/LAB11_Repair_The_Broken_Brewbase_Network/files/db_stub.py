#!/usr/bin/env python3
"""db_stub.py: a tiny stand-in for PostgreSQL used by C16-LAB11 (no real database needed).
Protocol: one text line per request. "INSERT <id>" is appended to the log and answered "OK <id>".
It only matters WHERE it listens (--bind) and on which port; that is the point of the lab."""
import argparse, socketserver, sys

class H(socketserver.StreamRequestHandler):
    def handle(self):
        for raw in self.rfile:
            line = raw.decode("utf-8", "replace").strip()
            if line.startswith("INSERT "):
                oid = line.split(None, 1)[1]
                with open(self.server.logfile, "a") as f:
                    f.write(oid + "\n")
                self.wfile.write(("OK %s\n" % oid).encode())
            else:
                self.wfile.write(b"ERR unknown command\n")

class S(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--bind", default="127.0.0.1")
    p.add_argument("--port", type=int, default=5432)
    p.add_argument("--log", required=True)
    a = p.parse_args()
    s = S((a.bind, a.port), H)
    s.logfile = a.log
    print("db_stub listening on %s:%d" % (a.bind, a.port), flush=True)
    s.serve_forever()

if __name__ == "__main__":
    sys.exit(main())

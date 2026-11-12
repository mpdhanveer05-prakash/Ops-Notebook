#!/usr/bin/env python3
"""release_server.py - local test server for C06-LAB08 release archives.

Usage: python3 release_server.py DIR PORT [--fail-first N] [--delay SECONDS] [--log FILE]

Serves the files in DIR at http://127.0.0.1:PORT/NAME.
--fail-first N   answer the first N requests with 503 Service Unavailable (to test retries)
--delay S        wait S seconds before answering each request (to test timeouts and interruptions)
--log FILE       append one line per request: "<status> <path>"
"""
import argparse
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

p = argparse.ArgumentParser()
p.add_argument("dir")
p.add_argument("port", type=int)
p.add_argument("--fail-first", type=int, default=0)
p.add_argument("--delay", type=float, default=0.0)
p.add_argument("--log", default="")
args = p.parse_args()
state = {"requests": 0}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        name = os.path.basename(self.path.split("?")[0])
        if not name:  # "/" is the readiness probe: answer at once, do not count or log it
            self.send(200, b"release server ready\n", log=False)
            return
        state["requests"] += 1
        if args.delay:
            time.sleep(args.delay)
        path = os.path.join(args.dir, name)
        if state["requests"] <= args.fail_first:
            self.send(503, b"temporarily unavailable\n")
        elif name and os.path.isfile(path):
            with open(path, "rb") as f:
                self.send(200, f.read(), "application/gzip")
        else:
            self.send(404, b"not found\n")

    def send(self, code, body, ctype="text/plain", log=True):
        if args.log and log:
            with open(args.log, "a", encoding="utf-8") as f:
                f.write(f"{code} {self.path}\n")
        try:
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def log_message(self, fmt, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", args.port), Handler).serve_forever()

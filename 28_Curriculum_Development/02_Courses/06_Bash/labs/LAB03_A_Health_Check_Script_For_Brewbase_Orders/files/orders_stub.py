#!/usr/bin/env python3
"""c06-lab03 orders stub: answers GET /healthz in the way the mode file says.

  STUB_PORT       TCP port on 127.0.0.1           (default 13080)
  STUB_MODE_FILE  file containing ok, slow or error (default /var/lib/c06-lab03/mode)

ok    -> 200 "ok" at once
slow  -> 200 "ok" after 3 seconds (longer than the 2-second health-check budget)
error -> 500 "database unavailable"
The mode is re-read on every request, so the harness can change behaviour without a restart.
"""
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MODE_FILE = os.environ.get("STUB_MODE_FILE", "/var/lib/c06-lab03/mode")


def mode():
    try:
        with open(MODE_FILE, encoding="utf-8") as f:
            return f.read().strip() or "ok"
    except OSError:
        return "ok"


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/healthz":
            self.reply(404, "not found\n")
            return
        m = mode()
        if m == "slow":
            time.sleep(3)
        if m == "error":
            self.reply(500, "database unavailable\n")
        else:
            self.reply(200, "ok\n")

    def reply(self, code, text):
        body = text.encode()
        try:
            self.send_response(code)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass  # the client gave up (curl --max-time); nothing to do

    def log_message(self, fmt, *args):
        print("c06-lab03-orders: " + fmt % args, flush=True)


if __name__ == "__main__":
    port = int(os.environ.get("STUB_PORT", "13080"))
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()

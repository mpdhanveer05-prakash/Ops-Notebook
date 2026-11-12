#!/usr/bin/env python3
"""Minimal brewbase-orders stand-in for C06 labs: GET /healthz answers {"status": "ok"}.
Port from ORDERS_PORT (default 3000), bound to 127.0.0.1. Standard library only."""
import http.server
import json
import os


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            body = json.dumps({"status": "ok", "service": "brewbase-orders", "version": "c06-stub-1"}).encode()
            self.send_response(200)
        else:
            body = b'{"error": "not found"}'
            self.send_response(404)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        print("orders-stub:", fmt % args, flush=True)


if __name__ == "__main__":
    port = int(os.environ.get("ORDERS_PORT", "3000"))
    http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()

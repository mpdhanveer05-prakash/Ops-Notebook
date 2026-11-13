#!/usr/bin/env python3
"""A MOCK instance metadata service for teaching the token flow (C16-LAB05).

It is NOT a cloud provider service. It listens on 127.0.0.1:8169 and behaves like the
AWS two-step flow: PUT /latest/api/token returns a token; GET /latest/meta-data/instance-id
needs that token in the header X-aws-ec2-metadata-token, otherwise it answers 401.
Usage: python3 mock_imds.py [port]
"""
import secrets
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

TOKENS = {}  # token -> expiry (epoch seconds)


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body=b""):
        self.send_response(code)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_PUT(self):
        if self.path != "/latest/api/token":
            return self._send(404)
        try:
            ttl = int(self.headers.get("X-aws-ec2-metadata-token-ttl-seconds", ""))
        except ValueError:
            return self._send(400, b"missing ttl header")
        token = secrets.token_urlsafe(24)
        TOKENS[token] = time.time() + min(ttl, 21600)
        self._send(200, token.encode())

    def do_GET(self):
        token = self.headers.get("X-aws-ec2-metadata-token", "")
        if TOKENS.get(token, 0) < time.time():
            return self._send(401, b"token required")
        if self.path == "/latest/meta-data/instance-id":
            return self._send(200, b"i-0mockmockmock0001")
        self._send(404)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8169
    HTTPServer(("127.0.0.1", port), Handler).serve_forever()

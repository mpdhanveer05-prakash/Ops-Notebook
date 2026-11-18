#!/usr/bin/env python3
"""Tiny Git smart-HTTP server for labs (clone, fetch and push). No authentication: lab use only.
Usage: gitserver.py ROOT_DIR [PORT]. Repositories are created on first use: http://host:PORT/<name>.git"""
import gzip
import os
import re
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 8080
NAME = re.compile(r"^/([A-Za-z0-9._-]+\.git)(/.*)$")


def pkt(s):
    return b"%04x" % (len(s) + 4) + s


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"

    def _repo(self):
        m = NAME.match(self.path.split("?")[0])
        if not m:
            self.send_error(404)
            return None, None
        path = os.path.join(ROOT, m.group(1))
        if not os.path.isdir(path):
            subprocess.run(["git", "init", "--bare", "-q", "-b", "main", path], check=True)
        return path, m.group(2)

    def _env(self):
        env = dict(os.environ)
        if self.headers.get("Git-Protocol"):
            env["GIT_PROTOCOL"] = self.headers["Git-Protocol"]
        return env

    def _send(self, ctype, body):
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Cache-Control", "no-cache")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path, rest = self._repo()
        if path is None:
            return
        q = self.path.split("?", 1)[1] if "?" in self.path else ""
        svc = {"service=git-upload-pack": "upload-pack", "service=git-receive-pack": "receive-pack"}.get(q)
        if rest != "/info/refs" or svc is None:
            return self.send_error(404)
        out = subprocess.run(["git", svc, "--stateless-rpc", "--advertise-refs", path],
                             capture_output=True, env=self._env(), check=True).stdout
        self._send(f"application/x-git-{svc}-advertisement",
                   pkt(b"# service=git-" + svc.encode() + b"\n") + b"0000" + out)

    def _body(self):
        if self.headers.get("Transfer-Encoding", "").lower() == "chunked":
            data = b""
            while True:
                size = int(self.rfile.readline().strip().split(b";")[0] or b"0", 16)
                if size == 0:
                    self.rfile.readline()
                    break
                data += self.rfile.read(size)
                self.rfile.readline()
        else:
            data = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        if self.headers.get("Content-Encoding") == "gzip":
            data = gzip.decompress(data)
        return data

    def do_POST(self):
        path, rest = self._repo()
        if path is None:
            return
        svc = {"/git-upload-pack": "upload-pack", "/git-receive-pack": "receive-pack"}.get(rest)
        if svc is None:
            return self.send_error(404)
        out = subprocess.run(["git", svc, "--stateless-rpc", path], input=self._body(),
                             capture_output=True, env=self._env()).stdout
        self._send(f"application/x-git-{svc}-result", out)

    def log_message(self, fmt, *args):
        sys.stderr.write("gitserver: " + fmt % args + "\n")


if __name__ == "__main__":
    os.makedirs(ROOT, exist_ok=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()

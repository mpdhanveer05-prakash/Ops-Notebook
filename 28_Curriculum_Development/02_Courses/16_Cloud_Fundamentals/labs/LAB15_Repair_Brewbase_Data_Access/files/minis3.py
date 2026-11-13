#!/usr/bin/env python3
"""minis3.py: a tiny stand-in for an object store with a bucket policy, for C16-LAB15 (it is NOT S3 and checks no real signatures).
  - Requests carry a key in the header X-Lab-Key; the key maps to a principal (worker, admin).
  - policy.json is re-read on every request; a request is allowed only if a rule matches principal, action (get/put) and key prefix.
    Default is deny. Denied requests return HTTP 403 with an S3-style XML error AccessDenied.
  - Presigned GET: /bucket/key?exp=EPOCH&sig=HEX where sig = HMAC-SHA256(secret, "GET /bucket/key EXP"). After EXP: 403 "Request has expired".
Usage: python3 minis3.py --port 9100 --policy policy.json
"""
import argparse, hashlib, hmac, json, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit, parse_qs

KEYS = {"worker-key-1": "worker", "admin-key-1": "admin"}
SECRET = b"lab-only-signing-secret"
DATA = {}
LOCK = threading.Lock()

def sign(path, exp):
    return hmac.new(SECRET, ("GET %s %s" % (path, exp)).encode(), hashlib.sha256).hexdigest()

def error(code, message):
    return ('<?xml version="1.0" encoding="UTF-8"?><Error><Code>%s</Code><Message>%s</Message></Error>' % (code, message)).encode()

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    policy_path = "policy.json"

    def log_message(self, fmt, *args):
        print(time.strftime("%H:%M:%S ") + fmt % args, flush=True)

    def reply(self, status, body=b"", ctype="application/xml"):
        self.send_response(status); self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body))); self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def allowed(self, principal, action, key):
        try:
            rules = json.load(open(self.policy_path))["rules"]
        except (OSError, ValueError, KeyError):
            return False
        return any(r.get("principal") == principal and action in r.get("actions", []) and key.startswith(r.get("prefix", "")) for r in rules)

    def handle_any(self):
        u = urlsplit(self.path); q = parse_qs(u.query)
        n = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(n) if n else b""
        parts = u.path.lstrip("/").split("/", 1)
        key = parts[1] if len(parts) > 1 else ""
        action = {"GET": "get", "PUT": "put", "HEAD": "get"}.get(self.command, "other")
        if "exp" in q and "sig" in q and self.command == "GET":
            exp = q["exp"][0]
            if not hmac.compare_digest(q["sig"][0], sign(u.path, exp)):
                return self.reply(403, error("SignatureDoesNotMatch", "The request signature does not match"))
            if time.time() > float(exp):
                return self.reply(403, error("AccessDenied", "Request has expired"))
            principal = "presigned"
            with LOCK:
                v = DATA.get(u.path)
            return self.reply(200, v, "application/octet-stream") if v is not None else self.reply(404, error("NoSuchKey", "The specified key does not exist"))
        principal = KEYS.get(self.headers.get("X-Lab-Key", ""))
        if principal is None:
            return self.reply(403, error("InvalidAccessKeyId", "The access key you provided does not exist"))
        if not self.allowed(principal, action, key):
            return self.reply(403, error("AccessDenied", "Access Denied: principal %s may not %s %s" % (principal, action, key)))
        if action == "put":
            with LOCK:
                DATA[u.path] = body
            return self.reply(200, b"", "text/plain")
        with LOCK:
            v = DATA.get(u.path)
        return self.reply(200, v, "application/octet-stream") if v is not None else self.reply(404, error("NoSuchKey", "The specified key does not exist"))

    do_GET = do_PUT = do_HEAD = handle_any

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--port", type=int, default=9100)
    p.add_argument("--policy", default="policy.json")
    a = p.parse_args()
    H.policy_path = a.policy
    print("minis3 listening on 127.0.0.1:%d policy=%s" % (a.port, a.policy), flush=True)
    ThreadingHTTPServer(("127.0.0.1", a.port), H).serve_forever()

if __name__ == "__main__":
    sys.exit(main())

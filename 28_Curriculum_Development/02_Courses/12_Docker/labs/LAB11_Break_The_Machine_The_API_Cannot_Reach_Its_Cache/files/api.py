"""Stand-in orders-api for C12-LAB11: /healthz always 200, /readyz needs the cache to answer PING."""
import json
import os
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CACHE_HOST = os.environ.get("CACHE_HOST", "cache")
CACHE_PORT = int(os.environ.get("CACHE_PORT", "6379"))


def cache_status():
    try:
        with socket.create_connection((CACHE_HOST, CACHE_PORT), timeout=2) as sock:
            sock.sendall(b"PING\r\n")
            reply = sock.recv(64)
        return (True, "PONG") if reply.startswith(b"+PONG") else (False, "unexpected reply " + repr(reply))
    except OSError as err:
        return False, f"cannot reach {CACHE_HOST}:{CACHE_PORT}: {err}"


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        print(json.dumps({"request": self.requestline, "status": args[1] if len(args) > 1 else "-"}), flush=True)

    def reply(self, status, payload):
        raw = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path == "/healthz":
            return self.reply(200, {"status": "ok"})
        if self.path == "/readyz":
            ok, detail = cache_status()
            print(json.dumps({"cache_check": ok, "detail": detail}), flush=True)
            return self.reply(200 if ok else 503, {"ready": ok, "cache": detail})
        return self.reply(404, {"error": "not found"})


if __name__ == "__main__":
    print("orders-api stand-in listening on 3000, cache at %s:%s" % (CACHE_HOST, CACHE_PORT), flush=True)
    ThreadingHTTPServer(("0.0.0.0", 3000), Handler).serve_forever()

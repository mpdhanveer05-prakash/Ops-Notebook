"""Minimal deployment-webhook receiver (stand-in for the C05-L14 receiver).

Accepts POST /hook with a JSON body, appends one line per event to events.jsonl,
and answers 200. GET /events returns the lines. Run:  python3 receiver.py [port] [file]
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

EVENTS_FILE = sys.argv[2] if len(sys.argv) > 2 else "events.jsonl"


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body=b"", ctype="text/plain"):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        if self.path != "/hook":
            return self._send(404)
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)
        try:
            event = json.loads(raw)
        except json.JSONDecodeError:
            return self._send(400, b"invalid JSON\n")
        with open(EVENTS_FILE, "a", encoding="utf-8") as fh:
            fh.write(json.dumps(event, sort_keys=True) + "\n")
        return self._send(200, b"ok\n")

    def do_GET(self):
        if self.path == "/events":
            try:
                with open(EVENTS_FILE, "rb") as fh:
                    return self._send(200, fh.read(), "application/x-ndjson")
            except FileNotFoundError:
                return self._send(200, b"")
        if self.path == "/healthz":
            return self._send(200, b"ok\n")
        return self._send(404)

    def log_message(self, fmt, *args):
        sys.stderr.write("webhook: " + fmt % args + "\n")


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 9000
    HTTPServer(("0.0.0.0", port), Handler).serve_forever()

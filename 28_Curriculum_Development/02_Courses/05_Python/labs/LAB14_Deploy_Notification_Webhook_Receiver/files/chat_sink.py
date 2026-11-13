#!/usr/bin/env python3
"""chat_sink.py - a local stand-in for a Slack/Teams/Discord-style incoming webhook (C05-LAB14; standard library only).

Usage: python3 chat_sink.py [--port 8142] [--fail-first N]

POST /hook        body {"text": "..."} -> 200 {"ok": true}; the message is stored
GET  /messages    -> {"messages": [{"text": ..., "received_at": ...}, ...]}
DELETE /messages  forget stored messages
--fail-first N    answer the first N posts with 503 (to practise retries); they are not stored
Listens on 127.0.0.1 only. There is no secret in the URL because nothing here is real.
"""
import argparse
import json
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOCK = threading.Lock()
MESSAGES = []
STATE = {"fail_first": 0}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        sys.stderr.write(f"sink {self.command} {self.path} -> {args[1] if len(args) > 1 else ''}\n")

    def send_json(self, status, payload):
        body = (json.dumps(payload) + "\n").encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length)
        if self.path != "/hook":
            return self.send_json(404, {"error": "use POST /hook"})
        with LOCK:
            if STATE["fail_first"] > 0:
                STATE["fail_first"] -= 1
                return self.send_json(503, {"error": "sink temporarily unavailable"})
        try:
            text = json.loads(raw)["text"]
        except (ValueError, KeyError, TypeError):
            return self.send_json(400, {"error": 'body must be JSON like {"text": "..."}'})
        with LOCK:
            MESSAGES.append({"text": text, "received_at": time.strftime("%H:%M:%S")})
        return self.send_json(200, {"ok": True})

    def do_GET(self):
        if self.path == "/messages":
            with LOCK:
                return self.send_json(200, {"messages": list(MESSAGES)})
        return self.send_json(200, {"status": "ok"}) if self.path == "/healthz" else self.send_json(404, {"error": "no route"})

    def do_DELETE(self):
        if self.path == "/messages":
            with LOCK:
                MESSAGES.clear()
            return self.send_json(200, {"ok": True})
        return self.send_json(404, {"error": "no route"})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8142)
    ap.add_argument("--fail-first", type=int, default=0)
    a = ap.parse_args()
    STATE["fail_first"] = a.fail_first
    httpd = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
    httpd.daemon_threads = True
    print(f"chat sink on http://127.0.0.1:{a.port}/hook", file=sys.stderr, flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

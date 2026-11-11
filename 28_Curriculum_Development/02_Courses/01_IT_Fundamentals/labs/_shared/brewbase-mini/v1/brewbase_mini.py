#!/usr/bin/env python3
"""brewbase-mini v1: a tiny taste of the Brewbase orders API (course C01, lessons L11, L12).
Python 3 standard library only. Orders live in memory and are lost when the server stops."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST = os.environ.get("BREWBASE_HOST", "0.0.0.0")    # which address to listen on
PORT = int(os.environ.get("BREWBASE_PORT", "8080"))  # which port to listen on

MENU = [
    {"id": 1, "name": "Espresso", "price_cents": 220},
    {"id": 2, "name": "Flat white", "price_cents": 310},
    {"id": 3, "name": "Chai latte", "price_cents": 340},
]
ORDERS = []


class Handler(BaseHTTPRequestHandler):
    def respond(self, status, body, headers=None):  # RESPOND: status line, headers, JSON body
        data = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):  # ROUTE: one branch per path
        if self.path == "/healthz":
            self.respond(200, {"status": "ok"})
        elif self.path == "/menu":
            self.respond(200, MENU)
        elif self.path == "/orders":
            self.respond(200, ORDERS)
        else:
            self.respond(404, {"error": "no such path", "path": self.path})

    def do_POST(self):
        if self.path in ("/healthz", "/menu"):
            return self.respond(405, {"error": "this path only accepts GET"}, {"Allow": "GET"})
        if self.path != "/orders":
            return self.respond(404, {"error": "no such path", "path": self.path})
        try:
            size = int(self.headers.get("Content-Length", 0))
            item_id = json.loads(self.rfile.read(size))["item_id"]
            item = next(i for i in MENU if i["id"] == item_id)
        except (ValueError, KeyError, TypeError, StopIteration):
            return self.respond(400, {"error": 'send JSON like {"item_id": 1} with an id from /menu'})
        order = {"id": len(ORDERS) + 1, "item": item["name"], "status": "PENDING"}
        ORDERS.append(order)
        self.respond(201, order)


if __name__ == "__main__":
    server = ThreadingHTTPServer((HOST, PORT), Handler)  # LISTEN: claim the address and port
    print(f"brewbase-mini listening on http://{HOST}:{PORT}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nbrewbase-mini stopped")

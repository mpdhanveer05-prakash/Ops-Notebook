#!/usr/bin/env python3
"""brewbase-mini v2 (course C01, lesson L18): v1 plus a SQLite database and checks for running as a service.
Python 3 standard library only. Settings come from environment variables (systemd reads them from
/etc/brewbase-mini/brewbase.env). Run with --init-db once to create the database and its sample menu."""
import html
import json
import os
import sqlite3
import sys
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST = os.environ.get("BREWBASE_HOST", "0.0.0.0")
PORT = int(os.environ.get("BREWBASE_PORT", "8080"))
DB = os.environ.get("BREWBASE_DB", "/var/lib/brewbase-mini/brewbase.db")

SCHEMA = """
CREATE TABLE IF NOT EXISTS menu_items (
  item_id     INTEGER PRIMARY KEY,
  name        TEXT    NOT NULL UNIQUE,
  category    TEXT    NOT NULL,
  price_cents INTEGER NOT NULL CHECK (price_cents > 0),
  available   TEXT    NOT NULL CHECK (available IN ('yes', 'no'))
);
CREATE TABLE IF NOT EXISTS orders (
  order_id   INTEGER PRIMARY KEY,
  item_id    INTEGER NOT NULL REFERENCES menu_items (item_id),
  quantity   INTEGER NOT NULL CHECK (quantity > 0),
  ordered_at TEXT    NOT NULL,
  status     TEXT    NOT NULL DEFAULT 'PENDING'
);
"""
SAMPLE_MENU = [
    (1, "Espresso", "coffee", 240, "yes"), (2, "Double espresso", "coffee", 300, "yes"),
    (3, "Americano", "coffee", 280, "yes"), (4, "Flat white", "coffee", 340, "yes"),
    (5, "Cappuccino", "coffee", 330, "yes"), (6, "Café au lait", "coffee", 320, "yes"),
    (11, "Masala chai", "tea", 310, "yes"), (16, "Almond croissant", "food", 290, "no"),
]


def run(sql, params=()):
    """Run one SQL statement on its own connection; return (rows, id of the last inserted row)."""
    # mode=rw: open an existing file for reading and writing, never silently create an empty one
    db = sqlite3.connect(f"file:{DB}?mode=rw", uri=True, timeout=5)
    try:
        with db:  # commits a change if the statement worked, rolls it back if not
            cur = db.execute(sql, params)
            return cur.fetchall(), cur.lastrowid
    finally:
        db.close()


def read_menu():
    rows, _ = run("SELECT item_id, name, price_cents FROM menu_items WHERE available = 'yes' ORDER BY item_id")
    return [{"id": i, "name": n, "price_cents": p} for i, n, p in rows]


def problems():
    """Return a list of reasons the service cannot work properly (empty list = healthy)."""
    found = []
    try:
        read_menu()
    except sqlite3.Error as err:
        found.append(f"cannot read database {DB}: {err}")
    probe = os.path.join(os.path.dirname(DB), ".write-probe")
    try:  # can we still write to the data folder? (a full disk fails here)
        with open(probe, "wb") as f:
            f.write(b"\0" * 4096)
            f.flush()
            os.fsync(f.fileno())
    except OSError as err:
        found.append(f"cannot write to {os.path.dirname(DB)}: {err.strerror or err}")
    finally:
        try:
            os.remove(probe)
        except OSError:
            pass
    return found


class Handler(BaseHTTPRequestHandler):
    server_version = "brewbase-mini/2"

    def respond(self, status, body, content_type="application/json"):
        data = body.encode("utf-8") if isinstance(body, str) else json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        try:
            if self.path == "/healthz":
                found = problems()
                self.respond(503 if found else 200,
                             {"status": "error", "problems": found} if found else {"status": "ok", "version": 2})
            elif self.path == "/menu":
                self.respond(200, read_menu())
            elif self.path == "/":
                rows = "".join(f"<tr><td>{html.escape(i['name'])}</td><td>{i['price_cents'] / 100:.2f}</td></tr>"
                               for i in read_menu())
                self.respond(200, "<!doctype html><meta charset=utf-8><title>Brewbase menu</title>"
                                  f"<h1>Brewbase menu</h1><table>{rows}</table>\n", "text/html; charset=utf-8")
            elif self.path == "/orders":
                rows, _ = run("SELECT o.order_id, m.name, o.status FROM orders o "
                              "JOIN menu_items m ON m.item_id = o.item_id ORDER BY o.order_id")
                self.respond(200, [{"id": i, "item": n, "status": s} for i, n, s in rows])
            else:
                self.respond(404, {"error": "no such path", "path": self.path})
        except sqlite3.Error as err:
            self.log_error("database error: %s", err)
            self.respond(500, {"error": "database error", "detail": str(err)})

    def do_POST(self):
        if self.path in ("/", "/healthz", "/menu"):
            return self.respond(405, {"error": "this path only accepts GET"})
        if self.path != "/orders":
            return self.respond(404, {"error": "no such path", "path": self.path})
        try:
            size = int(self.headers.get("Content-Length", 0))
            item_id = json.loads(self.rfile.read(size))["item_id"]
            item = next(i for i in read_menu() if i["id"] == item_id)
            _, order_id = run("INSERT INTO orders (item_id, quantity, ordered_at) VALUES (?, 1, ?)",
                              (item_id, datetime.now(timezone.utc).isoformat(timespec="seconds")))
            self.respond(201, {"id": order_id, "item": item["name"], "status": "PENDING"})
        except (ValueError, KeyError, TypeError, StopIteration):
            self.respond(400, {"error": 'send JSON like {"item_id": 1} with an id from /menu'})
        except sqlite3.Error as err:
            self.log_error("database error: %s", err)
            self.respond(500, {"error": "could not save the order", "detail": str(err)})


def init_db():
    os.makedirs(os.path.dirname(DB), exist_ok=True)
    db = sqlite3.connect(DB)
    with db:
        db.executescript(SCHEMA)
        db.executemany("INSERT OR IGNORE INTO menu_items VALUES (?, ?, ?, ?, ?)", SAMPLE_MENU)
    db.close()
    print(f"database ready: {DB}")


if __name__ == "__main__":
    if sys.argv[1:] == ["--init-db"]:
        init_db()
        sys.exit(0)
    found = problems()  # fail fast: refuse to start rather than serve errors
    if found:
        for problem in found:
            print(f"brewbase-mini: FATAL {problem}", file=sys.stderr, flush=True)
        sys.exit(1)
    server = ThreadingHTTPServer((HOST, PORT), Handler)
    print(f"brewbase-mini v2 listening on http://{HOST}:{PORT} (database {DB})", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nbrewbase-mini stopped")

#!/usr/bin/env python3
"""A tiny migration runner for the lab (SQLite, standard library only).

  migrate.py DB                      apply every pending expand-style migration
  migrate.py DB --upto N             apply pending migrations up to and including number N
  migrate.py DB --allow-contract     also apply files whose name contains "contract"
  migrate.py DB --status             show applied and pending migrations

Rules it enforces, the same ones real tools enforce in different words:
  * each migration is applied once, in order, and recorded with a checksum in schema_migrations;
  * an applied file that was edited afterwards is an error (never edit an applied migration);
  * contract migrations are refused unless you say so, because they are the ones that cannot be undone.
"""
import argparse
import hashlib
import os
import re
import sqlite3
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def files():
    out = []
    for name in sorted(os.listdir(os.path.join(HERE, "migrations"))):
        m = re.match(r"^(\d+)_.*\.sql$", name)
        if m:
            out.append((int(m.group(1)), name))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("db")
    ap.add_argument("--upto", type=int, default=10**9)
    ap.add_argument("--allow-contract", action="store_true")
    ap.add_argument("--status", action="store_true")
    a = ap.parse_args()
    con = sqlite3.connect(a.db)
    con.execute("CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY, name TEXT, checksum TEXT)")
    done = {v: c for v, c in con.execute("SELECT version, checksum FROM schema_migrations")}
    for num, name in files():
        text = open(os.path.join(HERE, "migrations", name), encoding="utf-8").read()
        digest = hashlib.sha256(text.encode()).hexdigest()[:12]
        if num in done:
            if done[num] != digest:
                print(f"ERROR {name} was edited after it was applied")
                return 1
            print(f"applied  {name}")
            continue
        if a.status or num > a.upto:
            print(f"pending  {name}")
            continue
        if "contract" in name and not a.allow_contract:
            print(f"REFUSED  {name} is a contract migration (use --allow-contract after the old version is gone)")
            return 2
        con.executescript(text)
        con.execute("INSERT INTO schema_migrations VALUES (?, ?, ?)", (num, name, digest))
        con.commit()
        print(f"applying {name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

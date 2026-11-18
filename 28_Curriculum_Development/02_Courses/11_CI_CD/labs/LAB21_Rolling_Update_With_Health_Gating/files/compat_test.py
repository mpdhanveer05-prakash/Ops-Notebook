#!/usr/bin/env python3
"""Does each application version still work against the database as it is NOW?  compat_test.py DB

OLD = the version in production today: reads and writes item_name only.
NEW = the version being released: writes BOTH columns (dual write) and reads the new one, falling back to the old.
FINAL = the version after that: writes and reads only the new column (safe only once the old column is gone).
Prints one line per version: PASS or FAIL, so a pipeline can gate on it.
"""
import sqlite3
import sys


def old_version(con):
    con.execute("INSERT INTO orders (item_name, qty) VALUES (?, ?)", ("old-app order", 1))
    return con.execute("SELECT item_name FROM orders ORDER BY id DESC LIMIT 1").fetchone()[0]


def new_version(con):
    con.execute("INSERT INTO orders (item_name, item, qty) VALUES (?, ?, ?)", ("new-app order", "new-app order", 1))
    return con.execute("SELECT COALESCE(item, item_name) FROM orders ORDER BY id DESC LIMIT 1").fetchone()[0]


def final_version(con):
    con.execute("INSERT INTO orders (item, qty) VALUES (?, ?)", ("final-app order", 1))
    return con.execute("SELECT item FROM orders ORDER BY id DESC LIMIT 1").fetchone()[0]


def main():
    con = sqlite3.connect(sys.argv[1])
    bad = 0
    for label, fn in (("old version", old_version), ("new version", new_version), ("final version", final_version)):
        try:
            con.execute("BEGIN")
            fn(con)
            print(f"PASS {label} works against this schema")
        except sqlite3.Error as exc:
            print(f"FAIL {label}: {exc}")
            bad += 1
        finally:
            con.rollback()          # leave the data as it was
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env bash
# C01-LAB14 check: compares ~/c01-lab14/brewbase.db and your answers/q1.sql ... q6.sql with the expected results.
# Prints PASS/FAIL lines and exits non-zero if anything fails.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
# Uses python3's built-in sqlite3 module, so it does not depend on how the sqlite3 shell formats output.
set -euo pipefail

WORK="$HOME/c01-lab14"

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $WORK ]]; then echo "FAIL $WORK still exists"; exit 1; fi
  echo "PASS $WORK has been removed"
  exit 0
fi

if [[ ! -f $WORK/brewbase.db ]]; then
  echo "FAIL $WORK/brewbase.db does not exist (create it with: sqlite3 brewbase.db)"
  exit 1
fi

python3 - "$WORK" <<'PY'
import os, sqlite3, sys

work = sys.argv[1]
fails = 0

def ok(msg):
    print("PASS " + msg)

def bad(msg):
    global fails
    fails += 1
    print("FAIL " + msg)

# Open read-only so the checker can never change your database.
con = sqlite3.connect("file:" + os.path.join(work, "brewbase.db") + "?mode=ro", uri=True)

def one(sql, *args):
    row = con.execute(sql, args).fetchone()
    return row[0] if row else None

tables = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
for t in ("menu_items", "orders"):
    (ok if t in tables else bad)(f"table {t} exists")
if not {"menu_items", "orders"} <= tables:
    print(f"\n{fails} check(s) failed.")
    sys.exit(1)

# ---------- keys and constraints ----------
def pk_columns(table):
    return [r[1] for r in con.execute(f"PRAGMA table_info({table})") if r[5] > 0]

(ok if pk_columns("menu_items") == ["item_id"] else bad)("menu_items has item_id as its primary key")
(ok if pk_columns("orders") == ["order_id"] else bad)("orders has order_id as its primary key")
fks = [(r[2], r[3], r[4]) for r in con.execute("PRAGMA foreign_key_list(orders)")]
(ok if ("menu_items", "item_id", "item_id") in fks else bad)(
    "orders.item_id is a foreign key referencing menu_items(item_id)")
schema = (one("SELECT sql FROM sqlite_master WHERE name = 'menu_items'") or "").upper()
(ok if "CHECK" in schema else bad)("menu_items has at least one CHECK constraint")

# ---------- data after loading and the create/update/delete steps ----------
n_menu = one("SELECT COUNT(*) FROM menu_items")
(ok if n_menu == 20 else bad)(f"menu_items has 20 rows (found {n_menu})")
(ok if one("SELECT name FROM menu_items WHERE item_id = 6") == "Café au lait" else bad)(
    "item 6 is 'Café au lait' with the accent intact (loaded from UTF-8 menu.csv)")
types = one("SELECT COUNT(*) FROM menu_items WHERE typeof(price_cents) <> 'integer' OR typeof(item_id) <> 'integer'")
(ok if types == 0 else bad)("item_id and price_cents are stored as integers")
row21 = con.execute("SELECT name, category, price_cents, available FROM menu_items WHERE item_id = 21").fetchone()
(ok if row21 == ("Oat flat white", "coffee", 360, "yes") else bad)(
    "INSERT: item 21 is ('Oat flat white', 'coffee', 360, 'yes')")
(ok if one("SELECT available FROM menu_items WHERE item_id = 15") == "yes" else bad)(
    "UPDATE: item 15 (Mango lassi) is available again")
(ok if one("SELECT COUNT(*) FROM menu_items WHERE item_id = 20") == 0 else bad)(
    "DELETE: item 20 (Crêpe with honey) has been removed")
n_orders = one("SELECT COUNT(*) FROM orders")
(ok if n_orders == 30 else bad)(f"orders has 30 rows, so the rolled-back DELETE left no trace (found {n_orders})")
(ok if one("SELECT SUM(quantity) FROM orders") == 43 else bad)("orders contains the 43 items sold in orders.csv")
orphans = one("SELECT COUNT(*) FROM orders WHERE item_id NOT IN (SELECT item_id FROM menu_items)")
(ok if orphans == 0 else bad)("every order points at an existing menu item")

idx_cols = []
for idx in con.execute("PRAGMA index_list(orders)"):
    idx_cols.append([r[2] for r in con.execute(f"PRAGMA index_info('{idx[1]}')")])
(ok if ["item_id"] in idx_cols else bad)("an index exists on orders(item_id)")

# ---------- the six business questions ----------
expected = {
    "q1": [("Espresso", 240), ("Americano", 280), ("Double espresso", 300), ("Café au lait", 320),
           ("Cappuccino", 330), ("Flat white", 340), ("Caffè latte", 350)],
    "q2": [(15,)],
    "q3": [("Flat white", 9)],
    "q4": [("2026-11-09", 4000), ("2026-11-10", 4960), ("2026-11-11", 4530)],
    "q5": [("Earl Grey",), ("Jalapeño cornbread",), ("Oat flat white",)],
    "q6": [("coffee", 9350), ("food", 2160), ("tea", 1310), ("other", 670)],
}
questions = {
    "q1": "available coffees costing 350 or less, cheapest first",
    "q2": "items sold on 2026-11-10",
    "q3": "the best-selling item",
    "q4": "revenue per day",
    "q5": "items never ordered",
    "q6": "revenue per category, highest first",
}

def norm(v):
    # 15 and 15.0 count as the same answer
    if isinstance(v, float) and v.is_integer():
        return int(v)
    return v

for q, want in expected.items():
    path = os.path.join(work, "answers", q + ".sql")
    if not os.path.isfile(path):
        bad(f"{q} ({questions[q]}): answers/{q}.sql is missing")
        continue
    lines = [l for l in open(path, encoding="utf-8").read().splitlines()
             if not l.lstrip().startswith(".") and not l.lstrip().startswith("--")]
    sql = "\n".join(lines).strip().rstrip(";")
    try:
        got = [tuple(norm(v) for v in r) for r in con.execute(sql).fetchall()]
    except sqlite3.Error as e:
        bad(f"{q} ({questions[q]}): the query fails: {e}")
        continue
    if got == want:
        ok(f"{q} ({questions[q]}) returns the expected result")
    elif sorted(map(repr, got)) == sorted(map(repr, want)):
        bad(f"{q} ({questions[q]}): right rows, wrong order (check ORDER BY)")
    elif got and len(got[0]) != len(want[0]):
        bad(f"{q} ({questions[q]}): returns {len(got[0])} column(s), expected {len(want[0])}")
    else:
        bad(f"{q} ({questions[q]}): got {got[:5]}{' ...' if len(got) > 5 else ''}")

print()
print("All checks passed." if fails == 0 else f"{fails} check(s) failed.")
sys.exit(1 if fails else 0)
PY

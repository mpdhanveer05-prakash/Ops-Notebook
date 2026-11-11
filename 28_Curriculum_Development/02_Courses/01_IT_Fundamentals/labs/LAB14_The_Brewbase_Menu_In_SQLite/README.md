# C01-LAB14 The Brewbase menu in SQLite

> Lesson: [C01-L14 Relational databases and your first SQL](../../lessons/L14_Relational_Databases_And_Your_First_SQL.md) · Tier: `local-vm` · Cost: free · About 50 minutes · Status: draft (not yet run on a VM or in CI)

## Objective

Turn the Brewbase menu and a few days of orders into a relational database, then use SQL to change it safely and answer six business questions. A checker script compares your database and your query results with the expected answers.

## Environment and cost

Your Ubuntu 24.04 Desktop VM from C01-L05, with internet access the first time (to install `sqlite3`). Free.

## Prerequisites

- Lesson C01-L14, especially sections 4.3-4.8 and the demonstration in section 7.
- Ideally C01-LAB13 completed: its repaired `menu.csv` is the data you load here. A clean copy is provided, so you can do this lab even if you skipped LAB13.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| sqlite3 (command-line shell) | 3.45.1 (Ubuntu 24.04 package `sqlite3`) | Installed by `setup.sh` with `sudo apt-get install sqlite3` if missing |
| python3 | 3.12 (preinstalled) | Used only by `check.sh`, through its built-in `sqlite3` module |

## What you will build

```text
~/c01-lab14/
├── menu.csv        provided: 20 menu items (UTF-8, LF), the result of C01-LAB13
├── orders.csv      provided: 30 orders from 2026-11-09 to 2026-11-11
├── brewbase.db     you create: tables menu_items and orders (see diagram C01-D11 in the lesson)
└── answers/
    ├── q1.sql ... q6.sql   you write: one SELECT per business question
```

`orders.csv` columns: `order_id,item_id,quantity,ordered_at` (time as `YYYY-MM-DD hh:mm:ss`). Each order is for one menu item in some quantity.

## Steps

### Step 0: setup

Copy this lab folder into your VM (for example inside the downloaded course repository), open a terminal in it and run:

```bash
bash setup.sh
```

```text
sqlite3 version: 3.45.1
Lab files are ready in /home/learner/c01-lab14:
total 8
drwxrwxr-x 2 learner learner 4096 Nov 12 10:00 answers
-rw-rw-r-- 1 learner learner  632 Nov 12 10:00 menu.csv
-rw-rw-r-- 1 learner learner  849 Nov 12 10:00 orders.csv
```

If `sqlite3` is missing you are first asked for your password and see `apt` installing it. Names, dates and the `total` line will differ. If you completed C01-LAB13, `cmp ~/c01-lab13/menu.csv ~/c01-lab14/menu.csv` prints nothing when your file is identical to the provided one.

**Why:** setup installs the tool and gives you a known starting point. Running it again deletes `brewbase.db` so you can start over; it keeps your `answers/`.

### Step 1: open the database

```bash
cd ~/c01-lab14
sqlite3 brewbase.db
```

At the `sqlite>` prompt:

```text
sqlite> .headers on
sqlite> .mode list
sqlite> PRAGMA foreign_keys = ON;
```

**Why:** headers label the columns; foreign keys are off by default in SQLite and must be switched on in every session. If you leave the shell and come back, repeat these three lines.

### Step 2: create the tables

Type or paste exactly:

```sql
CREATE TABLE menu_items (
  item_id     INTEGER PRIMARY KEY,
  name        TEXT    NOT NULL UNIQUE,
  category    TEXT    NOT NULL,
  price_cents INTEGER NOT NULL CHECK (price_cents > 0),
  available   TEXT    NOT NULL CHECK (available IN ('yes', 'no'))
);

CREATE TABLE orders (
  order_id   INTEGER PRIMARY KEY,
  item_id    INTEGER NOT NULL REFERENCES menu_items (item_id),
  quantity   INTEGER NOT NULL CHECK (quantity > 0),
  ordered_at TEXT    NOT NULL
);
```

No output means success. Check with `.tables`:

```text
menu_items  orders
```

**Why:** the primary keys identify rows, the foreign key links each order to a real menu item, and the CHECK constraints stop impossible values. Compare with diagram C01-D11 in the lesson.

### Step 3: load the CSV files

```text
sqlite> .import --csv --skip 1 menu.csv menu_items
sqlite> .import --csv --skip 1 orders.csv orders
```

Then check:

```sql
SELECT COUNT(*) FROM menu_items;
SELECT COUNT(*) FROM orders;
SELECT * FROM menu_items WHERE item_id = 6;
```

```text
COUNT(*)
20
COUNT(*)
30
item_id|name|category|price_cents|available
6|Café au lait|coffee|320|yes
```

**Why:** `.import` is a shell command (no semicolon). `--csv` reads CSV rules; `--skip 1` skips the header line, because the tables already exist. The menu must be loaded first: every order's `item_id` must already exist in `menu_items`, and the foreign key checks that during the import. `Café` displays correctly because `menu.csv` is UTF-8.

### Step 4: create, update, delete

The shop adds a drink, the mango season returns, and the crêpe is discontinued:

```sql
INSERT INTO menu_items (item_id, name, category, price_cents, available)
VALUES (21, 'Oat flat white', 'coffee', 360, 'yes');

SELECT item_id, name, available FROM menu_items WHERE item_id = 15;
UPDATE menu_items SET available = 'yes' WHERE item_id = 15;
SELECT changes();

SELECT item_id, name FROM menu_items WHERE item_id = 20;
DELETE FROM menu_items WHERE item_id = 20;
SELECT changes();
SELECT COUNT(*) FROM menu_items;
```

```text
item_id|name|available
15|Mango lassi|no
changes()
1
item_id|name
20|Crêpe with honey
changes()
1
COUNT(*)
20
```

**Why:** each change is preceded by a `SELECT` with the same `WHERE` and followed by `changes()`, so you know exactly which row changed. The menu has 20 items again (one added, one removed).

### Step 5: watch a constraint protect the data

```sql
DELETE FROM menu_items WHERE item_id = 4;
```

The shell refuses with `FOREIGN KEY constraint failed` (shown with a prefix such as `Runtime error:` and the code `(19)`). Item 4, Flat white, has orders pointing at it. Nothing was deleted.

### Step 6: a transaction that leaves no trace

```sql
BEGIN;
DELETE FROM orders;
SELECT COUNT(*) FROM orders;
ROLLBACK;
SELECT COUNT(*) FROM orders;
```

```text
COUNT(*)
0
COUNT(*)
30
```

**Why:** inside the transaction every order was gone; `ROLLBACK` undid the whole transaction (atomicity). The checker verifies that all 30 orders are still there.

### Step 7: add an index

First see how SQLite would find Flat white orders now:

```sql
EXPLAIN QUERY PLAN SELECT * FROM orders WHERE item_id = 4;
```

```text
QUERY PLAN
`--SCAN orders
```

Create the index and ask again:

```sql
CREATE INDEX idx_orders_item_id ON orders (item_id);
EXPLAIN QUERY PLAN SELECT * FROM orders WHERE item_id = 4;
```

```text
QUERY PLAN
`--SEARCH orders USING INDEX idx_orders_item_id (item_id=?)
```

**Why:** with 30 rows the speed difference is invisible, but the plan shows the change from reading every row (`SCAN`) to jumping to the matching rows (`SEARCH ... USING INDEX`). Foreign-key columns used in joins are typical index candidates.

### Step 8: answer six business questions

Write each answer as **one** `SELECT` statement in its own file, `~/c01-lab14/answers/q1.sql` to `q6.sql`, using Text Editor (or `nano`). Return exactly the columns asked for, in that order, and sort as asked. Test each file from a second terminal (or after `.quit`):

```bash
cd ~/c01-lab14
sqlite3 -header brewbase.db < answers/q1.sql
```

| File | Question | Columns, in order | Sort |
|---|---|---|---|
| q1.sql | Which **available coffees** cost **350 cents or less**? | `name`, `price_cents` | cheapest first |
| q2.sql | How many items (sum of `quantity`) were sold on **2026-11-10**? | one number | - |
| q3.sql | What is the **best-selling item** by total quantity? | `name`, total quantity | only the top row |
| q4.sql | What was the **revenue per day** (quantity × current menu price)? | day as `YYYY-MM-DD`, revenue in cents | by day, earliest first |
| q5.sql | Which menu items have **never been ordered**? | `name` | alphabetical |
| q6.sql | What is the **revenue per category**? | `category`, revenue in cents | highest revenue first |

Example of the expected shape for q1 (the full answer has seven rows):

```text
name|price_cents
Espresso|240
Americano|280
...
```

Hints: `date(ordered_at)` extracts the day (lesson section 7.5); q3, q4 and q6 need an `INNER JOIN` on `item_id`; q5 needs `NOT IN (SELECT item_id FROM orders)` or a `LEFT JOIN`. Revenue uses today's menu prices, a simplification: real order systems store the price paid with each order.

## Validation

From the lab folder:

```bash
bash check.sh
```

The script opens `~/c01-lab14/brewbase.db` **read-only** and prints one `PASS` or `FAIL` line for each check, ending with `All checks passed.` and exit code 0 when everything is right. It checks:

- both tables exist with `item_id` and `order_id` as primary keys and the foreign key from `orders.item_id` to `menu_items.item_id`, plus at least one CHECK constraint;
- 20 menu items with integer IDs and prices and the accented names intact; item 21 inserted, item 15 available, item 20 deleted;
- all 30 orders (43 items) still present, none pointing at a missing item;
- an index on `orders(item_id)`;
- each of your six queries returns exactly the expected rows in the expected order (column names do not matter; comment lines starting with `--` and dot-commands in your files are ignored).

A `FAIL` line says what differs, for example `right rows, wrong order (check ORDER BY)`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `.import` prints `INSERT failed: datatype mismatch` for line 1 | `--skip 1` missing, so the header row was inserted | Re-run setup (resets the database) and repeat with `--skip 1` |
| `.import` of orders prints `FOREIGN KEY constraint failed` | `orders.csv` imported before `menu.csv` | Import the menu first; re-run setup to start clean |
| `UNIQUE constraint failed` during import | You imported the same file twice | Re-run setup and import each file once |
| `Error: unknown option: --skip` or similar | Very old sqlite3 shell | Check `sqlite3 --version` shows 3.32 or later (Ubuntu 24.04 has 3.45) |
| Check says item 20 still exists | The DELETE ran without foreign keys? No: it ran in a different database file | Make sure you opened `~/c01-lab14/brewbase.db` |
| Check says orders has 0 rows | You typed `COMMIT` instead of `ROLLBACK` in step 6 | Re-run setup and repeat steps 1-7 |
| Query result has right rows, wrong order | Missing or wrong `ORDER BY` | Sort exactly as the table asks (`DESC` for highest first) |
| `the query fails: You can only execute one statement at a time` | More than one statement in a query file | Keep one `SELECT` per file |
| `database is locked` when running check | Your `sqlite3` session has an open transaction | `COMMIT;` or `ROLLBACK;` in that session, or `.quit` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
Removed /home/learner/c01-lab14
PASS /home/learner/c01-lab14 has been removed
```

The `sqlite3` package stays installed (C01-L18 uses it again). Remove it with `sudo apt remove sqlite3` if you want. Keep a copy of your `answers/` folder for your notes first.

## Stretch goals

- Rewrite q5 with a `LEFT JOIN ... WHERE o.order_id IS NULL` and confirm the checker still passes.
- Add `HAVING SUM(o.quantity) >= 3` to the per-item quantity query from the lesson's knowledge check and explain why this condition cannot go in `WHERE`.
- Try `.mode box` and `.mode csv` in the shell and compare the output of q6; export q6 to a file with `.once q6.csv` followed by the query.
- Design (on paper) the extra `order_lines` table Brewbase would need so one order can contain several items, with its primary and foreign keys.

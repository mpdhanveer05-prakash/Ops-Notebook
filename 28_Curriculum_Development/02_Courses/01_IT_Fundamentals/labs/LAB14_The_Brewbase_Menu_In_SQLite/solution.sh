#!/usr/bin/env bash
# C01-LAB14 reference solution: the SQL a learner would type, run through the sqlite3 shell.
set -euo pipefail

WORK="$HOME/c01-lab14"
cd "$WORK"
rm -f brewbase.db

sqlite3 -bail brewbase.db <<'SQL'
PRAGMA foreign_keys = ON;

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

.import --csv --skip 1 menu.csv menu_items
.import --csv --skip 1 orders.csv orders

-- Step 4: create, update, delete
INSERT INTO menu_items (item_id, name, category, price_cents, available)
VALUES (21, 'Oat flat white', 'coffee', 360, 'yes');
UPDATE menu_items SET available = 'yes' WHERE item_id = 15;
DELETE FROM menu_items WHERE item_id = 20;

-- Step 6: a transaction that is rolled back leaves no trace
BEGIN;
DELETE FROM orders;
ROLLBACK;

-- Step 7: an index for looking up orders by item
CREATE INDEX idx_orders_item_id ON orders (item_id);
SQL

mkdir -p answers
cat > answers/q1.sql <<'SQL'
SELECT name, price_cents
FROM menu_items
WHERE category = 'coffee' AND available = 'yes' AND price_cents <= 350
ORDER BY price_cents;
SQL

cat > answers/q2.sql <<'SQL'
SELECT SUM(quantity) AS items_sold
FROM orders
WHERE date(ordered_at) = '2026-11-10';
SQL

cat > answers/q3.sql <<'SQL'
SELECT m.name, SUM(o.quantity) AS total_sold
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id
GROUP BY m.item_id, m.name
ORDER BY total_sold DESC
LIMIT 1;
SQL

cat > answers/q4.sql <<'SQL'
SELECT date(o.ordered_at) AS day, SUM(o.quantity * m.price_cents) AS revenue_cents
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id
GROUP BY day
ORDER BY day;
SQL

cat > answers/q5.sql <<'SQL'
SELECT name
FROM menu_items
WHERE item_id NOT IN (SELECT item_id FROM orders)
ORDER BY name;
SQL

cat > answers/q6.sql <<'SQL'
SELECT m.category, SUM(o.quantity * m.price_cents) AS revenue_cents
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id
GROUP BY m.category
ORDER BY revenue_cents DESC;
SQL

echo "Solution applied in $WORK"

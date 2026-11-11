# C01-L14 Practical assignment: reference solution

Open only after you have a complete answer of your own. Results were produced by running this file against a copy of the finished C01-LAB14 database.

## report.sql

```sql
.headers on
PRAGMA foreign_keys = ON;

-- 1. Busiest hours (orders per hour of day, busiest first, ties by hour)
SELECT strftime('%H', ordered_at) AS hour, COUNT(*) AS orders
FROM orders
GROUP BY hour
ORDER BY orders DESC, hour;

-- 2. Food revenue in currency units, highest first
SELECT m.name, printf('%.2f', SUM(o.quantity * m.price_cents) / 100.0) AS revenue
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id
WHERE m.category = 'food'
GROUP BY m.item_id, m.name
ORDER BY SUM(o.quantity * m.price_cents) DESC;

-- 3. Best day by revenue
SELECT date(o.ordered_at) AS day, SUM(o.quantity * m.price_cents) AS revenue_cents
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id
GROUP BY day
ORDER BY revenue_cents DESC
LIMIT 1;

-- 4. Atomic price change and new order, then that day's revenue
BEGIN;
UPDATE menu_items SET price_cents = 350 WHERE item_id = 4;
INSERT INTO orders (order_id, item_id, quantity, ordered_at) VALUES (31, 4, 2, '2026-11-12 08:00:00');
COMMIT;

SELECT date(o.ordered_at) AS day, SUM(o.quantity * m.price_cents) AS revenue_cents
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id
WHERE date(o.ordered_at) = '2026-11-12'
GROUP BY day;

-- 5. Safe correction: check first, change one row, confirm the count
SELECT order_id, item_id, quantity FROM orders WHERE order_id = 31;
BEGIN;
UPDATE orders SET quantity = 1 WHERE order_id = 31;
SELECT changes();
COMMIT;
SELECT order_id, item_id, quantity FROM orders WHERE order_id = 31;
```

## Expected output

```text
hour|orders
08|10
07|5
09|5
10|3
11|2
12|1
13|1
14|1
15|1
16|1
name|revenue
Croissant|11.00
Pain au chocolat|7.80
Banana bread|2.80
day|revenue_cents
2026-11-10|4960
day|revenue_cents
2026-11-12|700
order_id|item_id|quantity
31|4|2
changes()
1
order_id|item_id|quantity
31|4|1
```

Step 4: 2 Flat whites at the new price of 350 cents = 700 cents. After the correction in step 5 the revenue for that day would be 350.

## 6. When to move to a database server (example)

> Brewbase should move from SQLite to a database server such as PostgreSQL as soon as more than one machine must read and write the same data at the same time, for example the website, the tills and the order worker all handling live orders, because SQLite is a file opened by one application and allows only one writer at a time. A server also gives us database user accounts with limited permissions, network encryption, replication and online backups, which a single file shared on a network drive cannot provide safely.

## Marking notes

- Results 1-3 must match exactly, including row order. In 1, `07` must come before `09` (equal counts, tie broken by hour). In 2, sorting by the formatted text instead of the number gives `7.80` before `11.00`: mark as incorrect.
- Step 4 must use `BEGIN`/`COMMIT` around both changes. Without the transaction the result is the same here, but the requirement is atomicity.
- Step 5 may check with a `SELECT` before, `changes()` after, or both.
- Accept any valid second reason in 6: single writer, no network access protocol, no user accounts, file locking over network shares, no replication or high availability, backup of a live shared file.

# C01-L14 Knowledge check: answers

Results quoted below are from the finished C01-LAB14 database (after its insert, update and delete steps).

1. **c) `item_id`.** A primary key must be unique and stable. Names can change (and the shop might rename "Flat white"), prices and categories repeat across items. A meaningless number that never changes is the safest identifier.

2. **It keeps every order pointing at a real menu item (referential integrity).** With foreign keys switched on (`PRAGMA foreign_keys = ON;` in SQLite) the database refuses, for example: inserting an order with `item_id` 99 when there is no item 99; deleting menu item 4 (Flat white) while orders still refer to it; changing an order's `item_id` to a value that does not exist.

3. One correct query:

   ```sql
   SELECT name, price_cents FROM menu_items
   WHERE category = 'tea'
   ORDER BY price_cents DESC;
   ```

   On the lab database: `Matcha latte|380`, `Masala chai|310`, `Earl Grey|250`.

4. One correct query:

   ```sql
   SELECT category, COUNT(*) AS available_items
   FROM menu_items
   WHERE available = 'yes'
   GROUP BY category
   ORDER BY category;
   ```

   On the lab database: coffee 11, food 3, other 2, tea 3. The `WHERE` removes unavailable items *before* grouping; `GROUP BY` then counts per category.

5. One correct query:

   ```sql
   SELECT m.name, SUM(o.quantity) AS total_sold
   FROM orders AS o
   INNER JOIN menu_items AS m ON o.item_id = m.item_id
   GROUP BY m.item_id, m.name
   ORDER BY total_sold DESC;
   ```

   The first rows on the lab database are `Flat white|9`, `Croissant|5`, `Cappuccino|4`. Several items share lower totals, so add a second sort column (`ORDER BY total_sold DESC, m.name`) if you need a fully predictable order.

6. **b)** An inner join returns only pairs where the join condition matches. Option a) describes a `LEFT JOIN` from `menu_items`.

7. **All 30 orders are still there.** Inside the transaction the delete was visible to that session, but it was never committed. `ROLLBACK` discarded it. This is **atomicity**: the transaction's changes happen completely or not at all; a rolled-back transaction leaves no trace. (Other sessions never saw the empty table either: isolation.)

8. **Durability means a committed change survives crashes and power cuts.** Memory (RAM) loses its contents when power goes off (C01-L01), so a database must write the change, or a journal record of it, to persistent storage and make sure it has really reached the disk before it reports "committed". Otherwise an order the customer was told was saved could vanish in a crash.

9. **Create an index on the filtered column:** `CREATE INDEX idx_orders_customer_id ON orders (customer_id);`. Afterwards `EXPLAIN QUERY PLAN` shows `SEARCH orders USING INDEX idx_orders_customer_id (customer_id=?)` instead of `SCAN orders`, and the query reads only the matching rows. Costs: extra disk space for the index, slightly slower inserts, updates and deletes (each also updates the index), and time to build it on 30 million rows.

10. **Any two:** SQLite allows only one writer at a time, so 50 tills writing orders all day would constantly wait for each other; SQLite is designed for an application opening a local file, and file locking over network drives is unreliable, which risks corrupting the database; there are no database user accounts or network permissions, only file permissions; there is no built-in replication or failover, so one file on one share is a single point of failure; backups of a live shared file are awkward. A database server such as PostgreSQL (C01-L15) is built for many concurrent clients over the network.

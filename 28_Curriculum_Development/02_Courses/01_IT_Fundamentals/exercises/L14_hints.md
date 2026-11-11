# C01-L14 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: running a file of SQL</summary>

Put `.headers on` as the first line of `report.sql` so each result has column names. Run the whole file with `sqlite3 copy.db < report.sql` on a *fresh* copy each time (`cp brewbase.db copy.db` first), because steps 4 and 5 change data and order 31 can only be inserted once.
</details>

<details><summary>Hint 2: busiest hours</summary>

`strftime('%H', ordered_at)` gives `07`, `08` and so on. Group by that value, count rows with `COUNT(*)`, and sort by two things: the count (largest first) and then the hour (`ORDER BY orders DESC, hour`).
</details>

<details><summary>Hint 3: money with two decimals</summary>

Add up in cents first with `SUM(o.quantity * m.price_cents)`. Only for display, divide by `100.0` (not `100`, which would be integer division) and format with `printf('%.2f', ...)`. Sort by the number, not by the formatted text: as text, `"7.80"` sorts after `"11.00"`.
</details>

<details><summary>Hint 4: best day</summary>

It is the revenue-per-day query from the lab, sorted by revenue from highest to lowest, with `LIMIT 1`.
</details>

<details><summary>Hint 5: the transaction</summary>

`BEGIN;` then the `UPDATE` of item 4 and the `INSERT` of order 31, then `COMMIT;`. Remember `PRAGMA foreign_keys = ON;` at the top. For the revenue of one day, filter with `WHERE date(o.ordered_at) = '2026-11-12'`.
</details>

<details><summary>Hint 6: a safe correction</summary>

First `SELECT ... FROM orders WHERE order_id = 31;` and check it returns exactly the row you expect. Then run the `UPDATE` with the same `WHERE`, followed by `SELECT changes();`, which should print 1. Doing this inside `BEGIN ... COMMIT` lets you `ROLLBACK` if the number is wrong.
</details>

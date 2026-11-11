---
id: C01-L14
course: C01
module: C01-M5
title: Relational databases and your first SQL
level: beginner
type: hands-on
estimated_minutes: 135
prerequisites: [C01-L13]
environment: local-vm
cost: "Free"
tools: ["Ubuntu 24.04 LTS Desktop VM from C01-L05", "sqlite3 command-line shell 3.45 (Ubuntu 24.04 package sqlite3, installed with apt)", "python3 3.12 (preinstalled; used by the lab checker)"]
diagrams: [C01-D11]
labs: [C01-LAB14]
browser: {runtime: sql, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Relational databases and your first SQL

## 1. Lesson introduction

Brewbase's first shop kept its menu and sales in a spreadsheet. It worked until there were three shops. Now there are four copies of the file: one per shop manager and one at head office, each slightly different. Somebody typed "Flat White" in one copy and "flat white" in another, so the best-seller chart counts them as two drinks. An order refers to "item 23", which nobody can find because a row was deleted last week. And on Friday two people saved the file at the same time and one person's afternoon of changes disappeared.

None of these problems is about the spreadsheet program. They come from keeping important, shared data in a file that does not enforce any rules, cannot be safely changed by several people at once, and cannot answer questions without someone copying formulas around.

A **database** solves exactly these problems. In this lesson you build Brewbase's menu and orders as a **relational database** in SQLite, use **SQL** to add, change and question the data, and see how keys, transactions and indexes keep the data correct and fast. These are skills every DevOps engineer uses: reading application data to debug an incident, checking what a migration changed, writing a quick query to answer "how many orders failed in the last hour?".

**The problem this lesson solves:** you will be able to store data so that the database itself refuses bad changes, and to answer business questions with a few lines of SQL instead of an afternoon of spreadsheet work.

## 2. Prerequisites

- **C01-L13 Data - formats, encodings and size:** CSV files, UTF-8 and line endings. The lab loads the `menu.csv` you repaired in C01-LAB13.
- **C01-L07 Files and filesystems:** using a terminal, `cd`, `ls -l`.
- **C01-L01:** memory is temporary and storage is permanent, which is why a database must write to disk before it says "saved".
- Your **Ubuntu 24.04 Desktop VM** with internet access (to install `sqlite3` with `apt`).

**Self-check:**
1. What does a CSV header line contain?
2. Why must a file be written to storage, not only kept in memory, before a program reports it as saved?
3. Which command shows the number of lines in a file?

(Answers: the column names; memory loses its contents when power is lost; `wc -l`.)

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** tables, rows, columns, data types, primary keys and foreign keys using the Brewbase menu and orders.
2. **Create** tables and **insert, select, update and delete** rows with SQL in SQLite.
3. **Filter, sort, aggregate and join** two tables to answer a business question.
4. **Explain** what a transaction guarantees (ACID) and **demonstrate** that a rolled-back transaction leaves no trace.
5. **Explain** what an index is for and **show** a query plan that uses one.

## 4. Conceptual explanation

### 4.1 Why spreadsheets and files stop being enough

A spreadsheet or CSV file is excellent for one person looking at a small table. It struggles as soon as data becomes shared and important:

| Need | File or spreadsheet | Database |
|---|---|---|
| Rules on values | Anything can be typed anywhere | Types and constraints reject bad values |
| Links between data | "Item 23" is just a number; nothing stops it pointing nowhere | Foreign keys refuse an order for an item that does not exist |
| Many users at once | Last save wins; changes are lost | Concurrent changes are coordinated safely |
| Questions | Formulas copied by hand | One query, run any time |
| Crash during a save | Half-written file possible | Change is either complete or not applied at all |
| Size | Slows down at tens of thousands of rows | Millions of rows with indexes |

A **database** is an organised collection of data managed by software, the **database management system (DBMS)**, that enforces rules, handles concurrent access, recovers from crashes and answers queries. When people say "the database" they often mean the DBMS software (SQLite, PostgreSQL, MySQL) as well as the data.

### 4.2 The relational model: tables, rows, columns and types

A **relational database** stores data in **tables** (the formal name is *relations*, which gives the model its name).

- A **table** holds one kind of thing: `menu_items` holds menu items; `orders` holds orders.
- A **column** is one property of that thing, with a name and a **data type**: `price_cents INTEGER`.
- A **row** is one instance: Espresso, coffee, 240 cents, available.

```text
menu_items
item_id | name         | category | price_cents | available
--------+--------------+----------+-------------+----------
      1 | Espresso     | coffee   |         240 | yes
      6 | Café au lait | coffee   |         320 | yes
     16 | Croissant    | food     |         220 | yes
```

The rule that makes this "relational": **each fact is stored once, in one place**, and tables refer to each other by key values instead of copying data. An order does not repeat the name and price of the drink; it stores the item's ID. Change the item's name once and every order "sees" the new name.

**Data types in SQLite.** SQLite stores each value as one of five storage classes: `NULL` (no value), `INTEGER`, `REAL` (floating point), `TEXT` (a string, UTF-8 by default) and `BLOB` (raw bytes). The type you declare for a column is its **type affinity**: SQLite converts values to it when it can, so the text `'240'` loaded from a CSV file is stored as the integer 240 in an `INTEGER` column. Most other databases (PostgreSQL in the next lesson) are stricter and reject a value of the wrong type. Store money as integer cents, as in C01-L13, so sums are exact.

**NULL** means "unknown or missing", which is different from 0 or an empty string. Any comparison with NULL using `=` is neither true nor false, so `WHERE notes = NULL` never matches; use `WHERE notes IS NULL`.

### 4.3 Keys and constraints

A **constraint** is a rule the database enforces on every change. If a change breaks a rule, the database refuses it with an error and stores nothing. The main ones:

- **PRIMARY KEY**: a column (or set of columns) whose value identifies exactly one row. It must be unique and present. `item_id` is the primary key of `menu_items`; `order_id` of `orders`. In SQLite, an `INTEGER PRIMARY KEY` column is also the row's internal ID, and SQLite fills in the next number if you leave it out.
- **FOREIGN KEY**: a column whose values must match a primary key in another table. `orders.item_id` references `menu_items.item_id`, so an order for item 99 is refused if there is no item 99, and a menu item cannot be deleted while orders still point at it. This is called **referential integrity**.
- **NOT NULL**: a value is required.
- **UNIQUE**: no two rows may have the same value (two items cannot both be called "Flat white").
- **CHECK**: a condition every row must meet: `CHECK (price_cents > 0)`, `CHECK (available IN ('yes', 'no'))`.

The link between `menu_items` and `orders` is a **one-to-many relationship**: one menu item can appear in many orders; each order (in our simplified design) is for exactly one item. A real Brewbase order can contain several items; that needs a third table of "order lines", which you will meet in later courses. One table and one relationship are enough to learn every idea here.

**Important SQLite detail:** for historical compatibility, SQLite does **not** enforce foreign keys unless you switch them on for each connection with `PRAGMA foreign_keys = ON;`. Forgetting this is a classic mistake; most other databases always enforce them.

### 4.4 SQL: the language

**SQL** (Structured Query Language, said "S-Q-L" or "sequel") is the standard language for relational databases. It is **declarative**: you describe *what* result you want, and the database decides *how* to get it. Statements end with a semicolon. Keywords are not case-sensitive (`SELECT` and `select` are the same), but writing them in capitals makes queries easier to read. Text values go in **single quotes**: `'coffee'`. Two dashes start a comment: `-- like this`.

The four basic operations, often called **CRUD** (create, read, update, delete), plus defining tables:

| Operation | SQL statement | Example |
|---|---|---|
| Define a table | `CREATE TABLE` | `CREATE TABLE menu_items (item_id INTEGER PRIMARY KEY, ...);` |
| Create rows | `INSERT` | `INSERT INTO menu_items (item_id, name, ...) VALUES (21, 'Oat flat white', ...);` |
| Read rows | `SELECT` | `SELECT name, price_cents FROM menu_items;` |
| Update rows | `UPDATE` | `UPDATE menu_items SET available = 'yes' WHERE item_id = 15;` |
| Delete rows | `DELETE` | `DELETE FROM menu_items WHERE item_id = 20;` |

`UPDATE` and `DELETE` without a `WHERE` clause change **every row in the table**. Always write the `WHERE` first, and test it with a `SELECT` using the same `WHERE` before you run the change.

SQL is standardised, but every database adds its own extras. Everything in this lesson works in SQLite, and almost all of it works unchanged in PostgreSQL (C01-L15); the date function `date()` is one SQLite-specific exception.

### 4.5 Asking questions: SELECT, WHERE, ORDER BY and aggregates

A `SELECT` is built from clauses that always appear in this order:

```text
SELECT   which columns or calculations to return
FROM     which table(s)
WHERE    which rows to keep (a condition checked on each row)
GROUP BY which rows to combine into groups
ORDER BY how to sort the result
LIMIT    how many rows to return at most
```

- **WHERE** filters rows with conditions: `=`, `<>` (not equal), `<`, `<=`, `>`, `>=`, combined with `AND`, `OR`, `NOT`; `IN ('tea', 'other')` for a list; `LIKE 'Caf%'` for patterns (`%` matches anything).
- **ORDER BY** sorts: `ORDER BY price_cents` (smallest first) or `ORDER BY price_cents DESC` (largest first). Without `ORDER BY`, the order of rows is **not guaranteed**, even if it looks stable.
- **Aggregate functions** combine many rows into one value: `COUNT(*)` counts rows, `SUM(x)` adds, `MIN(x)` and `MAX(x)` find extremes, `AVG(x)` averages.
- **GROUP BY** splits the rows into groups that share a value and applies the aggregates to each group: `SELECT category, COUNT(*) FROM menu_items GROUP BY category;` gives one row per category with its count.
- **AS** gives a column a readable name (an **alias**): `SUM(quantity) AS items_sold`.

### 4.6 Joining tables

The orders table says "order 1: item 4, quantity 2". To show "Flat white, 2" you must combine `orders` with `menu_items`. That is a **join**.

```sql
SELECT o.order_id, m.name, o.quantity
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id;
```

- `orders AS o` and `menu_items AS m` give each table a short alias, so `o.item_id` means "the `item_id` column of orders".
- `ON o.item_id = m.item_id` is the **join condition**: pair each order row with the menu row that has the same item ID (foreign key = primary key).
- An **INNER JOIN** returns only pairs that match. A menu item with no orders does not appear at all.

To find things that have **no** match, such as "items never ordered", you either ask for items whose ID is not among the ordered IDs:

```sql
SELECT name FROM menu_items WHERE item_id NOT IN (SELECT item_id FROM orders);
```

or use a **LEFT JOIN**, which keeps every row of the left table and fills the right side with NULL where there is no match, then keep only those NULL rows (`WHERE o.order_id IS NULL`). The part in brackets in the first version is a **subquery**: a query inside a query.

### 4.7 Transactions and ACID

A **transaction** is a group of changes that the database treats as one unit: either **all** of them happen, or **none** do.

```sql
BEGIN;                                                  -- start the transaction
UPDATE menu_items SET price_cents = 350 WHERE item_id = 4;
INSERT INTO orders VALUES (31, 4, 2, '2026-11-12 08:00:00');
COMMIT;                                                 -- make both changes permanent
```

If something goes wrong before `COMMIT`, `ROLLBACK;` throws away every change since `BEGIN`, as if it never happened. If the computer crashes in the middle, the database discards the unfinished transaction when it next opens. Every single statement you run outside `BEGIN ... COMMIT` is automatically its own small transaction.

The guarantees of a transaction are summarised as **ACID**:

| Letter | Property | In plain words | Brewbase example |
|---|---|---|---|
| A | **Atomicity** | All or nothing | Taking payment and recording the order happen together or not at all |
| C | **Consistency** | Every committed state obeys the rules (keys, constraints) | No order can be committed for an item that does not exist |
| I | **Isolation** | Transactions running at the same time do not see each other's half-finished work | A report never sees a price change that is only half applied |
| D | **Durability** | Once committed, the change survives a crash or power cut | After "order placed" appears, rebooting the server does not lose it |

Durability is why databases write to storage, not just memory, before confirming a commit (C01-L01). SQLite does it by keeping a **journal** next to the database file (a rollback journal by default, or a write-ahead log, "WAL", if configured) so it can undo or complete interrupted work.

### 4.8 Indexes

To answer `WHERE customer_id = 4242`, a database with no help must read **every row** and test it: a **full table scan**. With a thousand rows nobody notices. With a million rows, scanning on every request makes the application slow and the server busy.

An **index** is an extra, sorted data structure (in SQLite, a B-tree) that maps the values of one or more columns to the rows that hold them, like the index at the back of a book that maps a word to page numbers. With an index on `customer_id`, the database jumps straight to the 20 matching rows instead of reading a million.

Indexes are not free:

- They take disk space (a copy of the indexed column plus row pointers).
- Every `INSERT`, `UPDATE` and `DELETE` must also update every index on the table, so writes get slightly slower.
- An index only helps queries that filter, join or sort on its columns.

Typical candidates: foreign-key columns used in joins (`orders.item_id`), columns frequently used in `WHERE` (customer, status, date). Primary keys are indexed automatically. `EXPLAIN QUERY PLAN` shows whether a query will **SCAN** a table or **SEARCH** it with an index; you will use it in section 7.

### 4.9 SQLite: a database in a single file

**SQLite** is a relational database engine that runs **inside** the program using it. There is no separate server process and no network port: the application opens a file (for example `brewbase.db`) through the SQLite library and reads and writes it directly. This is called an **embedded database**.

- **Strengths:** nothing to install or run beyond the library; the whole database is one portable file you can copy, email or back up; very fast for one application on one machine. It is one of the most widely deployed pieces of software: browsers, phones and many desktop applications use SQLite files internally.
- **Limits:** only one writer at a time (others wait briefly); clients on other machines cannot connect over a network; user accounts and permissions come only from the file's operating-system permissions.

The `sqlite3` program you use in this lesson is a **command-line shell**: a small application that embeds SQLite and lets you type SQL. Commands that start with a dot (`.tables`, `.schema`, `.headers on`, `.import`, `.quit`) are instructions to the shell itself, not SQL, and do not end with a semicolon.

When many clients on many machines must share one database, you need a **database server** such as PostgreSQL. That is the next lesson.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Database / DBMS | Organised data / the software that manages it | A spreadsheet (no rules, no concurrency control) |
| Table, row, column | One kind of thing / one instance / one property with a type | Sheet, line, cell |
| Primary key | Column(s) uniquely identifying a row | A row number (rows have no guaranteed order) |
| Foreign key | Column that must match a primary key in another table | A copy of the other table's data |
| Constraint | Rule the database enforces on every change | Application validation (which the database cannot see) |
| SQL | Declarative language for relational databases | A specific product (SQL Server is one product) |
| CRUD | Create, read, update, delete: INSERT, SELECT, UPDATE, DELETE | CREATE TABLE (which defines structure) |
| Aggregate | Function combining many rows into one value (COUNT, SUM) | GROUP BY (which decides the groups) |
| Join | Combining rows of two tables on a matching condition | Merging files |
| Transaction | Group of changes applied all together or not at all | A single SQL statement |
| ACID | Atomicity, consistency, isolation, durability | Backup (protection after the fact) |
| Index | Sorted structure that finds rows without scanning | The primary key (which is one index) |
| NULL | Unknown or missing value | 0 or an empty string |
| Embedded database | Database engine running inside the application, data in a file | A database server reached over the network |

## 5. Architecture and working principles

### 5.1 The Brewbase tables and their keys

```mermaid
%% C01-D11 Brewbase menu_items and orders tables with keys
erDiagram
    menu_items ||--o{ orders : "is ordered in"
    menu_items {
        INTEGER item_id PK "unique number of the item"
        TEXT name "NOT NULL, UNIQUE"
        TEXT category "NOT NULL: coffee, tea, food, other"
        INTEGER price_cents "NOT NULL, CHECK above 0"
        TEXT available "NOT NULL, CHECK yes or no"
    }
    orders {
        INTEGER order_id PK "unique number of the order"
        INTEGER item_id FK "must match a menu_items.item_id"
        INTEGER quantity "NOT NULL, CHECK above 0"
        TEXT ordered_at "NOT NULL, YYYY-MM-DD hh:mm:ss"
    }
```

*Figure C01-D11: the Brewbase `menu_items` and `orders` tables with their keys and constraints.*

1. Each box is a table; each line inside is a column with its type and its rules. `PK` marks the primary key, `FK` the foreign key.
2. `menu_items.item_id` identifies one menu item; `orders.order_id` identifies one order.
3. `orders.item_id` is a foreign key: every value must exist in `menu_items.item_id`.
4. The connector reads "one menu item is ordered in zero or many orders": the double bar on the `menu_items` side means exactly one; the circle and crow's foot on the `orders` side mean zero or many.
5. Because names and prices live only in `menu_items`, a query that needs them joins the two tables on `item_id`.

*Alt text: An entity-relationship diagram of two tables. menu_items has the primary key item_id plus name, category, price_cents and available; orders has the primary key order_id, a foreign key item_id pointing to menu_items, a quantity and a timestamp. One menu item can appear in zero or many orders; each order refers to exactly one menu item.*

### 5.2 What happens when you run a query

When you type a statement in the `sqlite3` shell and press Enter:

1. **Parse:** SQLite checks the grammar. A typo such as `SELEC` fails here with a parse error, and nothing runs.
2. **Plan:** the query planner decides *how* to get the result: which table to read first, whether to scan or use an index. `EXPLAIN QUERY PLAN` prints this decision.
3. **Execute:** SQLite runs the plan, reading **pages** (fixed-size blocks, 4,096 bytes by default) of the database file through the operating system. Tables and indexes are stored as B-trees across those pages.
4. **Check and write (for changes):** each changed row is checked against the constraints; if any check fails, the statement is undone. Changed pages are written via the journal so that a crash cannot leave the file half-changed.
5. **Return:** result rows are passed back to the shell, which formats them according to `.mode` and `.headers`.

### 5.3 Logical order of a SELECT

You write `SELECT ... FROM ... WHERE ... GROUP BY ... ORDER BY ... LIMIT`, but the database conceptually works in a different order, which explains many beginner errors:

1. **FROM / JOIN:** gather the rows from the tables and pair them up.
2. **WHERE:** throw away rows that fail the condition.
3. **GROUP BY:** form groups; compute the aggregates for each group.
4. **SELECT:** compute the output columns and their aliases.
5. **ORDER BY:** sort the result.
6. **LIMIT:** keep the first N rows.

So `WHERE` cannot test an aggregate such as `SUM(...)` (the groups do not exist yet); there is a separate `HAVING` clause for conditions on groups. `ORDER BY` can use a column alias because it runs after `SELECT`.

## 6. Real-world engineering examples

**Debugging an incident with a query.** Customers report that some orders are "stuck". The on-call engineer does not guess: a read-only query on the orders database, `SELECT status, COUNT(*) FROM orders WHERE created_at >= '2026-11-12 08:00' GROUP BY status;`, shows 340 orders in `PENDING` since 08:00 and none confirmed, which points at the worker that confirms orders rather than the website. Basic SQL turned a vague report into a precise symptom in a minute.

**The missing WHERE.** During a late change, an operator meant to mark one item unavailable and ran `UPDATE menu_items SET available = 'no';`. Every item on every shop's menu disappeared. The team restored the table from the previous night's backup (C01-L13 explained why backups exist) and added two habits: run the `SELECT` with the same `WHERE` first, and wrap manual changes in `BEGIN; ... ; COMMIT;` so a surprising row count can be undone with `ROLLBACK;`.

**SQLite at the edge.** A point-of-sale terminal in each shop must keep taking orders when the internet connection drops. Each till stores orders in a local SQLite file, which needs no server and survives power cuts thanks to transactions. A sync job sends committed orders to the central PostgreSQL database when the connection returns. Embedded and server databases often work together like this.

## 7. Technical demonstration

All commands run in a terminal in the **Ubuntu 24.04 Desktop VM**.

### 7.1 Install SQLite's shell and open a database

```bash
sudo apt update
sudo apt install -y sqlite3
sqlite3 --version
```

The last command prints a version line starting with `3.45.1`, the version packaged for Ubuntu 24.04 (followed by a date and a long source identifier). `apt` asks for your password because installing software changes the system; `-y` answers "yes" to its confirmation question.

```bash
mkdir -p ~/c01-l14-demo && cd ~/c01-l14-demo
sqlite3 demo.db
```

```text
SQLite version 3.45.1 2024-01-30 16:01:20
Enter ".help" for usage hints.
sqlite>
```

`sqlite3 demo.db` opens `demo.db`, creating it when you first write to it. The `sqlite>` prompt waits for SQL or dot-commands. If you press Enter before a statement is complete (no semicolon yet), the prompt changes to `   ...>`: finish the statement and type `;`. Leave the shell with `.quit` or Ctrl+D.

Make the output readable and switch on foreign keys (both settings last only for this session):

```text
sqlite> .headers on
sqlite> .mode list
sqlite> PRAGMA foreign_keys = ON;
```

In `list` mode each row is one line with columns separated by `|`; `.headers on` adds a first line of column names. (Try `.mode box` later for drawn table borders.)

### 7.2 Create tables and insert rows

Type or paste these statements at the `sqlite>` prompt:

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

INSERT INTO menu_items (item_id, name, category, price_cents, available) VALUES
  (1, 'Espresso', 'coffee', 240, 'yes'),
  (4, 'Flat white', 'coffee', 340, 'yes'),
  (11, 'Masala chai', 'tea', 310, 'yes'),
  (16, 'Croissant', 'food', 220, 'yes'),
  (20, 'Crêpe with honey', 'food', 450, 'no');

INSERT INTO orders (order_id, item_id, quantity, ordered_at) VALUES
  (1, 4, 2, '2026-11-09 07:45:12'),
  (2, 1, 1, '2026-11-09 07:52:40'),
  (3, 16, 2, '2026-11-09 08:10:33'),
  (4, 4, 3, '2026-11-10 07:40:18'),
  (5, 11, 1, '2026-11-10 10:15:03');
```

Successful `CREATE` and `INSERT` statements print nothing. `REFERENCES menu_items (item_id)` declares the foreign key. Check what exists with `.tables` (lists `menu_items  orders`) and `.schema orders` (prints the `CREATE TABLE` statement back).

### 7.3 Read: SELECT, WHERE, ORDER BY

```sql
SELECT * FROM menu_items;
```

```text
item_id|name|category|price_cents|available
1|Espresso|coffee|240|yes
4|Flat white|coffee|340|yes
11|Masala chai|tea|310|yes
16|Croissant|food|220|yes
20|Crêpe with honey|food|450|no
```

`*` means "all columns". Now only available items under 300 cents, most expensive first:

```sql
SELECT name, price_cents FROM menu_items
WHERE available = 'yes' AND price_cents < 300
ORDER BY price_cents DESC;
```

```text
name|price_cents
Espresso|240
Croissant|220
```

### 7.4 Aggregates and GROUP BY

```sql
SELECT COUNT(*) AS items, MIN(price_cents) AS cheapest, MAX(price_cents) AS dearest
FROM menu_items;
SELECT category, COUNT(*) AS items FROM menu_items GROUP BY category ORDER BY category;
```

```text
items|cheapest|dearest
5|220|450
category|items
coffee|2
food|2
tea|1
```

The first query turns all five rows into one summary row; the second makes one group per category.

### 7.5 Join orders to menu items

```sql
SELECT o.order_id, m.name, o.quantity, o.quantity * m.price_cents AS line_total_cents
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id
ORDER BY o.order_id;
```

```text
order_id|name|quantity|line_total_cents
1|Flat white|2|680
2|Espresso|1|240
3|Croissant|2|440
4|Flat white|3|1020
5|Masala chai|1|310
```

Revenue per day combines a join, a function and grouping. SQLite's `date()` takes the date part of a `YYYY-MM-DD hh:mm:ss` text value:

```sql
SELECT date(o.ordered_at) AS day, SUM(o.quantity) AS items_sold,
       SUM(o.quantity * m.price_cents) AS revenue_cents
FROM orders AS o
INNER JOIN menu_items AS m ON o.item_id = m.item_id
GROUP BY day
ORDER BY day;
```

```text
day|items_sold|revenue_cents
2026-11-09|5|1360
2026-11-10|4|1330
```

Items that were never ordered:

```sql
SELECT name FROM menu_items WHERE item_id NOT IN (SELECT item_id FROM orders);
```

```text
name
Crêpe with honey
```

### 7.6 Update and delete safely

```sql
SELECT name, price_cents FROM menu_items WHERE item_id = 1;
UPDATE menu_items SET price_cents = 260 WHERE item_id = 1;
SELECT changes();
DELETE FROM menu_items WHERE item_id = 20;
SELECT changes();
```

```text
name|price_cents
Espresso|240
changes()
1
changes()
1
```

The first `SELECT` checks the `WHERE` matches the row you expect. `changes()` reports how many rows the previous statement changed; 1 is what you wanted. A surprising number (such as 5) is your cue to investigate, or to roll back if you were inside a transaction.

### 7.7 Watch the constraints refuse bad data

```sql
INSERT INTO orders (order_id, item_id, quantity, ordered_at) VALUES (6, 99, 1, '2026-11-10 11:00:00');
INSERT INTO menu_items VALUES (4, 'Oat flat white', 'coffee', 360, 'yes');
INSERT INTO menu_items VALUES (21, 'Oat flat white', 'coffee', 360, 'maybe');
DELETE FROM menu_items WHERE item_id = 4;
```

Each statement is refused. The messages are:

```text
FOREIGN KEY constraint failed
UNIQUE constraint failed: menu_items.item_id
CHECK constraint failed: available IN ('yes', 'no')
FOREIGN KEY constraint failed
```

The shell prints each with a prefix such as `Runtime error:` (and `near line N` when reading from a file) and SQLite's result code `(19)`, which means "constraint violation". In order: there is no item 99; item 4 already exists; `maybe` breaks the CHECK; item 4 (Flat white) still has orders pointing at it. Nothing was stored or deleted.

### 7.8 A transaction that leaves no trace

```sql
BEGIN;
UPDATE menu_items SET price_cents = price_cents * 2;
SELECT name, price_cents FROM menu_items ORDER BY item_id;
ROLLBACK;
SELECT name, price_cents FROM menu_items ORDER BY item_id;
```

```text
name|price_cents
Espresso|520
Flat white|680
Masala chai|620
Croissant|440
name|price_cents
Espresso|260
Flat white|340
Masala chai|310
Croissant|220
```

Inside the transaction every price doubled (the `UPDATE` had no `WHERE`). `ROLLBACK` undid it completely. Had you typed `COMMIT`, the doubled prices would be permanent. Quit the shell with `.quit`.

### 7.9 Feel the difference an index makes

Create a separate database with one million generated orders. The `WITH RECURSIVE` statement is a compact way to generate the numbers 1 to 1,000,000; you do not need to understand it yet.

```bash
sqlite3 ~/c01-l14-demo/big.db
```

```sql
CREATE TABLE big_orders (order_id INTEGER PRIMARY KEY, customer_id INTEGER NOT NULL, quantity INTEGER NOT NULL);
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 1000000)
INSERT INTO big_orders SELECT i, i % 50000, (i % 3) + 1 FROM n;
.timer on
EXPLAIN QUERY PLAN SELECT COUNT(*), SUM(quantity) FROM big_orders WHERE customer_id = 4242;
SELECT COUNT(*), SUM(quantity) FROM big_orders WHERE customer_id = 4242;
```

```text
QUERY PLAN
`--SCAN big_orders
20|40
Run Time: real 0.048 user 0.046875 sys 0.000000
```

`SCAN` means every one of the million rows is read to find 20. (`.timer on` prints the time after each statement; your numbers will differ, and the shell also prints timer lines for the other statements, omitted here.) Now add an index and repeat:

```sql
CREATE INDEX idx_big_orders_customer ON big_orders (customer_id);
EXPLAIN QUERY PLAN SELECT COUNT(*), SUM(quantity) FROM big_orders WHERE customer_id = 4242;
SELECT COUNT(*), SUM(quantity) FROM big_orders WHERE customer_id = 4242;
```

```text
QUERY PLAN
`--SEARCH big_orders USING INDEX idx_big_orders_customer (customer_id=?)
20|40
Run Time: real 0.000 user 0.000000 sys 0.000000
```

`SEARCH ... USING INDEX` means SQLite jumps to the matching entries. In our measurement (using Python's built-in `sqlite3` module on the same data) the scan took about 50 milliseconds and the indexed search well under 1 millisecond: roughly a hundred times faster, and the gap grows with the table. Creating the index took a fraction of a second and the database file grew to about 24 MB. Leave with `.quit`, then remove the demo: `rm -r ~/c01-l14-demo`.

**Common errors in this demonstration:** `Parse error: near "SELEC": syntax error` (a typo; nothing ran); `no such table: menu_items` (you opened a different file, check the name after `sqlite3`); a `...>` prompt that never returns a result (missing semicolon; type `;` and Enter); an order for item 99 that is *accepted* (you forgot `PRAGMA foreign_keys = ON;` in this session).

## 8. Hands-on lab

Full lab: [`../labs/LAB14_The_Brewbase_Menu_In_SQLite/README.md`](../labs/LAB14_The_Brewbase_Menu_In_SQLite/README.md).

- **Objective:** build `brewbase.db` with `menu_items` and `orders` tables and their keys, load the 20-item `menu.csv` from C01-LAB13 and 30 orders from `orders.csv` with `.import`, make one insert, one update and one delete, prove that a rolled-back transaction leaves no trace, add an index, and answer six business questions (cheap coffees, items sold on a day, the best seller, revenue per day, items never ordered, revenue per category).
- **Environment and cost:** your Ubuntu 24.04 Desktop VM (`local-vm`), free, about 50 minutes. `setup.sh` installs `sqlite3` with `apt` if needed.
- **Validation:** you save each answer as `answers/q1.sql` to `answers/q6.sql`; `bash check.sh` checks the tables, keys, data and index, runs your six queries and compares their results with the expected answers.
- **Cleanup:** `bash cleanup.sh` removes `~/c01-lab14`.

**Browser practice:** this lesson's page has an in-browser SQL runtime with the same tables, so you can practise every query without the VM.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Every row changed or disappeared | `UPDATE` or `DELETE` without `WHERE` | Restore from backup or `ROLLBACK` if inside a transaction; always run the `SELECT ... WHERE` first |
| Prompt shows `...>` and nothing happens | Statement has no closing `;` (or an unclosed quote) | Type `;` and Enter; close any open `'` first |
| `no such column: coffee` | Text written in double quotes (`"coffee"`) or no quotes | Text values use single quotes: `'coffee'` |
| `no such table` | Wrong database file or typo in the table name | `.tables`, and check the file name you opened |
| An order for a missing item was accepted | Foreign keys not switched on in this session | `PRAGMA foreign_keys = ON;` at the start of every session |
| `WHERE notes = NULL` returns nothing | NULL never equals anything | `WHERE notes IS NULL` |
| `misuse of aggregate` in a WHERE | Aggregate used before grouping | Use `HAVING SUM(...) > ...` after `GROUP BY` |
| Revenue has many decimals | Prices stored as REAL fractions | Store integer cents; format only for display: `printf('%.2f', cents / 100.0)` |
| `10 / 4` gives `2` | Integer division | Use `10 / 4.0` or `CAST(x AS REAL)` |
| `database is locked` | Another program has a write transaction open | Finish (`COMMIT`/`ROLLBACK`) or close the other session |
| `.import` reports `INSERT failed: datatype mismatch` on line 1 | The header row was imported as data | Use `.import --csv --skip 1 file table` for a table that already exists |
| `Café` shows as `CafÃ©` after `.import` | The CSV was not UTF-8 | Convert with `iconv` first (C01-L13) |

**Debugging procedure:** read the whole error message (it names the table, column or constraint); run the failing part on its own; replace `UPDATE`/`DELETE` with `SELECT` and the same `WHERE` to see which rows are affected; use `.schema table` to check the column names and constraints.

**Security mistakes:** building SQL by gluing user input into strings (SQL injection; applications must use parameters, covered in C05 and C21); copying a production database file with customer data onto a laptop (C01-L13); leaving database files readable by every user on a server.

## 10. Best practices

- **Let the database enforce the rules:** primary keys on every table, foreign keys for every relationship, NOT NULL and CHECK where values must exist or stay in range. Application code changes; constraints keep protecting the data.
- **Store facts once** and refer to them by key; copy a value into another table only for a reason (real order systems copy the *price paid* into the order line, because the menu price will change later and history must not).
- **Integer cents for money, ISO 8601 for dates and times, UTF-8 for text.**
- **Read before you write:** run the `SELECT` with the same `WHERE`, check the count, then `UPDATE` or `DELETE` inside `BEGIN ... COMMIT`.
- **Always `ORDER BY`** when order matters; never rely on the order rows happen to come back in.
- **Index for your queries,** typically foreign keys and frequently filtered columns, and confirm with `EXPLAIN QUERY PLAN`. Do not index everything: each index costs space and write time.
- **Keep SQL in files** (like the lab's `answers/*.sql`) so it can be reviewed, versioned and rerun. Schema changes in real systems are made with versioned migration scripts, never by hand on production.
- **Know when SQLite is the right tool:** one application on one machine, embedded storage, tests and prototypes. Many concurrent writers or clients on other machines need a server (C01-L15).

## 11. Knowledge check

1. **(Multiple choice)** Which column is the best primary key for `menu_items`?
   a) `name` b) `price_cents` c) `item_id` d) `category`
2. **(Conceptual)** In your own words, what does the foreign key `orders.item_id REFERENCES menu_items (item_id)` prevent? Give two examples of changes it refuses.
3. **(Practical)** Write a query that lists the name and price of every `tea` item, most expensive first.
4. **(Practical)** Write a query that returns each category and its number of *available* items.
5. **(Practical)** Using `orders` and `menu_items`, write a query that shows the total quantity sold for each item name, best seller first.
6. **(Multiple choice)** An `INNER JOIN` between `menu_items` and `orders` on `item_id` returns:
   a) every menu item, with NULL for items never ordered b) only rows where an order matches a menu item c) every order and every menu item, unmatched rows included d) one row per menu item
7. **(Scenario)** A colleague runs `BEGIN; DELETE FROM orders; SELECT COUNT(*) FROM orders;` and sees `0`. Panicking, they run `ROLLBACK;`. How many orders are there now, and which ACID property explains it?
8. **(Conceptual)** Explain durability and why a database writes to storage before reporting a commit.
9. **(Scenario)** `SELECT * FROM orders WHERE customer_id = 812` takes two seconds on a table of 30 million rows, and `EXPLAIN QUERY PLAN` shows `SCAN orders`. What would you change, what would the plan show afterwards, and what does the change cost?
10. **(Conceptual)** Give two reasons Brewbase's head office should not use one shared SQLite file on a network drive for all 50 shops' tills.

Answers with explanations: [`../exercises/L14_answers.md`](../exercises/L14_answers.md)

## 12. Practical assignment

**The Monday report for the operations manager.** Work on a copy of your lab database so the lab check still passes: `cp ~/c01-lab14/brewbase.db ~/c01-lab14/report.db`, then `sqlite3 ~/c01-lab14/report.db`. Save every query in a file `report.sql` with a comment line above each one saying which question it answers.

1. **Busiest hours:** for each hour of the day (`00` to `23`) in which there were orders, the hour and the number of orders, busiest first; break ties by hour, earliest first. (Hint: `strftime('%H', ordered_at)` returns the hour as text.)
2. **Food revenue:** for each item in the `food` category that has been ordered, the item name and its revenue formatted in currency units with two decimals (`11.00`, not `1100`), highest revenue first.
3. **Best day:** the single day with the highest revenue, and that revenue in cents.
4. **An atomic price change:** in one transaction, raise the Flat white (item 4) to 350 cents **and** record order 31: two Flat whites at `2026-11-12 08:00:00`. Then show the revenue for `2026-11-12`.
5. **A safe correction:** order 31 should have been for 1 Flat white. Write the statement(s) that correct it, and show how you checked beforehand that exactly one row would change.
6. **Two sentences:** when should Brewbase move from SQLite to a database server? Name concurrent clients over a network and at least one other reason.

**Acceptance criteria:**
- `report.sql` runs from start to finish without errors on a fresh copy of the lab database: `sqlite3 copy.db < report.sql`.
- Results 1-3 match the reference results exactly (including order and formatting).
- Step 4 uses `BEGIN` and `COMMIT`, and the revenue for `2026-11-12` is correct after it.
- Step 5 changes exactly one row and shows the check (a `SELECT` with the same `WHERE`, or `changes()`).
- The explanation in step 6 names concurrent network clients and at least one other valid reason.

Hints (open only after a real attempt): [`../exercises/L14_hints.md`](../exercises/L14_hints.md) · Reference solution (open last): [`../exercises/L14_solution.md`](../exercises/L14_solution.md)

## 13. Lesson summary

- Files and spreadsheets cannot enforce rules, links or safe concurrent changes; a **database** managed by a **DBMS** can.
- A **relational** database stores each fact once in **tables** of typed **columns** and **rows**, linked by keys.
- A **primary key** identifies a row; a **foreign key** must match a primary key elsewhere; **NOT NULL**, **UNIQUE** and **CHECK** constraints reject bad data. In SQLite, switch foreign keys on with `PRAGMA foreign_keys = ON;`.
- **SQL CRUD:** `INSERT`, `SELECT`, `UPDATE`, `DELETE` (plus `CREATE TABLE`). Never `UPDATE` or `DELETE` without a tested `WHERE`.
- **WHERE** filters, **ORDER BY** sorts, **COUNT/SUM/MIN/MAX** aggregate, **GROUP BY** forms groups, **INNER JOIN** combines matching rows, `NOT IN` or `LEFT JOIN` finds missing matches.
- A **transaction** (`BEGIN ... COMMIT` / `ROLLBACK`) is all-or-nothing; **ACID** means atomic, consistent, isolated and durable.
- An **index** turns a full **SCAN** into a fast **SEARCH**, at the cost of space and slower writes; check with `EXPLAIN QUERY PLAN`.
- **SQLite** is an embedded database in one file: ideal for one application on one machine, not for many networked clients.

## 14. Further learning

Optional. Our lesson is complete without these.

- [SQLBolt: interactive SQL lessons](https://sqlbolt.com/) (SQLBolt): short interactive exercises on SELECT, filtering, joins, aggregates and changing data, good for extra practice.
- [CS50x: Introduction to Computer Science](https://cs50.harvard.edu/x/) (Harvard University): the SQL week builds databases from real data sets with SQLite.
- [PostgreSQL documentation](https://www.postgresql.org/docs/current/) (PostgreSQL Global Development Group): the tutorial chapter introduces the same SQL ideas on the server database you meet in C01-L15.

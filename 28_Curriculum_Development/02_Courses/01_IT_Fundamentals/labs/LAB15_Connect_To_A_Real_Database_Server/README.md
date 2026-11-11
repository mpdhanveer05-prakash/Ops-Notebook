# C01-LAB15 Connect to a real database server

> Lesson: [C01-L15 Database servers and the other kinds of database](../../lessons/L15_Database_Servers_And_The_Other_Kinds_Of_Database.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (not yet run on a VM or in CI)

## Objective

Install PostgreSQL in your VM, create a `brewbase` database and a `brewbase` user, recreate the menu table and query it with `psql` as a client over TCP. Then a break script damages the setup in two ways. Starting only from the error messages, you find both faults, fix them, prove the fix from the client side and write a short incident note.

## Environment and cost

Your Ubuntu 24.04 Desktop VM from C01-L05, with internet access for `apt`. About 200 MB of disk for PostgreSQL. Free.

Take a VM snapshot before you start (C01-L06) if you want an easy way back, but try to fix Part B without restoring it: finding the cause is the point.

## Prerequisites

- Lesson C01-L15 sections 4.1-4.4 and the demonstration in section 7.
- C01-L14 (the `menu_items` table and basic SQL) and C01-L12 ("connection refused" and `ss -ltn`).
- C01-L09 (`systemctl status` and `journalctl`).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| PostgreSQL server and `psql` client | 16 (Ubuntu 24.04 package `postgresql`, which pulls in `postgresql-16`) | The newest major release upstream is 18; nothing in this lab depends on the difference |
| `pg_isready`, `pg_lsclusters` | from the same packages | Ubuntu's helper tools for PostgreSQL |
| `ss`, `systemctl`, `journalctl` | preinstalled | Used for evidence in Part B |

**The lab password.** The lab uses the password `brewbase-lab` for the `brewbase` user. It is written here on purpose so that the checker can test your fix. Never reuse a password that appears in documentation, and never use this one outside the lab VM.

## What you will build

```text
  VM (Ubuntu 24.04)
  ┌──────────────────────────────────────────────────────────────┐
  │  psql (client) ──TCP 127.0.0.1:5432──▶ PostgreSQL 16 server  │
  │  user brewbase, password brewbase-lab   cluster 16/main       │
  │                                         database brewbase     │
  │                                         └─ table menu_items   │
  │  ~/c01-lab15/                            (20 rows)            │
  │    brewbase_menu.sql  menu.csv  notes.txt (your incident note)│
  └──────────────────────────────────────────────────────────────┘
```

## Steps

All commands run in a terminal in the VM. Lines starting with `postgres=#` or `brewbase=>` are typed at the `psql` prompt, not at the shell.

### Step 0: get the lab files

Open a terminal in this lab folder (for example inside your copy of the course repository) and copy the two data files into a work folder:

```bash
mkdir -p ~/c01-lab15
cp files/brewbase_menu.sql files/menu.csv ~/c01-lab15/
ls ~/c01-lab15
```

```text
brewbase_menu.sql  menu.csv
```

`brewbase_menu.sql` creates the `menu_items` table from C01-L14 and inserts the same 20 items as `menu.csv`. Open it in the Text Editor and read it: it is plain SQL with no PostgreSQL-specific parts.

> **Short on time?** `bash setup.sh` performs all of Part A for you and then runs the break script. Use it only if you have done Part A before; doing it by hand is how you learn the connection details.

### Part A: a working database server

#### A1. Install PostgreSQL

```bash
sudo apt update
sudo apt install -y postgresql
```

`apt` installs the server, the `psql` client and Ubuntu's helper scripts, creates a database **cluster** (one server instance with its own data directory) called `16/main`, and starts it. When it finishes:

```bash
pg_lsclusters
```

```text
Ver Cluster Port Status Owner    Data directory              Log file
16  main    5432 online postgres /var/lib/postgresql/16/main /var/log/postgresql/postgresql-16-main.log
```

**Why:** this one line holds most of what you need when something goes wrong: the version, the port, whether it is running, which operating-system user owns it, where the data lives and where the log is.

#### A2. Look at the running server like any other service

```bash
systemctl status postgresql@16-main --no-pager
ss -ltn | grep 5432
```

Expected: `Active: active (running)`, and two `LISTEN` lines, one for `127.0.0.1:5432` and one for `[::1]:5432`.

**Why:** PostgreSQL is a service (C01-L09) that listens on a port (C01-L12). By default it listens only on the VM's loopback addresses, so programs inside the VM can reach it and other machines cannot. Ubuntu also has a unit called plain `postgresql`; it is an umbrella that starts and stops all clusters and shows `active (exited)` because it does no work itself.

#### A3. Create the user and the database as the superuser

```bash
sudo -u postgres psql
```

```text
psql (16.x (Ubuntu 16.x-...))
Type "help" for help.

postgres=#
```

`sudo -u postgres` runs `psql` as the operating-system user `postgres`. PostgreSQL trusts that local identity (this is called **peer authentication**) and logs you in as the database superuser `postgres` without a password. The `#` in the prompt means superuser. The version numbers will differ.

```sql
CREATE ROLE brewbase WITH LOGIN PASSWORD 'brewbase-lab';
CREATE DATABASE brewbase OWNER brewbase;
\du
\l brewbase
\q
```

Expected: `CREATE ROLE`, `CREATE DATABASE`, then a list of roles that includes `brewbase` (with no attributes, which is what we want: it is not a superuser), and one line describing the `brewbase` database with owner `brewbase` and encoding `UTF8`.

**Why:** the application gets its own user that owns its own database and nothing else. That is **least privilege**: if the application's password leaks, the damage is limited to Brewbase's data.

#### A4. Connect as a client over TCP

```bash
cd ~/c01-lab15
psql -h 127.0.0.1 -p 5432 -U brewbase -d brewbase
```

```text
Password for user brewbase:
psql (16.x (Ubuntu 16.x-...))
SSL connection (protocol: TLSv1.3, cipher: TLS_AES_256_GCM_SHA384, compression: off)
Type "help" for help.

brewbase=>
```

Type `brewbase-lab` (nothing appears as you type). The four connection details are the flags: **host** `-h`, **port** `-p`, **user** `-U`, **database** `-d`. The prompt ends in `>` because `brewbase` is not a superuser. The SSL line appears because Ubuntu's PostgreSQL has encryption switched on with a self-signed certificate; the exact protocol and cipher may differ.

```text
brewbase=> \conninfo
You are connected to database "brewbase" as user "brewbase" on host "127.0.0.1" at port "5432".
```

(`\conninfo` may add an `SSL connection` line.)

#### A5. Recreate the menu table and query it

```text
brewbase=> \i brewbase_menu.sql
psql:brewbase_menu.sql:5: NOTICE:  table "menu_items" does not exist, skipping
DROP TABLE
CREATE TABLE
INSERT 0 20
```

`\i` reads and runs a file of SQL, here from the directory you started `psql` in. The NOTICE is harmless: the script drops any old copy of the table first, and the first time there is none. `INSERT 0 20` means 20 rows were inserted.

```sql
\dt
SELECT count(*) FROM menu_items;
SELECT category, count(*) AS items FROM menu_items GROUP BY category ORDER BY items DESC, category;
SELECT name, price_cents FROM menu_items WHERE category = 'tea' ORDER BY price_cents DESC;
```

```text
 count
-------
    20
(1 row)

 category | items
----------+-------
 coffee   |    10
 food     |     5
 tea      |     3
 other    |     2
(4 rows)

     name     | price_cents
--------------+-------------
 Matcha latte |         380
 Masala chai  |         310
 Earl Grey    |         250
(3 rows)
```

These are exactly the results the same SQL gives in SQLite (C01-L14): the SQL is the same; only the way you reach the database changed. Leave `psql` with `\q`.

**Checkpoint:** you connected as `brewbase` over TCP and `SELECT` returned the menu. Write down the four connection details you used; you will need them in Part B.

### Part B: the database is broken

#### B0. Break it

From the lab folder:

```bash
bash break.sh
```

```text
The Brewbase database server has been broken in two ways.
Start Part B: connect as in Part A and read the error message carefully.
```

Do not read `break.sh` yet. In a real incident nobody tells you what changed.

#### B1. Reproduce the symptom and read the error

```bash
psql -h 127.0.0.1 -p 5432 -U brewbase -d brewbase -c "SELECT count(*) FROM menu_items;"
```

Read the whole message and decide which layer it points to before you type anything else. Use the lesson's section 9 table and these evidence commands:

```bash
pg_isready -h 127.0.0.1 -p 5432
ss -ltn | grep 5432
systemctl status postgresql@16-main --no-pager
pg_lsclusters
```

Ask in order: Is the server process running? Is anything listening on the port? Does the message come from the operating system (the connection never reached PostgreSQL) or from PostgreSQL itself (it starts with `FATAL:`)?

Fix what you find, prove that the server accepts connections (`pg_isready` should say `accepting connections`), and try the client command again.

#### B2. The second error

When the first fault is fixed, the same client command fails differently. Again: read the message, decide which layer it points to, and look for evidence. The server writes every failed login to its log:

```bash
sudo tail -n 5 /var/log/postgresql/postgresql-16-main.log
```

To fix a user's password you must log in as someone who does not need that password. You already know who that is (A3). In `psql`, `\password brewbase` asks for the new password twice without showing it and without saving it in your shell history. Set it back to `brewbase-lab`.

#### B3. Verify from the client side

```bash
psql -h 127.0.0.1 -p 5432 -U brewbase -d brewbase -c "SELECT item_id, name, price_cents FROM menu_items ORDER BY item_id LIMIT 5;"
```

```text
 item_id |      name       | price_cents
---------+-----------------+-------------
       1 | Espresso        |         240
       2 | Double espresso |         300
       3 | Americano       |         280
       4 | Flat white      |         340
       5 | Cappuccino      |         330
(5 rows)
```

Verifying with the same command that failed, as the same user, is the only proof that matters: the user's problem is solved, not just "the service is running".

#### B4. Write the incident note

Create `~/c01-lab15/notes.txt` (Text Editor or `nano`) with: the symptom; for each fault, the exact error message, the evidence that pointed to the cause, and the fix; how you verified; one idea that would prevent this or detect it sooner. Quote both error messages; the checker looks for the words "refused" and "authentication".

## Validation

From the lab folder:

```bash
bash check.sh
```

```text
PASS psql is installed
PASS PostgreSQL accepts connections on 127.0.0.1:5432
PASS brewbase logs in to database brewbase over TCP with the lab password
PASS SELECT on menu_items returns 20 rows
PASS item 6 is 'Café au lait' with the accent intact
PASS menu_items has a primary key
PASS brewbase is not a superuser
PASS notes.txt mentions the 'connection refused' error
PASS notes.txt mentions the 'password authentication failed' error

All checks passed.
```

The checker connects exactly as an application would (TCP, user `brewbase`, password `brewbase-lab`) and stops at the first layer that fails, telling you which one. Run it as often as you like; it changes nothing. Right after `break.sh` it fails at the second line, which is how you can tell the lab really is broken.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `psql: command not found` | PostgreSQL not installed | A1 |
| `connection to server on socket "/var/run/postgresql/.s.PGSQL.5432" failed: No such file or directory` | You left out `-h`, so `psql` used the local socket, and the server is not running | Start the server; use `-h 127.0.0.1` to test the TCP path an application uses |
| `FATAL:  Peer authentication failed for user "brewbase"` | You left out `-h`; local-socket logins use peer authentication, which needs an operating-system user called `brewbase` | Add `-h 127.0.0.1` |
| `FATAL:  database "brewbase" does not exist` | A3 not done, or a typo in `-d` | `sudo -u postgres psql -c '\l'` lists the databases |
| `FATAL:  role "brewbase" does not exist` | A3 not done, or a typo in `-U` | `sudo -u postgres psql -c '\du'` lists the roles |
| `ERROR:  permission denied for schema public` when creating the table | The database is owned by `postgres`, not `brewbase` | As superuser: `ALTER DATABASE brewbase OWNER TO brewbase;` then reconnect |
| `could not change directory to "/home/...": Permission denied` after `sudo -u postgres psql` | The `postgres` user cannot read your home folder | Harmless warning; or run it from `/tmp` |
| `\i brewbase_menu.sql` says `No such file or directory` | `psql` was started in a different folder | `\q`, `cd ~/c01-lab15`, connect again; or give the full path |
| `systemctl start postgresql` returns at once but nothing listens | The umbrella unit started, the cluster did not | `systemctl status postgresql@16-main` and the log file named by `pg_lsclusters` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
Dropped database brewbase and roles brewbase, brewbase_reader (if they existed)
Removed /home/learner/c01-lab15
PASS /home/learner/c01-lab15 has been removed
PASS /home/learner/.pgpass has no brewbase lines
PASS database brewbase and roles brewbase, brewbase_reader are gone

All checks passed.
```

PostgreSQL itself stays installed and running, because later lessons can use it. To remove it completely: `sudo apt purge -y 'postgresql*' && sudo apt autoremove -y` (this deletes all its databases).

## Stretch goals

- **Stop typing the password.** Create `~/.pgpass` containing the line `127.0.0.1:5432:brewbase:brewbase:brewbase-lab` and run `chmod 600 ~/.pgpass`. Connect again: no prompt. Why does `psql` ignore the file if you skip `chmod`?
- **Use a connection string:** `psql "postgresql://brewbase@127.0.0.1:5432/brewbase"`. Which part of the string is each of the four flags?
- **How many connections?** As `brewbase`, run `SHOW max_connections;` and `SELECT count(*) FROM pg_stat_activity WHERE datname = 'brewbase';`. Open a second terminal with another `psql` session and run the count again.
- **The same SQL in SQLite:** `sqlite3 /tmp/menu.db < ~/c01-lab15/brewbase_menu.sql`, then run the three queries from A5 in `sqlite3`. Compare the results, then `rm /tmp/menu.db`.

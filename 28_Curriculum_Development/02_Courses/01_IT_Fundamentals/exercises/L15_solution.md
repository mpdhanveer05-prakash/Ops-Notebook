# C01-L15 Practical assignment: reference solution

Open only after you have a complete answer of your own. Commands are for the Ubuntu 24.04 VM with PostgreSQL 16 from the lab.

**1. `reader.sql`**

```sql
-- Read-only reporting user for Brewbase (run as superuser, connected to database brewbase)
CREATE ROLE brewbase_reader WITH LOGIN PASSWORD 'replace-with-a-long-random-password';
GRANT CONNECT ON DATABASE brewbase TO brewbase_reader;
GRANT SELECT ON menu_items TO brewbase_reader;
```

```bash
cp ~/c01-lab15/reader.sql /tmp/reader.sql
sudo -u postgres psql -d brewbase -f /tmp/reader.sql
```

```text
CREATE ROLE
GRANT
GRANT
```

**2. `reader-proof.txt`** (commands run as your normal user; password typed at the prompt)

```bash
cd ~/c01-lab15
for sql in "SELECT count(*) FROM menu_items;" \
           "UPDATE menu_items SET price_cents = 1 WHERE item_id = 1;" \
           "CREATE TABLE t (x integer);"; do
  echo "\$ psql \"postgresql://brewbase_reader@127.0.0.1:5432/brewbase\" -c \"$sql\"" >> reader-proof.txt
  psql "postgresql://brewbase_reader@127.0.0.1:5432/brewbase" -c "$sql" >> reader-proof.txt 2>&1
done
cat reader-proof.txt
```

Expected content (the password prompts go to the terminal, not the file):

```text
$ psql "postgresql://brewbase_reader@127.0.0.1:5432/brewbase" -c "SELECT count(*) FROM menu_items;"
 count
-------
    20
(1 row)

$ psql "postgresql://brewbase_reader@127.0.0.1:5432/brewbase" -c "UPDATE menu_items SET price_cents = 1 WHERE item_id = 1;"
ERROR:  permission denied for table menu_items
$ psql "postgresql://brewbase_reader@127.0.0.1:5432/brewbase" -c "CREATE TABLE t (x integer);"
ERROR:  permission denied for schema public
```

`psql` also prints a `LINE 1:` excerpt with a `^` marker under the table name after the last error.

**3. Connection budget**

- Available to non-superusers: 100 - 3 = 97. Headroom wanted: 15. Applications may use at most 97 - 15 = **82**.
- Workers: 3 × 4 = 12, leaving 82 - 12 = 70 for the 5 + 2 = 7 API copies.
- Pool size: 70 ÷ 7 = **10 connections per copy**.
- Check: 7 × 10 + 12 = 82 connections; headroom 97 - 82 = **15**. With 11 per copy: 77 + 12 = 89, leaving only 8, which fails the requirement.

**4. `runbook.md` (example)**

> # Brewbase cannot connect to the database
>
> First read the exact message. No `FATAL:` → PostgreSQL never saw the connection: check service, port, network. `FATAL:` → it did: check users, passwords, databases, limits. After every fix, connect exactly as the application does: `psql "postgresql://USER@HOST:5432/brewbase" -c "SELECT 1;"`.
>
> | Message | Layer | Evidence | Fix |
> |---|---|---|---|
> | `Connection refused` | OS / service / port | `pg_isready -h HOST -p 5432`; on the host `systemctl status postgresql@16-main`, `pg_lsclusters`, `ss -ltn \| grep 5432` | Start the server (`sudo systemctl start postgresql`, and `enable` it); or correct the port/host in the app's configuration; or `listen_addresses` if it listens only on localhost |
> | `timeout expired` | Network | `ping HOST`, firewall rules, cloud network rules; is HOST the right address? | Correct the address or open the firewall for the app's hosts only (C04) |
> | `password authentication failed for user "X"` | PostgreSQL: authentication | Server log `/var/log/postgresql/postgresql-16-main.log`; recent change records | Agree the correct password; reset with `\password X` as superuser or update the app's secret; never add `trust` |
> | `Peer authentication failed for user "X"` | PostgreSQL: authentication method | Was `-h` left out (local socket)? | Connect over TCP with `-h`; use `sudo -u postgres psql` only for administration |
> | `database "brewbase" does not exist` | PostgreSQL: database | `sudo -u postgres psql -c '\l'` | Fix the name in the configuration, or create/restore the database |
> | `sorry, too many clients already` | PostgreSQL: connection limit | `SELECT usename, count(*) FROM pg_stat_activity GROUP BY usename;`, `SHOW max_connections;` | Find which app holds most connections; reduce pool sizes or fix a leak; consider a pooler. Raise `max_connections` only with a reason |
>
> ## Where to keep orders-per-minute for the dashboard
> Keep it in a time-series database such as Prometheus: each shop's order counter is a metric with a `shop` label, sampled every few seconds, and the dashboard asks for its rate per minute over 30 days, which is exactly the query time-series stores are built for. Recalculating those counts from the `orders` table on every dashboard refresh would scan a growing table and compete with the tills for the same connections and disk. PostgreSQL stays the source of truth for the orders themselves; the time series only holds numbers derived from them.

**Marking notes**

- `reader.sql`: accept `GRANT USAGE ON SCHEMA public` as an extra line (harmless; `public` already allows `USAGE`). Do not accept `GRANT ALL`, `GRANT SELECT ON ALL TABLES`, ownership changes, or making the role a member of `brewbase`; each gives more than the requirement.
- `reader-proof.txt` must not contain the password. If the learner used `PGPASSWORD=... psql`, the password is in their shell history: give feedback.
- Pool size: only 10 is correct. Answers of 12 usually forgot the 3 reserved connections; 11 usually forgot to keep the headroom.
- The runbook must separate "never reached PostgreSQL" from `FATAL:` messages; a fix that disables authentication (`trust`) fails the criterion.
- Store choice: time-series with a data-shape reason is the expected answer. A learner who argues for a separate summary table in PostgreSQL, refreshed once a minute, with a clear load argument, has understood the problem: accept with a note about time-series tools.
- Remind learners to run the lab's `cleanup.sh`, which drops `brewbase_reader` too.

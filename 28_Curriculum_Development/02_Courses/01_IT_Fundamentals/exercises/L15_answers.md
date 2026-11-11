# C01-L15 Knowledge check: answers

1. **c) Three services on different machines writing orders at the same time.** Several programs on several machines must share the same data concurrently, which SQLite cannot do safely (one writer at a time, no network access, file locking over network drives is unreliable). The other three each have one program on one machine owning the data, which is exactly what an embedded database is good at.

2. **Flags and connection string:**
   ```bash
   psql -h db1.brewbase.internal -p 5433 -d inventory -U stock_api
   ```
   ```text
   postgresql://stock_api@db1.brewbase.internal:5433/inventory
   ```
   `psql` then asks for the password, or takes it from `~/.pgpass`. Leaving the password out of the string keeps it out of shell history, process lists and screenshots. Note the non-default port: forgetting `-p 5433` would try 5432 and probably get "connection refused".

3. **The operating-system/network layer, at the TCP connect step.** "Connection refused" means the host at 10.0.2.15 answered but nothing was listening on port 5432 there. It rules out authentication, database and privilege problems (PostgreSQL never saw the connection; there is no `FATAL:`), and it also rules out "host unreachable" (that would be a timeout or a different error). First commands on the database host: `systemctl status postgresql@16-main` (or `pg_lsclusters`) to see whether the server runs and on which port, and `ss -ltn | grep 5432` to see which address it listens on. A server listening only on `127.0.0.1:5432` also refuses connections arriving at 10.0.2.15.

4. **Yes, it reached PostgreSQL** (the message contains `FATAL:`, which only the server produces), so the service, port and network are fine. Likely causes: the password stored on the server was changed (rotated) but the application's configuration was not updated, or the application's configuration was changed to a wrong value. Fix: confirm in the server log (`/var/log/postgresql/postgresql-16-main.log`) that the failures are for this user; agree which value is correct; as an administrator log in through the local socket (`sudo -u postgres psql`) and set it with `\password brewbase`, or update the application's configuration and secret to the current password. Then verify by connecting exactly as the application does. Never guess passwords against a production server: repeated failures may lock accounts or trigger security alerts.

5. **Different paths, different authentication rules.** Without `-h`, `psql` connects through the local Unix socket, and Ubuntu's `pg_hba.conf` uses **peer** authentication there: the server asks the operating system which user is on the other end and requires the database user to have the same name. `sudo -u postgres` makes you the operating-system user `postgres`, so you are allowed in as database user `postgres` without a password. When you run `psql -U brewbase` as your own operating-system user, the names do not match (there is no operating-system user called `brewbase` running it), so peer authentication fails. Adding `-h 127.0.0.1` switches to TCP, where a password is used instead.

6. **100 connections, which does not fit.** 6 × 15 + 2 × 5 = 90 + 10 = 100. Only 100 - 3 = 97 are available to non-superusers, so at peak the applications would be 3 short and some requests would fail with `too many clients`, and there would be no room at all for monitoring, deployments or an engineer's `psql`. Reduce the pool sizes (for example `orders-api` to 12: 72 + 10 = 82, leaving 15) or put a connection pooler in front of the server.

7. **Replication** continuously copies every change from the primary to replicas, so a replica can take over if the primary machine fails: it protects against losing a machine (a dead disk, a crashed host), which a backup can only fix slowly by restoring. **Backups** are point-in-time copies kept elsewhere: they protect against losing data through a mistaken `DELETE`, a bad migration or ransomware, which replication cannot fix because it copies the mistake to the replicas within moments.

8. **a) time-series** (timestamped measurements with labels, read as rates and trends); **b) key-value** (one well-known key read very often, fast and from memory; losing it is harmless); **c) relational** (records with relationships that must stay consistent, using transactions and constraints); **d) document** (each product is a self-contained object whose fields vary by type); **e) wide-column** (huge write volume partitioned across many servers and data centres).

9. **Valkey is a fork of Redis.** In 2024 Redis moved new versions (from 7.4) to source-available licences; a group of contributors under the Linux Foundation forked the last BSD-licensed release (7.2.4) as Valkey, which remains BSD-licensed open source. Brewbase uses Valkey because its open licence avoids the restrictions of the newer Redis licences (Redis 8 has since added an AGPLv3 option, which carries its own obligations). The guide's commands will still work: Valkey is compatible with Redis clients and commands such as `SET`, `GET` and `INCR`; only the package and service names differ.

10. **Risk:** the application user can insert, update and delete every table in the database, so a wrong query in the reporting tool (or a stolen dashboard password) can change or destroy orders. It also makes it impossible to tell the tool's activity from the application's. **Fix** (run as superuser while connected to the `brewbase` database):
    ```sql
    CREATE ROLE brewbase_reader WITH LOGIN PASSWORD 'a-long-random-password';
    GRANT CONNECT ON DATABASE brewbase TO brewbase_reader;
    GRANT SELECT ON menu_items TO brewbase_reader;
    ```
    The tool can now read the menu and nothing else; any `UPDATE`, `DELETE` or `CREATE TABLE` fails with `permission denied`. In production, point it at a read replica as well.

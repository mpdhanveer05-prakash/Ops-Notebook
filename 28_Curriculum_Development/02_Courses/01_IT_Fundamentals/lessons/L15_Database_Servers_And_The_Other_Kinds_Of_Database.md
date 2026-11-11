---
id: C01-L15
course: C01
module: C01-M5
title: Database servers and the other kinds of database
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C01-L14, C01-L12]
environment: local-vm
cost: "Free"
tools: ["Ubuntu 24.04 LTS Desktop VM from C01-L05", "PostgreSQL 16 server and psql client (Ubuntu 24.04 package postgresql, installed with apt)", "systemctl, journalctl, ss (preinstalled)", "sqlite3 3.45 from C01-L14 (optional comparison)", "python3 3.12 (preinstalled; one optional demonstration)"]
diagrams: [C01-D12]
labs: [C01-LAB15]
browser: {runtime: sql, mode: practice}
deprecations: [DEP-25]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Database servers and the other kinds of database

## 1. Lesson introduction

In C01-L14 Brewbase's menu and orders moved from a spreadsheet into `brewbase.db`, a SQLite file. That works while one program on one machine uses it. Now look at the real Brewbase design (the reference application): an `orders-api` written in Node.js, an `inventory-api` written in .NET and a Python `worker`, possibly running on different machines, all reading and writing orders at the same time, while a manager's reporting tool asks for yesterday's sales. A single file on one machine's disk cannot be shared like that safely. These programs need a **database server**: a separate program that owns the data and that clients **connect** to over the network.

Database servers bring a new kind of problem, and it is one you will meet as an engineer far more often than a wrong SQL query:

- "The app says `connection refused` on port 5432." Is the database down, or is the app pointing at the wrong place?
- "`password authentication failed for user "brewbase"`" right after a colleague "rotated some passwords".
- "`sorry, too many clients already`" ten minutes after the team doubled the number of API servers.
- "Should the menu cache go in PostgreSQL, or in Valkey? And what is Valkey, and why does an older guide say Redis?"

**The problem this lesson solves:** you will be able to run a real database server, connect to it with the right connection details, recognise the most common connection failures from their messages and fix them, and choose sensibly between the main kinds of database when somebody says "we need a database for this".

## 2. Prerequisites

- **C01-L14 Relational databases and your first SQL:** tables, keys, `SELECT`, `INSERT`, transactions. You will run the same SQL against a server.
- **C01-L12 Build a tiny client-server application:** an address and port, `127.0.0.1` vs `0.0.0.0`, `ss -ltn`, and what "connection refused" means.
- **C01-L09 Applications and services:** `systemctl status` and `journalctl -u`.
- **C01-L11:** JSON objects and arrays (for document databases).
- Your **Ubuntu 24.04 Desktop VM** with internet access, and ideally a fresh snapshot.

**Self-check:**
1. A client gets "connection refused" from `127.0.0.1:8080`. What does that tell you about port 8080 on that machine?
2. In SQLite, how does a program reach the data: over the network, or by opening a file?
3. What does a primary key guarantee?

(Answers: nothing is listening on that port, so the operating system refused the connection; by opening the database file directly through the SQLite library; that no two rows have the same key value, and the key is never empty.)

## 3. Learning objectives

After this lesson you will be able to:

1. **Contrast** an embedded database file with a database server that clients connect to over a port, and **explain** when each is the right choice.
2. **Connect** to PostgreSQL with `psql` using a host, port, database, user and password (as flags and as a connection string), and **run** the same SQL as in SQLite.
3. **Diagnose** "connection refused" and "password authentication failed" errors when connecting to a database, using the message and evidence from the server.
4. **Explain** database users and least privilege, connection limits and pools, and replication and backups at an outline level.
5. **Compare** key-value, document, wide-column and time-series databases and **match** each to a use case, including why Brewbase uses Valkey rather than Redis.

## 4. Conceptual explanation

### 4.1 Embedded database vs database server

Both kinds store tables and answer SQL. The difference is **where the database engine runs and how programs reach it**.

| | Embedded (SQLite) | Client-server (PostgreSQL) |
|---|---|---|
| Where the engine runs | Inside your application's process, as a library | In its own server processes, usually on its own machine |
| How a program reaches the data | Opens a file with the SQLite library | Connects over TCP (or a local socket) to a port and logs in |
| Users and permissions | Only the operating system's file permissions | Database users (roles), passwords and fine-grained privileges per table |
| Many writers at once | One writer at a time; others wait | Built for many concurrent clients |
| Clients on other machines | No (sharing the file over a network drive is unsafe) | Yes, that is the point |
| Operations work | Copy the file | A service to install, start, monitor, patch, back up and upgrade |
| Typical use | Phone and desktop apps, tests, small tools, one-machine services | Web applications, shared business data, anything with several services or servers |

Neither is "better". SQLite is an excellent choice when one program on one machine owns the data, and `brewbase-mini` v2 (C01-L18) uses it for exactly that reason. A server is necessary when **several programs, possibly on several machines, must read and write the same data at the same time**, when you need **database users with different permissions**, or when the data must survive the loss of one machine (replication, section 4.6).

The price of a server is operations: something that must be running, reachable and healthy before any client works. That is why most of this lesson is about connecting and diagnosing, not about SQL.

### 4.2 PostgreSQL, Brewbase's database

**PostgreSQL** (often "Postgres") is a free, open-source relational database server developed by a worldwide community, the PostgreSQL Global Development Group. It is widely used for web and business applications and is available as a managed service from every major cloud provider. The Brewbase reference application stores its orders and inventory in PostgreSQL, so you will meet it again in many later courses.

The SQL you learned in C01-L14 works almost unchanged. The differences you will notice first:

- **Stricter types.** SQLite (in its default mode) will store the text `'three hundred'` in an `INTEGER` column; PostgreSQL rejects it with `ERROR:  invalid input syntax for type integer`. Strictness catches bugs early.
- **Foreign keys are always enforced.** There is no `PRAGMA foreign_keys` switch to forget.
- **Some functions differ.** SQLite's `date(ordered_at)` becomes `ordered_at::date` or `CAST(ordered_at AS date)` in PostgreSQL, where you would store times in a `timestamp` column rather than text.
- **A different shell.** `psql` replaces the `sqlite3` shell. Its own commands start with a backslash instead of a dot: `\dt` (list tables), `\d menu_items` (describe a table), `\l` (list databases), `\du` (list users), `\conninfo`, `\i file.sql`, `\q` (quit).

**Inside the server.** When PostgreSQL starts, one main process (historically called the *postmaster*) listens on the port. For **each client connection** it starts a separate **backend process** that serves that client until it disconnects, plus a few background processes that write data to disk, clean up old row versions and so on. Remember "one process per connection": it explains connection limits in section 4.5. All the data lives in one **data directory** owned by the operating-system user `postgres`. On Ubuntu, a server instance with its data directory is called a **cluster** and is named by version and name, for example `16/main`.

> **What changed: PostgreSQL versions.** PostgreSQL releases one major version a year and supports each for five years. At the time of writing (November 2026) the newest major release is **18**, with 19 at the release-candidate stage, and version 14 reaches the end of its support in November 2026. **Ubuntu 24.04's own `postgresql` package installs PostgreSQL 16**, which is supported upstream until November 2028. Everything in this lesson works the same on 16, 17 and 18. If an older guide tells you to use version 12 or 13, or shows paths with `/12/main`, it is out of date: those versions no longer receive security fixes. Always check `pg_lsclusters` or `SELECT version();` instead of assuming.

### 4.3 Connection details

To reach a database server a client needs five pieces of information. Learn them as a set; every database client, every application configuration file and every cloud console asks for them.

| Detail | Meaning | Lab value | If it is wrong |
|---|---|---|---|
| **Host** | The machine running the server: a name or IP address | `127.0.0.1` (the VM itself) | Timeout, "could not translate host name", or connection refused |
| **Port** | Which listening program on that machine | `5432`, PostgreSQL's default | Connection refused (nothing on that port) or talking to the wrong program |
| **Database** | One server holds many databases; which one | `brewbase` | `FATAL:  database "..." does not exist` |
| **User** | The database account (PostgreSQL calls it a *role*) | `brewbase` | `FATAL:  role "..." does not exist` |
| **Password** | Proves you are that user | `brewbase-lab` (lab only) | `FATAL:  password authentication failed for user "..."` |

In `psql` they are flags: `psql -h 127.0.0.1 -p 5432 -d brewbase -U brewbase`, and `psql` asks for the password. Applications usually take them as one **connection string** (also called a connection URI):

```text
postgresql://brewbase:brewbase-lab@127.0.0.1:5432/brewbase
└─scheme──┘ └─user─┘ └password──┘ └─host──┘ └port┘└database┘
```

Many tools also read the environment variables `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER` and `PGPASSWORD`. And `psql` can read passwords from a file `~/.pgpass`, one line per connection in the form `host:port:database:user:password`; it ignores the file unless only you can read it (`chmod 600 ~/.pgpass`), because a password file readable by others is a leak.

**Where real applications keep these.** Not in the source code: code is shared, copied and committed to Git (C09), and a password in code is a password published. Applications read connection details from configuration or environment variables, and the password itself comes from a secrets store managed by the platform team (C11, C21). A useful rule even now: if you can see a real password in a file that others can read, treat the password as leaked and change it.

**Two ways in: TCP and the local socket.** A client on the same machine can also connect through a **Unix-domain socket**, a special file (on Ubuntu, `/var/run/postgresql/.s.PGSQL.5432`) instead of a TCP port. `psql` uses the socket when you leave out `-h`. This matters because the server can treat the two paths differently, which is the next topic.

**Who may log in, and how: `pg_hba.conf`.** Before PostgreSQL even checks a password, it looks up the connection in a rules file called `pg_hba.conf` ("host-based authentication"). Each rule matches a connection type (local socket or TCP), a database, a user and a client address, and names the **authentication method**. Ubuntu's defaults are, in outline:

| Connection | Method | What it means |
|---|---|---|
| Local socket | `peer` | The server asks the operating system which user is on the other end of the socket. Operating-system user `postgres` may log in as database user `postgres` with no password |
| TCP from `127.0.0.1` or `::1` | `scram-sha-256` | A password is required and is checked without ever being sent in plain text |
| TCP from anywhere else | (no rule) | Refused. The server also listens only on localhost by default |

This is why `sudo -u postgres psql` works without a password (peer), why `psql -U brewbase` without `-h` fails with `Peer authentication failed` (there is no operating-system user called `brewbase`), and why `psql -h 127.0.0.1 -U brewbase` asks for a password. Opening a database to other machines means changing both `listen_addresses` in `postgresql.conf` and `pg_hba.conf`, and adding a firewall rule (C02, C04): three deliberate steps, so that a database is never exposed by accident.

### 4.4 Database users and least privilege

Every PostgreSQL installation has a **superuser**, `postgres`, which may do anything: read every table, drop every database, change any password. Superuser access is for administrators doing administration, never for applications.

**Least privilege** means giving each user exactly the rights its job needs and nothing more, so a mistake or a stolen password does limited damage. For Brewbase that looks like:

| User | Who uses it | Rights |
|---|---|---|
| `postgres` | Database administrators, through `sudo` on the server | Everything; not reachable over the network |
| `brewbase` | The `orders-api` and `worker` | Owns the `brewbase` database: create tables, read and write its own data. Not a superuser |
| `brewbase_reader` | The manager's reporting tool | `SELECT` on chosen tables only. Cannot change anything |

Rights are given with `GRANT` and taken away with `REVOKE`:

```sql
CREATE ROLE brewbase_reader WITH LOGIN PASSWORD 'choose-a-long-random-one';
GRANT CONNECT ON DATABASE brewbase TO brewbase_reader;
GRANT SELECT ON menu_items TO brewbase_reader;
```

If the reporting tool is compromised, the attacker can read the menu and nothing else, and can delete nothing. You will build exactly this in the practical assignment. Users, groups and privileges in depth come back in C02 (Linux), C21 (security) and the cloud courses.

### 4.5 Connection limits and pools

Because every connection is a separate backend process with its own memory, a server allows only a limited number at once. PostgreSQL's setting is `max_connections`, **100 by default**, and 3 of those are kept back for superusers (`superuser_reserved_connections`), leaving 97 for applications. When they are used up, new clients get `FATAL:  sorry, too many clients already` (or a message saying the remaining slots are reserved for superusers).

Opening a connection is also slow compared with running a small query: the server starts a process, the client and server set up encryption and check the password. So applications keep a **connection pool**: a small set of connections opened once and lent out to requests, then returned instead of closed.

A worked example. Brewbase runs 4 copies of `orders-api` with a pool of 20 connections each, 2 copies of `inventory-api` with 10 each, and 3 workers with 5 each:

```text
4 × 20 + 2 × 10 + 3 × 5 = 80 + 20 + 15 = 115 connections wanted
100 - 3 reserved for superusers = 97 available
```

On a quiet day the pools never fill and nobody notices. On a busy day they grow towards their maximum, the 98th connection is refused, and some requests fail. Halving the `orders-api` pool to 10 gives 40 + 20 + 15 = 75, leaving 22 for administrators, monitoring and deployments. Pool size × number of copies must fit the server's limit, and scaling an application out (more copies) multiplies its connections.

The opposite problem is a pool that is **too small**. Brewbase's built-in failure switch `FAIL_DB_POOL_SIZE` (Reference_Application) shrinks the pool on purpose for troubleshooting labs. If each request holds a connection for about 50 milliseconds, a pool of 2 can serve at most 2 ÷ 0.050 = 40 requests per second per copy. At 60 requests per second, 20 requests per second pile up waiting; after 30 seconds, 600 requests are queued and users see timeouts, **while the database itself looks idle**. You will diagnose exactly this in C22. Tools called connection poolers (PgBouncer is a common one) sit between many clients and one server for the same reason; they are covered with distributed systems in C26.

### 4.6 Replication and backups in outline

A single server is a single point of failure: if its disk dies, the data is gone. Two separate tools protect against different failures, and engineers must never confuse them.

**Replication** keeps one or more **replicas** (also called standbys) continuously updated with every change made on the **primary**. PostgreSQL's built-in streaming replication sends the primary's change log to the replicas as it is written. If the primary fails, a replica can be **promoted** to become the new primary (failover), and replicas can also answer read-only queries to share load. Replication protects against **losing a machine**.

**Backups** are copies of the data at points in time, kept somewhere else, that you can restore. `pg_dump` writes a database out as a file of SQL or a compressed archive; physical backups plus the archived change log allow **point-in-time recovery** ("restore to 14:31, just before the bad command"). Backups protect against **losing data**: a mistaken `DELETE`, a bad migration, ransomware.

Why both? Replication copies mistakes instantly. Run `DELETE FROM orders;` without a `WHERE` on the primary and the replicas delete the same rows a fraction of a second later. Only a backup brings them back. And a backup you have never restored is a hope, not a backup. Backup and restore engineering is C24; replication and distributed data are C26; disaster-recovery targets are C16.

### 4.7 The other kinds of database

Relational databases are the right default for business data with relationships and rules: orders, customers, payments, stock. But some jobs fit a different **data model** better. These are often grouped as **NoSQL** databases (read it as "not only SQL"; several of them have SQL-like query languages). The four families you are most likely to meet:

**Key-value stores.** The simplest model: a giant dictionary. You store a value under a key and fetch it back by that exact key, very fast, usually from memory. You cannot easily ask "which keys have a price under 300"; you only look up keys you know. Examples: **Valkey** and **Redis** (in-memory, with extra data types such as counters, lists and sets), and cloud services such as Amazon DynamoDB (which also has document features). Brewbase uses Valkey as its `cache` component, port 6379, for two jobs: a cached copy of the menu (`menu:v7` → the menu as JSON, so the API does not query PostgreSQL on every page view), and rate-limit counters (`ratelimit:<client address>` → requests in the current minute). If the cache is lost, nothing important is lost: the menu is reloaded from PostgreSQL.

**Document databases.** Store **documents**, usually JSON-like objects, each of which can contain nested objects and lists, and query them by their fields. A whole order with its lines can be one document, read and written in one go. Documents in one collection need not all have the same fields, which suits data whose shape varies or changes often (product catalogues with different attributes per product, user profiles, content). Example: **MongoDB**; PostgreSQL itself can also store JSON documents in a `jsonb` column.

**Wide-column databases.** Spread enormous tables across many servers. Rows are grouped into **partitions** by a partition key and each partition lives on a few servers, so the system keeps writing quickly as you add machines and survives the loss of some. You design tables around the questions you will ask ("all readings for sensor X on day D"), because queries that do not name a partition are slow or not allowed. Example: **Apache Cassandra**. Suits very high write volumes spread across many machines or data centres: event logs, device data, messaging history.

**Time-series databases.** Store **measurements over time**: a metric name, some labels, and a series of (timestamp, value) samples. They are built to ingest many small samples, compress them, and answer questions such as "the rate of orders per second over the last hour, per shop". Example: **Prometheus**, which collects every Brewbase service's `/metrics` (C25).

| Family | Data model | Strength | Brewbase use | Poor fit for |
|---|---|---|---|---|
| Relational (PostgreSQL) | Tables, keys, constraints, SQL, transactions | Correctness, relationships, flexible questions | Orders, inventory, menu | Huge write volumes across many data centres |
| Key-value (Valkey) | Key → value, mostly in memory | Very fast lookups, counters, expiry | Menu cache, rate limits | Questions across many records; the only copy of important data |
| Document (MongoDB) | JSON-like documents in collections | Varied, nested, changing shapes | (Possible: a product catalogue with different attributes per product) | Many relationships between records |
| Wide-column (Cassandra) | Partitioned rows across many servers | Massive write volume, many machines | (Not needed at Brewbase's size) | Ad-hoc questions, small systems |
| Time-series (Prometheus) | Metric + labels + timestamped samples | Monitoring data, rates over time | Metrics from every service | Business records |

**How to choose, as a beginner.** Start with a relational database unless you can name the specific problem it does not solve. Add a specialised store when a real need appears (speed of repeated reads, monitoring data, a scale the relational database cannot reach), and remember that each extra kind of database is another system to run, secure, back up and understand at 3 a.m.

> **What changed: Redis and Valkey (DEP-25).** Redis was for many years open source under a permissive BSD licence. In March 2024 Redis changed the licence of new versions (from 7.4) to source-available licences (RSALv2 and SSPLv1) that restrict offering it as a service. On 28 March 2024 a group of former contributors, under the Linux Foundation, **forked** the last BSD-licensed release (7.2.4) as **Valkey**, which stays under the BSD licence and is compatible with Redis clients and commands. Redis 8 (2025) added the open-source AGPLv3 licence as a further option. For you this means: older guides say "Redis" where many new deployments use Valkey; commands such as `SET`, `GET` and `INCR` are the same; and licence terms are an engineering concern, because they decide whether your company may use a product the way it intends. Brewbase uses Valkey; this programme names both.

### 4.8 Managed databases in the cloud

Running a database server well takes ongoing work: installing and patching, backups and restore tests, replicas and failover, monitoring, disk space, upgrades between major versions. Every major cloud offers PostgreSQL (and other databases) as a **managed service**, for example Amazon RDS for PostgreSQL, Azure Database for PostgreSQL and Google Cloud SQL. The provider runs the servers, applies patches, takes automated backups and can maintain a standby in another data centre. You still own the schema, the queries, the users and their privileges, the connection details and pool sizes, network access rules and the bill. Everything in this lesson, including "connection refused" and "password authentication failed", happens in exactly the same way with a managed database; the difference is that the evidence lives in the cloud console instead of `systemctl`. The cloud courses (C16-C19) set them up.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Database server | A program that owns the data and serves clients over a port | The machine it runs on (also called "the server") |
| Embedded database | Engine running inside the application, data in a file | A small database server |
| Client | Any program that connects to the server (psql, an API, a report tool) | The user's browser (a client of a different server) |
| PostgreSQL / psql | The database server / its command-line client | Two names for the same program |
| Cluster (Ubuntu PostgreSQL) | One server instance and its data directory, e.g. `16/main` | A group of machines (the usual meaning elsewhere) |
| Connection details | Host, port, database, user, password | Only the host name |
| Connection string | All connection details in one URI | A SQL statement |
| Role | PostgreSQL's name for a database user or group | An operating-system user |
| Peer authentication | Trusting the operating-system user on a local socket | Password authentication |
| `pg_hba.conf` | Rules for who may connect, from where, and how they authenticate | `postgresql.conf` (server settings) |
| Least privilege | Each user gets only the rights its job needs | "Least privileged user" meaning a user with no rights |
| `max_connections` | Most connections the server accepts at once (default 100) | Pool size (set in each application) |
| Connection pool | Reusable open connections kept by an application or a pooler | Thread pool |
| Replication | Continuous copying of changes from primary to replicas | Backup |
| Backup | A restorable copy of data at a point in time | Replication, snapshots that were never restored |
| NoSQL | Non-relational data models: key-value, document, wide-column, time-series and others | "No SQL language at all" |
| Valkey | BSD-licensed, Redis-compatible key-value store forked in 2024 | Redis (same commands, different licence and project) |
| Managed database | A database server run for you by a cloud provider | A database with no operations work at all |

## 5. Architecture and working principles

### 5.1 The two designs side by side

```mermaid
%% C01-D12 Embedded database vs database server
flowchart LR
    subgraph EMB["Embedded database (C01-L14)"]
      direction TB
      APP1["One application process<br/>(sqlite3 shell or brewbase-mini v2)"]
      LIB["SQLite library<br/>inside the process"]
      FILE[("brewbase.db<br/>one file on the same disk")]
      APP1 --> LIB
      LIB -- "file reads and writes" --> FILE
    end
    subgraph SRV["Database server (C01-L15)"]
      direction TB
      C1["psql in the VM"]
      C2["orders-api<br/>on another machine"]
      C3["reporting tool<br/>on a laptop"]
      PM["PostgreSQL server<br/>listening on port 5432"]
      AUTH{"pg_hba.conf rules +<br/>user and password"}
      BE["one backend process<br/>per connection"]
      DATA[("data directory<br/>/var/lib/postgresql/16/main")]
      C1 -- "TCP 127.0.0.1:5432" --> PM
      C2 -- "TCP host:5432" --> PM
      C3 -- "TCP host:5432" --> PM
      PM --> AUTH
      AUTH -- "accepted" --> BE
      BE -- "reads and writes" --> DATA
    end
```

*Figure C01-D12: an embedded database (left) is a library and a file inside one application; a database server (right) is a separate service that many clients reach over a port.*

1. **Embedded:** the application calls the SQLite library, which runs inside the same process and reads and writes `brewbase.db` directly. There is no port and no login; whoever can open the file can read it.
2. **Server:** each client opens a TCP connection to port 5432 on the server's host (inside the VM: `127.0.0.1`).
3. The server matches the connection against `pg_hba.conf` and checks the user and password.
4. If accepted, the server starts a backend process dedicated to that client for the rest of the session.
5. The backend runs the client's SQL and reads and writes the data directory. Only the server's processes ever touch those files; clients only ever see query results.

*Alt text: Two side-by-side pictures. On the left, one application process contains the SQLite library and reads and writes a single brewbase.db file directly, with no network. On the right, several clients on different machines (psql, orders-api, a reporting tool) connect over TCP to port 5432 on a PostgreSQL server, which checks each login and starts a backend process per connection before reading and writing its own data directory.*

### 5.2 Following one connection, and where each error comes from

When you run `psql -h 127.0.0.1 -p 5432 -U brewbase -d brewbase`, these steps happen in order. The point of learning them is that **each kind of failure stops the connection at a specific step**, and the error message tells you which:

| Step | What happens | If it fails here | Who produces the message |
|---|---|---|---|
| 1. Name lookup | `-h` is turned into an IP address (C04) | `could not translate host name "..." to address` | Client |
| 2. TCP connect | The client asks the host's operating system for a connection to port 5432 | `Connection refused`: the host answered, nothing listens on that port. A long wait then `timeout expired`: no answer at all (wrong address, machine down, firewall dropping packets) | Operating system |
| 3. Rules check | The server matches the connection in `pg_hba.conf` | `no pg_hba.conf entry for host ...` | PostgreSQL (`FATAL:`) |
| 4. Authentication | Password (or peer) check | `password authentication failed for user "..."`, `Peer authentication failed` | PostgreSQL (`FATAL:`) |
| 5. Database and role | The requested database and role must exist and the role may log in | `database "..." does not exist`, `role "..." does not exist` | PostgreSQL (`FATAL:`) |
| 6. Session | A backend process serves the client | `sorry, too many clients already` if no slots are left | PostgreSQL (`FATAL:`) |
| 7. Queries | SQL runs with the user's privileges | `permission denied for table ...`, `relation "..." does not exist` | PostgreSQL (`ERROR:`) |

The most useful single fact in this table: **if the message contains `FATAL:` or `ERROR:`, your connection reached PostgreSQL**, so the network, the port and the service are fine and you should look at users, passwords, databases and privileges. If it says `Connection refused` or times out, PostgreSQL never saw you, and its log will contain nothing about your attempt; look at the service, the port and the network instead.

### 5.3 Where things live on Ubuntu

| What | Where (PostgreSQL 16 on Ubuntu 24.04) |
|---|---|
| Services | `postgresql` (umbrella unit, shows `active (exited)`) and `postgresql@16-main` (the real server) |
| Configuration | `/etc/postgresql/16/main/postgresql.conf` (settings such as `port`, `listen_addresses`, `max_connections`) and `pg_hba.conf` (who may connect) |
| Data directory | `/var/lib/postgresql/16/main` (never edit these files by hand) |
| Log | `/var/log/postgresql/postgresql-16-main.log` |
| Local socket | `/var/run/postgresql/.s.PGSQL.5432` |
| Overview | `pg_lsclusters` lists version, cluster, port, status, owner, data directory and log file |

Other distributions and the official PostgreSQL packages use different paths. The habits transfer: find the service, the configuration, the data directory and the log.

## 6. Real-world engineering examples

**The 6 a.m. outage after maintenance.** An operations team patches a database host overnight and reboots it. At 6 a.m. the first shops open and every till shows "cannot reach server". The application log is full of `connection refused` to port 5432. Because the message is from the operating system, not PostgreSQL, the on-call engineer checks the service first: it had been started by hand the last time and was never enabled to start at boot. `systemctl enable --now` fixes today; adding "database accepts connections" to monitoring (C25) means tomorrow's problem pages someone at 5 a.m., not 6.

**"Too many clients" after scaling out.** Before a busy promotion a team doubles the number of API servers. Each server's pool allows 20 connections, so the maximum the application can open doubles too, past the database's `max_connections`. Under load some requests fail with `sorry, too many clients already`, although the database's CPU is mostly idle. The fix is arithmetic: pool size × number of copies, for every service, must fit under the limit with room for administrators. Some teams then add a connection pooler so that hundreds of application connections share a few dozen server connections.

**A reporting tool that could delete orders.** A manager's dashboard is configured with the application's database user because "it was quicker". A mistake in a dashboard query (an `UPDATE` pasted instead of a `SELECT`) changes thousands of order rows. Restoring from backup takes the afternoon. Afterwards the team creates a read-only role for reporting and points dashboards at a replica: the same mistake would now fail with `permission denied` and could not touch the primary.

**Choosing a store for the menu cache.** The menu page is the most-requested page and changes a few times a day. Querying PostgreSQL on every view wastes connections. The team caches the rendered menu in Valkey under a versioned key such as `menu:v7` and changes the version whenever the menu changes. PostgreSQL remains the single source of truth; if Valkey is restarted and empty, the next request reloads the menu from PostgreSQL. This is a key-value store doing the job it is good at, and nothing important lives only in it.

## 7. Technical demonstration

Commands run in a terminal in the **Ubuntu 24.04 Desktop VM** unless stated otherwise. Lines starting with `postgres=#` or `brewbase=>` are typed at the `psql` prompt. The lab repeats the core of this demonstration with a checker, so you may read this section first and type along in the lab.

### 7.1 Install PostgreSQL and find it

```bash
sudo apt update
sudo apt install -y postgresql
pg_lsclusters
```

```text
Ver Cluster Port Status Owner    Data directory              Log file
16  main    5432 online postgres /var/lib/postgresql/16/main /var/log/postgresql/postgresql-16-main.log
```

The package `postgresql` is a small "metapackage" that pulls in `postgresql-16` (the server), the client tools and Ubuntu's helper scripts. Installation creates the cluster `16/main` and starts it. Confirm that it is a running service and that it listens only on the loopback addresses:

```bash
systemctl status postgresql@16-main --no-pager
ss -ltn | grep 5432
```

Expected: `Active: active (running)`, and two `LISTEN` lines for `127.0.0.1:5432` and `[::1]:5432`. Nothing listens on `0.0.0.0:5432`, so other machines cannot connect: a safe default.

**Common errors:** `E: Unable to locate package postgresql` means `sudo apt update` was skipped or failed (check the VM's network, C01-L05). `Could not get lock /var/lib/dpkg/lock-frontend` means another installation (often automatic updates) is running; wait a few minutes and try again.

### 7.2 Administer as the superuser, through the local socket

```bash
sudo -u postgres psql
```

```text
psql (16.x (Ubuntu 16.x-...))
Type "help" for help.

postgres=#
```

There was no password prompt: this is peer authentication on the local socket (section 4.3). The version numbers on your screen will be the current Ubuntu 16.x update. Now create Brewbase's user and database:

```sql
CREATE ROLE brewbase WITH LOGIN PASSWORD 'brewbase-lab';
CREATE DATABASE brewbase OWNER brewbase;
```

```text
CREATE ROLE
CREATE DATABASE
```

- `LOGIN` allows the role to connect. A role without `LOGIN` acts as a group that other roles can be members of.
- `OWNER brewbase` makes the application user the owner of its database, so it can create its own tables there without any superuser rights.
- In real life, generate a long random password and keep it in a secrets store; `brewbase-lab` is a lab-only value written down so the lab checker can test it.

Check with `\du` (roles) and `\l` (databases), then leave with `\q`.

### 7.3 Connect as a client and run the same SQL as in SQLite

Copy the lab's SQL file into a work folder (from the lab folder `labs/LAB15_Connect_To_A_Real_Database_Server`) and connect over TCP, the way an application would:

```bash
mkdir -p ~/c01-lab15 && cp files/brewbase_menu.sql ~/c01-lab15/ && cd ~/c01-lab15
psql -h 127.0.0.1 -p 5432 -U brewbase -d brewbase
```

```text
Password for user brewbase:
psql (16.x (Ubuntu 16.x-...))
SSL connection (protocol: TLSv1.3, cipher: TLS_AES_256_GCM_SHA384, compression: off)
Type "help" for help.

brewbase=>
```

Type the password (it is not shown). The prompt ends in `>` rather than `#` because `brewbase` is not a superuser. Ubuntu switches on encrypted connections by default, hence the `SSL connection` line; the protocol and cipher may differ on your VM.

`brewbase_menu.sql` contains the C01-L14 `menu_items` table and its 20 rows in plain SQL. Run it with `\i`:

```text
brewbase=> \i brewbase_menu.sql
psql:brewbase_menu.sql:5: NOTICE:  table "menu_items" does not exist, skipping
DROP TABLE
CREATE TABLE
INSERT 0 20
```

Now the same queries you could run in SQLite:

```sql
SELECT category, count(*) AS items FROM menu_items GROUP BY category ORDER BY items DESC, category;
SELECT item_id, name FROM menu_items WHERE available = 'no' ORDER BY item_id;
```

```text
 category | items
----------+-------
 coffee   |    10
 food     |     5
 tea      |     3
 other    |     2
(4 rows)

 item_id |        name
---------+--------------------
      15 | Mango lassi
      19 | Jalapeño cornbread
      20 | Crêpe with honey
(3 rows)
```

The rows are identical to what `sqlite3` returns for the same file and queries; only the display differs (`psql` draws an aligned table and counts the rows). Accented names survive because the database was created with the `UTF8` encoding (check with `\l brewbase`) and the terminal also uses UTF-8 (C01-L13).

Now see PostgreSQL's stricter rules. Default SQLite accepts the first statement below; both databases reject the second:

```sql
INSERT INTO menu_items VALUES (21, 'Oat flat white', 'coffee', 'three hundred', 'yes');
INSERT INTO menu_items VALUES (22, 'Espresso', 'coffee', 200, 'yes');
```

```text
ERROR:  invalid input syntax for type integer: "three hundred"
ERROR:  duplicate key value violates unique constraint "menu_items_name_key"
DETAIL:  Key (name)=(Espresso) already exists.
```

After the first `ERROR:` line `psql` also prints a `LINE 1:` excerpt of your statement with a `^` marker under the bad value. SQLite stores `'three hundred'` in the `price_cents` column as text without complaint (its `CHECK (price_cents > 0)` even passes, because SQLite treats any text as greater than any number); PostgreSQL refuses it. Both reject the duplicate name (SQLite says `UNIQUE constraint failed: menu_items.name`). Constraint names such as `menu_items_name_key` are generated by PostgreSQL from the table and column names.

Useful `psql` commands to try: `\dt` (tables), `\d menu_items` (columns, types, keys and constraints), `\conninfo` (the connection details in use), `SELECT version();`. Leave with `\q`.

### 7.4 Connection strings and the password file

The same connection as one string:

```bash
psql "postgresql://brewbase@127.0.0.1:5432/brewbase" -c "SELECT count(*) FROM menu_items;"
```

```text
Password for user brewbase:
 count
-------
    20
(1 row)
```

`-c` runs one command and exits, which is how scripts use `psql`. The password was left out of the string on purpose: a password typed on the command line is saved in your shell history and visible to other users in the process list. For repeated use, put it in `~/.pgpass`:

```bash
echo '127.0.0.1:5432:brewbase:brewbase:brewbase-lab' >> ~/.pgpass
chmod 600 ~/.pgpass
psql -h 127.0.0.1 -U brewbase -d brewbase -c "SELECT current_user;"
```

```text
 current_user
--------------
 brewbase
(1 row)
```

No prompt this time. If you skip `chmod 600`, `psql` prints `WARNING: password file "/home/<you>/.pgpass" has group or world access; permissions should be u=rw (0600) or less` and ignores the file. (The lab's cleanup removes these lines again.)

### 7.5 Produce the common errors on purpose

Knowing what each failure looks like **before** an incident is what makes diagnosis fast. With the server running, try a wrong password (type anything at the prompt):

```bash
psql -h 127.0.0.1 -U brewbase -d brewbase -W
```

```text
Password for user brewbase:
psql: error: connection to server at "127.0.0.1", port 5432 failed: FATAL:  password authentication failed for user "brewbase"
```

`-W` forces a password prompt even if `~/.pgpass` has one. The `FATAL:` tells you the connection reached PostgreSQL. The server's log records the attempt, with a `DETAIL` line naming the `pg_hba.conf` rule that matched:

```bash
sudo tail -n 3 /var/log/postgresql/postgresql-16-main.log
```

Leave out `-h` and the connection uses the local socket, where peer authentication applies:

```bash
psql -U brewbase -d brewbase
```

```text
psql: error: connection to server on socket "/var/run/postgresql/.s.PGSQL.5432" failed: FATAL:  Peer authentication failed for user "brewbase"
```

Now stop the server and try again over TCP:

```bash
sudo systemctl stop postgresql
psql -h 127.0.0.1 -p 5432 -U brewbase -d brewbase
pg_isready -h 127.0.0.1 -p 5432
```

```text
psql: error: connection to server at "127.0.0.1", port 5432 failed: Connection refused
	Is the server running on that host and accepting TCP/IP connections?
127.0.0.1:5432 - no response
```

No `FATAL:` this time: the operating system refused the connection because nothing listens on port 5432, and the server's log has no record of your attempt. `pg_isready` is a small tool that only asks "is a server accepting connections there?" and is ideal in scripts and health checks. `systemctl stop postgresql` stops all clusters through the umbrella unit. Start it again and confirm:

```bash
sudo systemctl start postgresql
pg_isready -h 127.0.0.1 -p 5432
```

```text
127.0.0.1:5432 - accepting connections
```

### 7.6 Look at the connection limit

As `brewbase`:

```sql
SHOW max_connections;
SELECT count(*) FROM pg_stat_activity WHERE datname = 'brewbase';
```

```text
 max_connections
-----------------
 100
(1 row)

 count
-------
     1
(1 row)
```

`pg_stat_activity` is a built-in view with one row per server process. The count of 1 is your own `psql` session; open a second terminal with another session and the count becomes 2. In production, a count that climbs steadily towards `max_connections` is an early warning worth an alert (C25).

### 7.7 The other families in miniature (Python, any computer)

You do not need to install MongoDB, Cassandra or Valkey to see how their data models differ from tables. This short Python program (run on Windows with `py families.py`, on macOS or Linux with `python3 families.py`) uses only the standard library to model one key-value pair, one order document and one time series:

```python
import json

# Key-value: one opaque value per key, fetched only by its exact key.
cache = {}
cache["menu:v7"] = json.dumps([{"id": 1, "name": "Espresso", "price_cents": 240}])
cache["ratelimit:203.0.113.9"] = 17
print(cache["ratelimit:203.0.113.9"])

# Document: the whole order, nested lines included, kept together as one JSON document.
order = {
    "order_id": 1042,
    "shop": "Riverside",
    "status": "CONFIRMED",
    "lines": [
        {"item": "Flat white", "qty": 2, "price_cents": 340},
        {"item": "Croissant", "qty": 1, "price_cents": 220},
    ],
}
print(sum(l["qty"] * l["price_cents"] for l in order["lines"]))
print(len(json.dumps(order).encode("utf-8")), "bytes as JSON")

# Time series: (timestamp, value) samples for one named metric with labels.
series = {("orders_total", "shop=Riverside"): [(1794466800, 118), (1794466815, 121), (1794466830, 127)]}
samples = series[("orders_total", "shop=Riverside")]
(t0, v0), (t1, v1) = samples[0], samples[-1]
print((v1 - v0) / (t1 - t0), "orders per second")
```

```text
17
900
180 bytes as JSON
0.3 orders per second
```

**What to notice:**
- The key-value store can answer "what is stored under `ratelimit:203.0.113.9`?" instantly, but has no idea what is inside `menu:v7`; to it the menu is just a string. (`203.0.113.9` is an address reserved for documentation examples.)
- The document holds the order and its lines together, so the total (2 × 340 + 220 = 900 cents) needs no join. The price is copied into each line, which is fine for a historical record but means a menu price change does not update old orders, exactly as you would want.
- The time series stores only numbers at timestamps (`1794466800` is 2026-11-12 07:00:00 UTC in Unix seconds). The useful answer is a **rate**: (127 - 118) ÷ 30 seconds = 0.3 orders per second. Prometheus computes rates like this continuously (C25).

## 8. Hands-on lab

Full lab: [`../labs/LAB15_Connect_To_A_Real_Database_Server/README.md`](../labs/LAB15_Connect_To_A_Real_Database_Server/README.md).

- **Objective:** install PostgreSQL in the VM, create the `brewbase` database and user, recreate the menu table from a plain SQL file and query it with `psql` over TCP. Then run a break script that damages the setup in two ways, diagnose both faults from the error messages and the server's evidence, fix them, verify from the client side and write an incident note.
- **Environment and cost:** your Ubuntu 24.04 Desktop VM (`local-vm`), free, about 60 minutes; about 200 MB of disk for PostgreSQL.
- **Validation:** `bash check.sh` connects exactly as an application would (TCP, user `brewbase`, the lab password), confirms that `SELECT` returns the 20-row menu with accents intact, that `brewbase` is not a superuser, and that your `notes.txt` names both errors. It fails right after the break script and passes once both faults are fixed.
- **Cleanup:** `bash cleanup.sh` drops the database and roles and removes `~/c01-lab15`; PostgreSQL stays installed for later lessons (the README shows how to remove it).

**Browser practice:** this lesson's page has an in-browser SQL runtime with a larger Brewbase sample data set, where you can compare query results and see how an index changes a query plan without installing anything. It complements the lab; it cannot practise server connections.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `connection to server at "127.0.0.1", port 5432 failed: Connection refused` | Server not running, or listening on a different port | `pg_isready`, `systemctl status postgresql@16-main`, `pg_lsclusters` (shows the port), `ss -ltn` |
| `connection to server on socket "/var/run/postgresql/.s.PGSQL.5432" failed: No such file or directory` | Same, through the local socket (no `-h`) | Start the server; check the port in `pg_lsclusters` |
| Long wait, then `timeout expired` | Wrong host, the machine is down, or a firewall drops packets | Check the address (C04); `ping` and firewall rules; on a cloud database, the network access rules |
| `FATAL:  password authentication failed for user "brewbase"` | Wrong password, or the password was changed on the server | Check the configuration the client uses; reset as superuser with `\password brewbase` and update every client that uses it |
| `FATAL:  Peer authentication failed for user "brewbase"` | Local socket used (no `-h`), and no operating-system user of that name | Add `-h 127.0.0.1`, or use `sudo -u postgres psql` for administration |
| `FATAL:  database "brewbase" does not exist` / `role "brewbase" does not exist` | Not created, or a typo | `\l` and `\du` as superuser |
| `FATAL:  no pg_hba.conf entry for host "..."` | Connecting from an address that has no rule | Add a narrow rule in `pg_hba.conf` and reload (C02); never "trust" everything |
| `FATAL:  sorry, too many clients already` | `max_connections` reached | Count connections in `pg_stat_activity` per application; shrink pools or add a pooler; do not just raise the limit |
| `ERROR:  permission denied for table menu_items` | Connected as a user without that privilege | `GRANT` the minimum needed, or use the right user |
| `ERROR:  relation "menu_items" does not exist` | Connected to the wrong database, or the table was never created | `\conninfo`, then `\dt` |
| `ERROR:  invalid input syntax for type integer` | Text sent to a number column (SQLite would have stored it) | Fix the data; PostgreSQL is protecting you |
| `psql` warns `password file ... has group or world access` | `~/.pgpass` is readable by others | `chmod 600 ~/.pgpass` |

**A debugging procedure for "the app cannot reach the database".** Work up the layers from section 5.2 and gather evidence before changing anything:

1. **Read the exact message.** Operating-system message (refused, timeout, name not found) or PostgreSQL message (`FATAL:`, `ERROR:`)?
2. **Is the server running?** `systemctl status postgresql@16-main` and `pg_lsclusters`.
3. **Is it listening where the client is looking?** `ss -ltn | grep 5432`, and compare with the host and port in the client's configuration.
4. **Can you connect from the client's machine with the same details?** `pg_isready -h HOST -p PORT`, then `psql` with exactly the client's host, port, user and database.
5. **What does the server say?** Its log contains every authentication failure, with the matching `pg_hba.conf` line.
6. **Fix one thing, then verify as the client**, with the same command that failed.

**Security mistakes:** letting applications connect as `postgres`; committing connection strings with passwords to Git; opening port 5432 to the internet "temporarily"; adding a `trust` rule to `pg_hba.conf` to make an error go away (it switches authentication off); sharing one database user between all applications, so you cannot tell who did what or revoke one without breaking the rest.

## 10. Best practices

- **One database user per application, with least privilege.** Applications never use the superuser. Reporting and analytics get read-only roles, ideally on a replica.
- **Keep connection details out of code.** Read them from configuration or environment variables; keep passwords in a secrets store; rotate them through a planned change that updates every client at the same time.
- **Listen narrowly.** Expose the database only to the networks and hosts that need it, using `listen_addresses`, `pg_hba.conf` and firewall rules together.
- **Budget connections.** For every service, pool size × number of copies, summed over all services, must stay well under `max_connections`. Monitor the number of connections and alert before the limit.
- **Check health the way clients connect.** A `pg_isready` or a tiny query over TCP is a better health check than "the service unit is active".
- **Replicas for availability, backups for recovery, and restore tests for confidence.** None replaces the others.
- **Know your version.** `SELECT version();` before following any guide; stay on a supported major release and plan upgrades before end of support.
- **Default to a relational database** for business data; add a specialised store (key-value, document, wide-column, time-series) for a named need, and never make a cache the only copy of important data.
- **Check licences** of the databases you adopt (Redis, Valkey, and others have changed); the platform or legal team usually keeps an approved list.

## 11. Knowledge check

1. **(Multiple choice)** Which situation most clearly needs a database server rather than an SQLite file?
   a) A desktop note-taking app storing notes on the user's laptop b) An automated test that creates and throws away a small database c) Three services on different machines writing orders at the same time d) A command-line tool that keeps a local history of its runs
2. **(Practical)** Write the `psql` command that connects to database `inventory` on host `db1.brewbase.internal`, port `5433`, as user `stock_api`. Then write the same details as a connection string without the password.
3. **(Scenario)** An application logs `connection to server at "10.0.2.15", port 5432 failed: Connection refused`. Which layer does this point to, which layers does it rule out, and what are the first two commands you would run on the database host?
4. **(Scenario)** After a colleague's change, the application logs `FATAL:  password authentication failed for user "brewbase"`. Did the connection reach PostgreSQL? What are two likely causes, and how do you fix it without guessing passwords?
5. **(Conceptual)** Why does `sudo -u postgres psql` work without a password, while `psql -U brewbase -d brewbase` (no `-h`) fails with `Peer authentication failed`?
6. **(Calculation)** A database has the default `max_connections` of 100, with 3 reserved for superusers. Brewbase runs 6 copies of `orders-api` with a pool of 15 each, and 2 workers with a pool of 5 each. How many connections can the applications open at most? Will it fit, and how much room is left for administrators and monitoring?
7. **(Conceptual)** Explain the difference between replication and backups, and give one failure that each protects against but the other does not.
8. **(Matching)** Match each need to the best-fitting family (relational, key-value, document, wide-column, time-series): a) CPU and request-rate measurements every 15 seconds from 40 servers; b) a cached copy of the menu that every page view reads; c) orders, payments and stock that must always agree; d) a product catalogue where each product type has different attributes; e) billions of sensor readings per day written across three data centres.
9. **(Conceptual)** A colleague's guide says to install Redis for the Brewbase cache. Explain what Valkey is, why Brewbase uses it, and whether the guide's commands will still work.
10. **(Scenario)** The manager's reporting tool connects as `brewbase`, the application user. Explain the risk and write the SQL that gives the tool its own user that can only read `menu_items`.

Answers with explanations: [`../exercises/L15_answers.md`](../exercises/L15_answers.md)

## 12. Practical assignment

**A read-only user and a connection runbook for Brewbase.** Work in your VM after the lab (before running its cleanup), with PostgreSQL running and the `brewbase` database containing `menu_items`.

**Requirements:**

1. **Read-only role.** As the superuser, create a login role `brewbase_reader` with its own password, allow it to connect to the `brewbase` database and give it `SELECT` on `menu_items` only. Save the SQL you used as `~/c01-lab15/reader.sql`.
2. **Prove it works and prove it is limited.** Connect as `brewbase_reader` over TCP **using a connection string**, run `SELECT count(*) FROM menu_items;`, then try `UPDATE menu_items SET price_cents = 1 WHERE item_id = 1;` and `CREATE TABLE t (x integer);`. Save the commands and their full output in `~/c01-lab15/reader-proof.txt`.
3. **Connection budget.** Brewbase plans 5 copies of `orders-api` and 2 copies of `inventory-api`, plus 3 workers with a pool of 4 each, on a server with `max_connections = 100` (3 reserved for superusers). They want at least 15 connections left for administrators, monitoring and deployments. Calculate the largest pool size per copy that works if `orders-api` and `inventory-api` use the same pool size. Show your working.
4. **Runbook.** Write `~/c01-lab15/runbook.md` (one page at most) titled "Brewbase cannot connect to the database". For each of these messages, give the layer it points to, the evidence commands to run and the fix: `Connection refused`, `timeout expired`, `password authentication failed`, `Peer authentication failed`, `database "brewbase" does not exist`, `sorry, too many clients already`.
5. **Choose a store.** In three sentences in the runbook's last section, say where Brewbase should keep "how many orders were placed per minute, per shop, for the last 30 days, for a dashboard", and why not in the `orders` table's database alone.

**Acceptance criteria:**

- `reader.sql` runs without errors on a fresh lab setup and gives no privilege beyond `CONNECT` on the database and `SELECT` on `menu_items`.
- `reader-proof.txt` shows a connection string (password not in it), the count of 20, and **two** `permission denied` errors.
- The pool-size answer is correct, and the working shows the total connections and the remaining headroom.
- The runbook covers all six messages, places each in the correct layer (operating system/network vs PostgreSQL), and every fix is verified from the client side.
- The store choice names a specific family and gives a reason based on the data's shape or volume.
- When finished, run the lab's `cleanup.sh`, which also removes `brewbase_reader`.

Hints (open only after a real attempt): [`../exercises/L15_hints.md`](../exercises/L15_hints.md) · Reference solution (open last): [`../exercises/L15_solution.md`](../exercises/L15_solution.md)

## 13. Lesson summary

- An **embedded database** (SQLite) is a library and a file inside one application; a **database server** (PostgreSQL) is a separate service that many clients reach over a port, with its own users and permissions.
- Every connection needs **host, port (5432 for PostgreSQL), database, user and password**, given as `psql` flags, environment variables, `~/.pgpass` or a **connection string**. Keep passwords out of code and history.
- `pg_hba.conf` decides how each connection authenticates: on Ubuntu, **peer** on the local socket and **password (scram-sha-256)** over TCP from localhost; by default the server listens only on localhost.
- **`Connection refused` or a timeout** means PostgreSQL never saw the connection: check the service, port and network. **`FATAL:` or `ERROR:`** means it did: check users, passwords, databases and privileges, and read the server log.
- **Least privilege:** applications get their own non-superuser roles; reporting gets read-only roles.
- Each connection is a server process; **`max_connections`** (default 100) limits them, and **pool size × copies** must fit under it. Pools that are too small cause waiting while the database looks idle.
- **Replication** protects against losing a machine; **backups** protect against losing data; only restore tests prove a backup.
- **Key-value** (Valkey/Redis), **document** (MongoDB), **wide-column** (Cassandra) and **time-series** (Prometheus) databases each fit particular jobs; relational is the default for business records. **Valkey** is the BSD-licensed fork of Redis created after Redis's 2024 licence change.
- **Managed databases** remove server operations work but not connection details, users, privileges, pools or costs.

## 14. Further learning

Optional. Our lesson is complete without these.

- [PostgreSQL documentation](https://www.postgresql.org/docs/current/) (PostgreSQL Global Development Group): the tutorial chapter, and the chapters on client authentication (`pg_hba.conf`) and database roles, go deeper into everything in sections 4.3 and 4.4.
- [Red Hat Topics](https://www.redhat.com/en/topics) (Red Hat): short vendor explainers on databases, storage and related infrastructure concepts.
- [Cloud Native Glossary](https://glossary.cncf.io/) (Cloud Native Computing Foundation): plain-language definitions of terms such as scalability, reliability and observability that frame why different databases exist.

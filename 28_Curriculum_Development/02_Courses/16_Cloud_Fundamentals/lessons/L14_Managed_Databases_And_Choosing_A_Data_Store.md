---
id: C16-L14
course: C16
module: C16-M4
title: Managed databases and choosing a data store
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C16-L13]
environment: local-containers
cost: "Free"
tools: ["Docker with the Compose plugin (for the real exercise; an offline simulation fallback needs only Python 3)", "PostgreSQL client tools inside the containers (psql)", "Bash"]
diagrams: [C16-D12]
labs: [C16-LAB14]
deprecations: [DEP-25]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Managed databases and choosing a data store

## 1. Lesson introduction

On a Saturday morning the queue at a Brewbase shop is out of the door, and the machine that hosts the database dies. If Brewbase runs the database on one VM, every order since the last backup is gone, the shop writes orders on paper, and an engineer spends a morning rebuilding. If Brewbase runs the database with a second copy in another availability zone, the system notices, promotes the copy and carries on in under a minute, perhaps losing the last few seconds of orders. Which of these two you get is a design decision you make in advance, and the difference has a name and a price.

Databases are where cloud choices have the biggest consequences: they hold the data that cannot be recreated, they are hard to move, and they tempt teams into either doing too much themselves (patching, backing up and failing over by hand) or buying more service than they need. This lesson gives you two skills. The first is to **choose a data store** for each kind of Brewbase data: relational, key-value, document, wide-column, in-memory or analytical, and to know what a managed service does for you and what stays your responsibility. The second is to **measure** what replication really costs: you will build a primary and a replica, kill the primary, promote the replica, and count the orders lost and the seconds of outage. Those two numbers are the RPO and RTO that every availability promise is made of.

**The problem this lesson solves:** you must pick where Brewbase's data lives and how it survives a failure, and you want numbers instead of marketing words like "highly available".

## 2. Prerequisites

- C16-L13 completed: block storage for database files, snapshots, durability versus availability, replication across zones.
- Basic SQL from C02 or the databases course: `INSERT`, `SELECT`, primary keys.
- Containers at the level of "start with Docker Compose" (a short refresher is given in the lab); the offline simulation path needs only Python.

**Self-check.** Try these before reading on.

1. A snapshot of a database volume is taken while the database is busy. Why might it not be a clean backup? (Answer: it is crash-consistent: files copied at one instant, possibly in the middle of transactions; the database must run recovery to open it, and a database-aware backup method is safer.)
2. What does "RPO" ask? (Answer: how much data, measured in time, you can afford to lose; the recovery point objective.)
3. What does "RTO" ask? (Answer: how long the service may be down before it must be restored; the recovery time objective.)

## 3. Learning objectives

After this lesson you will be able to:

1. List the operational tasks a managed relational database takes over and those that stay with the customer.
2. Compare relational, key-value, document, in-memory and analytical stores for Brewbase's data.
3. Build a primary and streaming replica, promote the replica and measure the data lost and time taken.
4. Explain synchronous standby versus asynchronous read replica in terms of RPO and read scaling.

**How you will know:** you have two result files, one for asynchronous and one for synchronous replication, with measured lost orders and failover seconds, and a comparison that explains the difference in RPO, RTO, latency and read scaling, ending with a recommended topology for Brewbase.

## 4. Conceptual explanation

### 4.1 Six kinds of data store

No single database is best at everything. The kinds below differ in how they model data and what they are good at.

| Kind | Data model | Strong at | Weak at | Examples (illustrative) | Brewbase use |
|---|---|---|---|---|---|
| Relational | Tables, rows, SQL, transactions, joins, constraints | Correctness of related data; ad hoc queries; ACID transactions | Horizontal write scaling across many machines | PostgreSQL, MySQL, SQL Server | Orders, customers, inventory: the system of record |
| Key-value | A key maps to a value | Very fast lookups by key; massive scale; simple operations | Queries other than by key | DynamoDB-style services, Cloud Bigtable-style stores in simple use | Sessions, idempotency keys, per-device state |
| Document | JSON-like documents with flexible fields | Flexible schemas; reading a whole nested object at once | Complex multi-document transactions and joins | MongoDB-compatible services, Firestore-style stores | Product catalogue with varied attributes |
| Wide-column | Rows with many sparse columns, partitioned by key | Very high write volume and time-series-like access at huge scale | Flexible queries; needs access patterns known in advance | Cassandra-style stores | Event streams at scale (not needed at Brewbase's size) |
| In-memory cache | Key-value kept in RAM | Microsecond reads; counters; short-lived data | Capacity (RAM is expensive); durability is optional | Valkey, Redis-compatible services | Menu cache, rate-limit counters |
| Analytical warehouse | Columnar tables optimised for scanning and aggregating | Sums and averages over millions of rows | Many small single-row writes | Managed warehouse services | Sales reports for managers |

On Redis versus Valkey: Redis changed its licence in 2024 (to source-available terms for newer releases) and the community responded with a fork, Valkey, under the BSD licence; Redis 8 later added an AGPLv3 option (DEP-25). Both speak the same protocol for learning purposes, and providers' managed "Redis-compatible" services now often run Valkey. Check which one your provider or distribution ships and what its licence means for you.

The default for a system of record is **relational**, because correctness of orders and stock matters more than raw scale, and because PostgreSQL scales a long way. Reach for the others when a specific access pattern or scale demands it, and prefer to add them beside the relational core, not instead of it. "Which database is trendy" is not a requirement.

### 4.2 What "managed relational database" means

A managed relational database service (for example Amazon RDS, Azure Database for PostgreSQL, Google Cloud SQL, and their relatives) runs a standard database engine for you. The provider operates the machine and the routine work; you operate the data and the access. The split is a **shared responsibility** line (C16-L02) drawn through the database.

| Task | Self-managed on a VM | Managed service |
|---|---|---|
| Provision hardware and the operating system | You | Provider |
| Install and patch the database engine and OS | You | Provider (within maintenance windows you configure) |
| Take backups and keep them | You (scripts, storage, retention) | Provider (automated backups with a retention period you set) |
| Point-in-time recovery (restore to a chosen second) | You (continuous WAL archiving, tested restores) | Provider feature (you choose the time and run the restore) |
| High availability: a standby in another zone and automatic failover | You (replication, monitoring, promotion, endpoint switch) | Provider option (multi-zone standby; you switch it on and pay for it) |
| Read replicas | You | Provider option |
| Monitoring of host, storage and basic engine health | You | Provider (basic metrics; you add alerts) |
| Encryption at rest and in transit | You | Provider option; you must require TLS from clients |
| **Schema design, indexes and queries** | You | **You** |
| **Connection management and pooling** | You | **You** |
| **Users, passwords and network access (who may connect)** | You | **You** |
| **Choosing size, storage and cost** | You | **You** |
| **Major version upgrade planning and testing** | You | **You** (the provider offers the tools; the risk is yours) |
| **Testing restores** | You | **You** (a backup you never restored is a hope) |
| Root access to the OS or superuser access to the engine | Yes | Usually no; a limited administrative role and a set of supported settings |

The bold rows are what stays with you, which is why a managed database does not remove the need for a database-aware engineer. The last row is also the main trade-off: you give up some control (some extensions, some settings, filesystem access) in exchange for not running the platform. Self-managing on VMs still makes sense when you need an unsupported extension, unusual tuning, specific costs at large scale, or you must run in a place without the service, but it should be a deliberate choice, since every task in the table's first column becomes your night-time on-call.

### 4.3 Backups, point-in-time recovery and high availability are three different things

- **Backups** are copies of the data from the past. They protect against deletion, corruption and bad deployments. They do not keep the service running during a failure.
- **Point-in-time recovery (PITR)** combines a base backup with a continuous archive of the changes (in PostgreSQL, the write-ahead log, WAL). It lets you restore to a moment, for example "one minute before the faulty script ran". It also does not keep the service running; it recreates a database at a chosen time.
- **High availability (HA)** is a live second copy that takes over when the first fails, so the service continues. It does **not** protect against a bad `DELETE`, because the deletion is replicated to the copy within moments.

A real design has all three: HA for machine and zone failures, backups and PITR for human and software errors, and a tested restore procedure for both (C16-L22).

### 4.4 How streaming replication works

PostgreSQL writes every change first to the **write-ahead log (WAL)**, a sequential log of changes, before it changes the data files. A standby server connects to the primary and receives that WAL stream; it **replays** the changes onto its own copy of the data. A standby that is accepting read-only queries while replaying is a **hot standby**. The standby can be promoted to a primary: it stops replaying, becomes writable and starts a new timeline.

The key choice is when the primary tells the client "committed":

- **Asynchronous replication** (the default): the primary reports commit as soon as its own WAL is safely written locally and **does not wait** for the standby. Commits are fast. If the primary dies before some WAL has reached the standby, those commits exist nowhere else: they are **lost** after promotion. The data loss is bounded by the replication lag at the moment of failure, roughly lag x write rate.
- **Synchronous replication**: the primary waits until the standby confirms that it has received (or flushed, or applied, depending on the setting) the WAL before reporting commit. No committed order is lost when the primary fails (RPO is close to zero), at the cost of extra latency on every commit (at least the network round trip to the standby) and a risk: if the standby becomes unreachable, commits **wait**, so the service stalls unless the configuration lets the primary continue without it. Synchronous replication across zones in one region is common; across distant regions the latency is usually unacceptable.

Diagram C16-D12 shows the topologies.

```mermaid
%% C16-D12 Primary standby and read replica topologies
%% Used in: C16-L14. Alt text: A database primary in zone A receives writes from orders-api. It sends changes synchronously to a standby in zone B, which is used only for failover and so protects against losing committed orders, and asynchronously to a read replica that serves reporting reads and may lag behind. On failure the standby is promoted and the connection endpoint moves to it.
flowchart TB
    API["orders-api<br/>writes and reads"]
    REP["Reporting queries<br/>(managers' sales view)"]
    subgraph ZA["Availability zone A"]
        P[("Primary<br/>accepts writes")]
    end
    subgraph ZB["Availability zone B"]
        S[("Standby<br/>no client reads<br/>promoted on failure")]
    end
    subgraph ZC["Zone B or C, or another region"]
        R[("Read replica<br/>read only, may lag")]
    end
    API -->|"writes via the endpoint name"| P
    P ==>|"synchronous: commit waits for standby<br/>RPO close to zero, adds latency"| S
    P -.->|"asynchronous: does not wait<br/>RPO greater than zero"| R
    REP -->|"reads"| R
    S -.->|"promotion: the endpoint name now points here"| API
```

*Figure 12. Primary, standby and read replica topologies (C16-D12). The standby is a synchronous copy for failover; the read replica is an asynchronous copy for reads and may lag.*

How to read it:

1. `orders-api` writes to the primary in zone A through an endpoint name, not a machine address.
2. The primary streams changes **synchronously** to the standby in zone B: a commit waits for the standby, so RPO is close to zero, and commit latency increases.
3. The primary also streams **asynchronously** to a read replica that serves reporting queries; it may lag, so reads from it can be slightly stale and a failure can lose changes that it had not received.
4. On failure of the primary, the standby is promoted and the endpoint name now points to it, so the application reconnects without a configuration change.

**Alt text:** A database primary in zone A receives writes from orders-api. It sends changes synchronously to a standby in zone B, which is used only for failover and so protects against losing committed orders, and asynchronously to a read replica that serves reporting reads and may lag behind. On failure the standby is promoted and the connection endpoint moves to it.

### 4.5 Standby versus read replica: two different jobs

| | Multi-zone standby (HA) | Read replica |
|---|---|---|
| Purpose | Survive failure of the primary or its zone | Offload reads; reporting; a copy in another region |
| Replication | Synchronous in managed services (as documented by the providers) | Usually asynchronous |
| Serves reads while healthy | Often not (in some services it is a hot standby you cannot query) | Yes |
| After a primary failure | Promoted automatically, endpoint switches | Can be promoted by hand, but may be missing recent commits |
| RPO | Near zero | Greater than zero; depends on lag |
| Cost | A second instance, you do not use it for reads | A second instance that you do use |

Both can exist for one database. Provider features and names differ (some offer a readable standby, some use shared storage rather than log shipping), so check the current documentation of your provider; the lab teaches the underlying mechanism.

## 5. Architecture and working principles

### 5.1 RPO and RTO as measurements, not wishes

**RPO** is the amount of data you can lose, expressed as time: "no more than 5 seconds of orders". **RTO** is the time the service may be unavailable: "back within 2 minutes". They are business requirements that the architecture must meet and that you can **measure** in a test.

- **Measured RPO (lost orders).** Count the orders the customer was told were saved (acknowledged) and compare with what exists after failover. Lost orders divided by the order rate gives the lost time window. For asynchronous replication it is about the lag at the moment of failure; for synchronous replication it should be zero.
- **Measured RTO (failover seconds).** Time from the first failed write to the first successful write on the new primary. It is the sum of **detection** (how long before something decides the primary is dead, often a health-check interval times a failure count), **promotion** (the standby finishes replay and becomes writable, usually seconds), and **reconnection** (clients and connection pools discover the new primary: DNS caching, existing connections that must be torn down, pool retries).

Example: detection 5 s + promotion 2 s + reconnection 3 s = 10 s of refused orders. At 40 orders per second that is 400 orders that the customer sees fail (not lost silently: the customer sees an error and can retry), which is a different thing from lost acknowledged orders. Both matter, and they are separate numbers. Managed multi-zone services typically document failover in the range of tens of seconds to a few minutes; check the current documentation and SLA of your provider, since figures differ by engine and configuration and are not guarantees.

### 5.2 Why asynchronous loses orders: a worked example

Suppose the primary acknowledges orders at 40 per second and the replica receives each change 250 ms after the primary wrote it (the lag). When the primary fails at time T, the replica holds all changes written before T - 250 ms. The orders acknowledged in the last 250 ms are missing: 40 x 0.25 = 10 orders. With jitter in the lag the real number is near that; the lab's simulation with a +-50 percent jitter and a fixed seed reports 11. If the lag grows to 1 second at 100 orders per second, the expected loss is 100 orders (the simulation reports 94 with its jitter). The rule of thumb **lost orders = write rate x lag at failure** is the intuition to keep, and it explains why monitoring replication lag is a reliability signal, not a performance detail.

With synchronous replication each commit waits for the standby's confirmation, so an acknowledged order is always on the standby: lost orders = 0. The price is added latency (at least one network round trip per commit, about 1 to a few milliseconds between zones in one region, but this depends on the provider and region) and the stall risk if the standby is unreachable.

### 5.3 Connection limits and pooling

Every PostgreSQL client connection is served by a backend process that uses memory (megabytes) and a slot in `max_connections` (often 100 by default in a plain installation; managed services set a default based on instance size). Opening a connection is expensive (TCP, TLS, authentication, process start). Applications that open a connection per request, or that scale out to many instances each with a large pool, can **exhaust** the server: new clients receive errors such as "too many clients already" even though the CPU is idle. C16-L15 practises diagnosing this.

Mitigations: a **connection pool** in the application with a sensible maximum (the sum across all instances must stay below the server limit with headroom); a **pooler** between applications and database (PgBouncer is a common open-source choice, and providers offer managed poolers or proxies); short transactions; and monitoring of connection count against the limit. Pools also matter for failover: a pool holding connections to the old primary must detect and discard them quickly, so set connection timeouts and validation.

### 5.4 Managed cache and message brokers

Brewbase also uses a cache and a queue (Brewbase reference application). Managed versions exist for both: a managed Valkey- or Redis-compatible cache (RAM-priced, with optional replication and persistence; treat it as a cache that can be lost, with the database as the source of truth) and a managed message broker (RabbitMQ- or Kafka-compatible services, or the provider's native queues and topics). The decision rule is the same as for databases: the provider runs the platform, you own the data model, access and cost, and you should still test what happens when a node fails. The lab does not run them; they appear again in later lessons and in C26.

### 5.5 Self-managed on a VM or managed service?

| Consideration | Self-managed on VMs | Managed service |
|---|---|---|
| Operational effort | High: patching, backups, failover, monitoring | Lower; you still manage data and access |
| Control | Full: extensions, settings, OS | Limited to the supported set |
| Cost at small scale | VM plus your time; can be cheaper in cash, more expensive in people | Higher unit price, lower people cost |
| Cost at large scale | Can be lower | Price scales with size and options (multi-zone roughly doubles the instance cost) |
| Portability | High | Engine is standard; surrounding features and tooling are provider-specific |
| Failure recovery | You build and rehearse it | Provider mechanisms; you rehearse your use of them |

A sound default for a small team is a managed service with multi-zone enabled for production, a single instance for development, and a documented exit path (logical dumps, standard engine).

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named company.

**The replica promoted too eagerly.** During a short network glitch the monitoring script promoted the replica while the old primary was still accepting writes. Two servers accepted orders for several minutes (a "split brain"), and the data had to be reconciled by hand. Failover needs fencing: make sure the old primary can no longer accept writes before the new one does. Managed services do this for you; hand-built systems must design it.

**The read replica used for failover.** A team called their asynchronous read replica "our HA". After a primary failure they promoted it and found the last 40 seconds of orders missing because the lag had grown under load. The monitoring that would have shown it was replication lag.

**The pool that multiplied.** An API with a pool of 20 connections was scaled from 3 to 30 instances during a promotion, requesting 600 connections from a database that allows 100. New orders failed with "too many clients" while CPU was near idle. A pooler and a per-instance limit based on the server limit fixed it.

**The backup nobody had restored.** A database was backed up nightly for two years. When a restore was finally needed, the backup was missing a role and the restore took five hours. A quarterly restore drill with a timer would have found it earlier (C16-L22).

**The wrong store.** A team put order history in a key-value store because "it scales", then needed reports by date range and customer. They rebuilt a query layer by hand. A relational database with an index and a warehouse for reporting would have met the need with less code.

## 7. Technical demonstration

### 7.1 The model: two runs of the replication simulator

These commands were run by the authors (Python 3, no Docker). They show the arithmetic of section 5.2 and are what the lab's offline path uses.

```bash
python3 files/replsim.py --mode async --rate 40 --lag-ms 250 --fail-at 10
python3 files/replsim.py --mode sync  --rate 40 --rtt-ms 2   --fail-at 10
```

```text
MODE=async                          MODE=sync
ORDERS_ACKNOWLEDGED=400             ORDERS_ACKNOWLEDGED=400
LOST_ORDERS=11                      LOST_ORDERS=0
FAILOVER_SECONDS=10.0               FAILOVER_SECONDS=10.0
ORDERS_REFUSED_DURING_FAILOVER=400  ORDERS_REFUSED_DURING_FAILOVER=400
ACK_LATENCY_MS=0.0                  ACK_LATENCY_MS=2.0
SOURCE=simulation                   SOURCE=simulation
```

Read it as: in the asynchronous run 11 acknowledged orders were missing on the replica (about rate x lag = 10, plus jitter); in the synchronous run none were, but every acknowledgement took 2 ms longer. In both runs the failover (5 s detection + 2 s promotion + 3 s reconnection) refused 400 orders, which customers would see as errors. The model's lag and timing values are assumptions you can change; it is not a measurement of PostgreSQL.

### 7.2 The real thing: replication with Docker Compose (commands not run by the authors)

The next commands are the lab's real exercise. They use the official `postgres` image; no Docker was available on the authoring machine, so the Compose file and scripts have been syntax-checked only and may need small fixes on a first run. Expected outputs below describe what PostgreSQL's documentation says should happen.

```bash
docker compose up -d
docker compose exec -T primary psql -U postgres -d brewbase -c "SELECT application_name, state, sync_state FROM pg_stat_replication"
```

```text
 application_name |   state   | sync_state
------------------+-----------+------------
 replica1         | streaming | async
```

`pg_stat_replication` is a view on the primary that lists connected standbys; `streaming` means the standby is receiving WAL; `async` means commits do not wait for it. The replica was created by `pg_basebackup -R`, which copies the primary's data directory and writes `standby.signal` and the connection settings so the new server starts as a standby.

```bash
docker compose exec -T replica psql -U postgres -c "SELECT pg_is_in_recovery()"
```

```text
 pg_is_in_recovery
-------------------
 t
```

`t` (true) means the server is a standby: it is replaying WAL and accepts only read-only queries. Attempting an `INSERT` there fails with an error that the transaction is read-only.

### 7.3 Create lag, crash the primary, promote

```bash
docker compose pause replica       # freeze the standby: it stops receiving WAL, the primary keeps committing (async)
sleep 5
docker compose kill primary        # abrupt loss of the primary
docker compose unpause replica
docker compose exec -T replica psql -U postgres -c "SELECT pg_promote()"
```

```text
 pg_promote
------------
 t
```

`pause` freezes the container so the replica stops receiving changes, which is a reliable way to create lag on a laptop where the network is too fast to show any. `kill` ends the primary immediately (a graceful `stop` would give it time to ship its last WAL to the standby and hide the effect). `pg_promote()` (PostgreSQL 12 and later) makes the standby writable. The writer script keeps trying both servers; after promotion it succeeds on the replica. `measure.sh async` then compares every acknowledged id with the rows present on the new primary and reports the missing ones, and the time between the first failed insert and the first acknowledged insert on the replica.

### 7.4 Make the standby synchronous and repeat

```bash
docker compose exec -T primary psql -U postgres -c "ALTER SYSTEM SET synchronous_standby_names = 'replica1'"
docker compose exec -T primary psql -U postgres -c "SELECT pg_reload_conf()"
```

`synchronous_standby_names` names the standbys (by their `application_name`) whose confirmation a commit waits for; with the default `synchronous_commit = on` a commit returns after the standby has flushed the WAL. During the pause the writer stalls because the commit waits for a standby that is not answering, which is the stall risk of section 4.4. After failover, `LOST_ORDERS` should be 0.

### 7.5 Comparing with a managed multi-zone database

Provider documentation (check the current pages for AWS RDS Multi-AZ, Azure Database for PostgreSQL high availability and Google Cloud SQL high availability) describes a standby in another zone with synchronous replication of storage or log, automatic failover and a stable endpoint name that is re-pointed, and quotes failover times that depend on the engine and configuration. Read the exact promise and the SLA, and compare it with your measured numbers in your comparison file. Do not assume that the figures from your laptop transfer to a provider: networks, detection intervals and DNS behaviour differ.

## 8. Hands-on lab

**Lab C16-LAB14: Replicate, fail over and measure PostgreSQL** (about 135 minutes in total with this lesson; `partial` automation). The real exercise uses Docker Compose with two PostgreSQL containers; because it needs Docker and was not run by the authors, an **offline simulation path** is provided as a fallback and as a cross-check. You will:

1. Run `setup.sh` (starts the Compose environment if Docker is available) and look at the replication state.
2. Run the writer, create lag by pausing the replica, kill the primary, promote the replica and measure with `measure.sh async`.
3. Switch the standby to synchronous and repeat; measure with `measure.sh sync`.
4. Or use `replsim.py` to produce both result files and explore how lag and write rate change the loss.
5. Write `comparison.md` (Measured, Managed service promise, Conclusion) and run `check.sh`.

Full instructions, expected output and cleanup are in `labs/LAB14_Replicate_Fail_Over_And_Measure_PostgreSQL/README.md`.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Calling an asynchronous read replica "high availability" | It may lack the latest commits and is not promoted automatically | Use a synchronous standby for HA; use read replicas for reads |
| Believing HA protects against a bad `DELETE` | Replication copies the deletion within moments | Add backups and point-in-time recovery, and test restores |
| Never testing failover | The first time is during an outage | Rehearse failover on a schedule and record RTO and lost orders |
| Measuring only failover time | Lost acknowledged orders are a separate number | Measure both: RPO (lost orders) and RTO (seconds refused) |
| Synchronous replication across distant regions | Round trip latency on every commit | Synchronous across zones; asynchronous across regions |
| Promoting the standby while the old primary still accepts writes | Split brain: two writers | Fence the old primary first; use a managed service or a proper failover manager |
| Application pointed at the primary's machine address | After failover the address is wrong | Use an endpoint name that moves, and short DNS caching or a proxy |
| Pool of 20 per instance times 30 instances | Exceeds the server's connection limit | Size pools from the server limit; use a pooler; alert on connection count |
| Replication lag not monitored | It is the live value of your RPO | Alert on lag in seconds and bytes |
| Self-managing without a restore drill | Backups unproven | Time a restore each quarter |
| Treating the cache as a database | It can be flushed or lost | Keep the source of truth in the database; rebuild the cache from it |
| Believing the laptop numbers are the provider's numbers | Different networks and detection | Use them for understanding; read the provider's documented behaviour |

## 10. Best practices

- **Start from requirements.** Write the RPO and RTO for Brewbase orders first (for example RPO under 5 seconds, RTO under 2 minutes), then choose a topology that measurably meets them.
- **Use a relational database as the system of record** unless a concrete access pattern needs something else, and add specialised stores beside it.
- **Prefer a managed service** with multi-zone enabled in production; keep a documented exit path (standard engine, logical dumps).
- **Use an endpoint name, not an address**, and keep clients ready for reconnection (timeouts, retries with backoff, validated pools).
- **Monitor** replication lag, connection count versus the limit, storage, and the age of the last successful backup.
- **Separate jobs:** a synchronous standby for failover, read replicas for reads and reporting.
- **Practise failure:** kill the primary in a test environment regularly and write down the numbers.
- **Require TLS and least privilege** for database clients (C16-L15 and C16-L16).
- **Estimate the cost of redundancy:** a multi-zone standby roughly doubles the instance cost; make that an explicit decision.

## 11. Knowledge check

Answers are in `exercises/L14_answers.md`.

1. **Multiple choice.** Which task stays with the customer even on a fully managed relational database? (a) Patching the database engine. (b) Designing indexes and queries. (c) Replacing failed hardware. (d) Running the failover.
2. **Multiple choice.** A primary uses asynchronous replication and fails. Which statement is true? (a) No committed order can be lost. (b) Orders committed shortly before the failure may be missing on the replica. (c) The replica is already writable. (d) Backups are no longer needed.
3. **Conceptual.** Explain in three sentences the difference between a multi-zone synchronous standby and a read replica, covering purpose, RPO and what each serves while healthy.
4. **Scenario.** The primary acknowledges 80 orders per second and the replica lags by 400 ms when the primary fails. Estimate the acknowledged orders missing after promotion, show the calculation, and say what monitoring would have warned you.
5. **Scenario.** Failover detection takes 6 s, promotion 3 s and reconnection 7 s, at 50 orders per second. Compute the failover time and the number of orders customers see fail. State why this number is different from lost orders.
6. **Practical.** Write the PostgreSQL statements (or describe them) to check that a standby is streaming and to make it synchronous. What happens to commits if the synchronous standby stops responding, and what would you decide for Brewbase?
7. **Conceptual.** Choose a store type for each: orders, user sessions, the menu cache, nightly sales reports, product catalogue with varying attributes. Justify each in one sentence.
8. **Scenario.** An API deployment scales from 4 to 25 instances, each with a pool of 10, against a database with `max_connections = 100`. Predict what happens, name the evidence, and give two fixes.

## 12. Practical assignment

**Assignment: a failover test report for Brewbase orders.**

1. Run the failover test in **both** modes using the Compose path if you can, or the simulation path otherwise, and produce `results-async.txt` and `results-sync.txt` (the lab scripts write them).
2. Run at least **three** variations and record them in a table: a different write rate, a different pause time (or simulated lag), and one more of your choice (for example a longer detection time). For each, give lost orders and failover seconds.
3. Write `comparison.md` with the headings `## Measured`, `## Managed service promise` and `## Conclusion`. In the middle section cite one provider's documentation for multi-zone database failover (URL and the date you read it) and quote or paraphrase what it says about replication type and failover time, or say that you could not check it.
4. Add `topology-recommendation.md`: a one-page recommendation for Brewbase production that names the topology (standby, read replica or both), the RPO and RTO you propose, the monitoring signals, and what you would test each quarter.

**Acceptance criteria (testable):**

- `bash check.sh` prints only `PASS` lines.
- The synchronous results show `LOST_ORDERS=0`; the asynchronous results show a lost-order number consistent with write rate x lag (state the lag you used or measured).
- The variation table has at least three rows with both numbers and an explanation of what changed.
- `comparison.md` contains a dated source or an explicit statement that it could not be checked, and uses RPO and RTO correctly.
- `topology-recommendation.md` proposes concrete RPO and RTO values and at least three monitoring signals.

Hints are in `exercises/L14_hints.md`; the reference solution is in `exercises/L14_solution.md`.

## 13. Lesson summary

- Choose the data store by access pattern: relational for the system of record, key-value and cache for fast lookups, document for flexible records, wide-column for huge write volumes, warehouse for analytics.
- A managed relational database takes over provisioning, patching, backups, point-in-time recovery, failover and basic monitoring; schema, queries, connections, access, restores and cost stay with you.
- Backups protect against mistakes, replication protects against machine and zone failures, and neither replaces the other.
- Streaming replication ships the write-ahead log to a standby; asynchronous replication loses about write rate x lag at failure, synchronous replication loses none but adds commit latency and can stall.
- A synchronous standby is for failover; a read replica is for reads and may lag.
- RPO is measured as lost acknowledged orders and RTO as seconds of refused writes (detection plus promotion plus reconnection).
- Connection limits are a hidden capacity limit; use bounded pools or a pooler and watch the count.
- Rehearse failover and write the numbers down; do not trust marketing words.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the reliability pillar covers replication, failover and recovery objectives.
- [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) (Amazon Web Services): RPO and RTO strategies that apply to any cloud.
- [The System Design Primer](https://github.com/donnemartin/system-design-primer) (Donne Martin, community): free notes on replication, failover and choosing data stores.
- [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) (Amazon Web Services): articles on operating reliable systems, including failure handling.

---
id: C26-L18
title: "Operating stateful distributed systems"
course: C26
module: C26-M4
lesson_number: 18
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 130
---

## 1. Lesson introduction

Stateless services are easy to scale and update — replace them, restart them, roll them back. Stateful systems are not: a PostgreSQL primary mid-upgrade, a Kafka cluster mid-rebalance, or a schema migration running on a live table are all operations where a mistake causes data loss or prolonged downtime. This lesson teaches the operational discipline for three critical activities: rolling upgrades with version skew management, expand-and-contract schema migrations that allow zero-downtime deploys, and Jepsen-style testing to verify distributed system correctness under failure.

## 2. Prerequisites

- C26-L04: Consensus, quorums and coordination
- C26-L03: Replication and consistency models
- C26-L13: Databases under load

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Plan a rolling upgrade for a stateful cluster (Kafka, etcd) with safe version skew windows
2. Design and execute an expand-and-contract schema migration with zero downtime
3. Explain what Jepsen tests verify and interpret their output
4. Apply the operational safety checklist for stateful changes

## 4. Conceptual explanation

### Rolling upgrades for stateful clusters

A rolling upgrade replaces cluster members one at a time — upgrade one node, verify it is healthy, upgrade the next. The goal: zero downtime and no data loss.

**Version skew:** During a rolling upgrade, old and new versions co-exist. The system must handle requests from both. Version skew window = the time between upgrading the first and last node.

**Kafka rolling upgrade (N-node cluster):**

```
Kafka rolling upgrade protocol:
1. Check all brokers healthy: kafka-broker-api-versions.sh
2. Upgrade broker 0 (stop, update, start)
   - Partitions on broker 0 fail over to other brokers (ISR handles this)
   - Verify broker 0 is in ISR for all partitions before proceeding
3. Upgrade broker 1
4. Upgrade broker 2
5. Update inter.broker.protocol.version and log.message.format.version (after all nodes upgraded)
   - These cannot be changed mid-upgrade (version skew window is closed)
6. Verify: kafka-topics.sh --describe to confirm all partitions have ISR == replicas
```

**etcd rolling upgrade:**

```
etcd rolling upgrade protocol:
1. etcdctl endpoint health (all 3 must be healthy)
2. Find the leader: etcdctl endpoint status
3. Upgrade followers first (never upgrade the leader first — triggers unnecessary re-election)
4. After all followers are upgraded, upgrade the leader last
   - Leader step-down: etcdctl move-leader (optional but cleaner)
5. Verify: etcdctl endpoint health after each step
```

**CloudNativePG rolling upgrade (PostgreSQL):**

CloudNativePG automates PostgreSQL rolling upgrades. For a minor version upgrade (e.g., 16.1 → 16.4):

```yaml
# Update the image version in the Cluster spec
spec:
  imageName: ghcr.io/cloudnative-pg/postgresql:16.4

# CNPG performs:
# 1. Update replicas first (one at a time, waiting for health before proceeding)
# 2. Promote one replica to primary
# 3. Update the original primary (now a replica)
```

### Expand-and-contract schema migrations

A naive schema migration (ALTER TABLE ADD COLUMN NOT NULL; rename a column; drop a column) requires downtime because the old application code and the new application code must both work during the deployment window.

The **expand-and-contract** pattern performs migrations in three phases:

**Phase 1: Expand** (backward compatible — both old and new code work)

```sql
-- Add the new column as nullable (old code ignores it; new code writes to it)
ALTER TABLE orders ADD COLUMN customer_email VARCHAR(255);

-- If renaming a column: add the new column, keep the old one
ALTER TABLE orders ADD COLUMN store_ref_id INT;  -- new name
-- old code uses: store_id; new code uses: store_ref_id
```

**Deploy new code** — new code reads from both old and new column; writes to both.

**Phase 2: Migrate** (backfill historical data)

```sql
-- Backfill in small batches to avoid locking the table
-- (not a single UPDATE — it would lock all rows)
DO $$
DECLARE
    batch_id BIGINT := 0;
    max_id BIGINT;
    batch_size INT := 1000;
BEGIN
    SELECT MAX(id) INTO max_id FROM orders;
    WHILE batch_id < max_id LOOP
        UPDATE orders
        SET customer_email = customer_lookup.email
        FROM customer_lookup
        WHERE orders.id > batch_id
          AND orders.id <= batch_id + batch_size
          AND orders.customer_id = customer_lookup.id
          AND orders.customer_email IS NULL;

        batch_id := batch_id + batch_size;
        PERFORM pg_sleep(0.01);  -- yield to other transactions
    END LOOP;
END $$;
```

**Phase 3: Contract** (after old code is fully replaced)

```sql
-- Once all code uses the new column and backfill is complete:
-- Make the column NOT NULL (verify no NULLs first)
ALTER TABLE orders ALTER COLUMN customer_email SET NOT NULL;

-- If renaming: drop the old column
ALTER TABLE orders DROP COLUMN store_id;
```

**The critical invariant:** At no point does either old or new code encounter a schema state it cannot handle. Old code sees the original schema (new columns are ignored). New code sees both columns and handles both.

### Blue-green vs. rolling deploys for stateful systems

For stateless services, blue-green (switch traffic from old to new instantly) is clean and safe. For stateful services, it is dangerous: if old and new code co-exist and both write to the same database, schema changes must be backward compatible across both versions.

**Rolling deploy + expand-and-contract** is the standard approach for stateful services.

**Rule:** Never deploy a schema change that the old code cannot handle. Never deploy code that cannot handle the old schema.

### Jepsen testing

Jepsen is a framework for testing distributed systems' correctness under failure — network partitions, process kills, clock skew, disk failures. Jepsen tests verify linearizability: that the system behaves like a single atomic object even during failures.

**What Jepsen tests:**
- Runs concurrent clients performing reads and writes
- Injects failures (network partitions, kill -9 on nodes) during operations
- Records all client operations (request time, response time, response value)
- Verifies the recorded history is linearizable: does there exist a sequential ordering of operations consistent with the observed responses?

**A Jepsen finding against PostgreSQL primary-only-writes (incorrect config):**
```
Verification failed:

Operation: {:type :write :value 42} at T=1000ms, client 1
  Response: {:type :ok :value 42} at T=1050ms

Operation: {:type :read} at T=1060ms, client 2 (against replica)
  Response: {:type :ok :value nil}  ← ANOMALY: read-your-writes violated

Replication lag: 100ms on the replica
Configuration bug: application sending reads to replicas without checking lag
```

**Using Jepsen-style verification without full Jepsen:**

For application-level testing, Kyle Kingsbury's approach (manual):
1. Run concurrent clients with operations
2. Record all operations with wall-clock timestamps
3. After the test, verify the history: for every write, all subsequent reads must return the written value or a later value

Practical alternative: **Chaos Engineering + consistency assertions** — run normal operations while injecting failures and assert business invariants (order total is never negative, inventory count is non-negative, payment charges equal order totals).

## 5. Architecture and working principles

```mermaid
graph TD
    DEV["Developer"]
    CI["CI Pipeline"]
    STAGE["Staging (expand)"]
    PROD["Production (rolling deploy)"]
    DB["PostgreSQL\n(CNPG cluster)"]

    DEV -->|"expand migration\n(backward compatible)"| CI
    CI -->|"schema migration\ntest expand phase"| STAGE
    STAGE -->|"deploy new code (reads both columns)"| PROD
    PROD -->|"batch backfill"| DB
    PROD -->|"contract migration\n(drop old column)"| DB

    style DB fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**GitHub's online schema migration:** GitHub uses `gh-ost` (GitHub Online Schema Tool) for all production MySQL schema changes. `gh-ost` creates a shadow table, applies changes incrementally via binlog replication (CDC), and flips the table atomically at the end — zero downtime, zero row-level locks during migration. The key insight: ALTER TABLE on a 500GB table locks it for hours; `gh-ost` takes the same migration and makes it run for 2-6 hours with zero table-level locks.

**The Kafka upgrade that lost messages:** A team performed a rolling Kafka upgrade but upgraded the leader broker first. The leader re-election caused all partitions to simultaneously move followers to elect new leaders. During the election window, some producers received connection errors and their retry logic published duplicate messages (they had retried with idempotence disabled). The fix: always upgrade followers before the leader; verify ISR is complete after each upgrade step.

## 7. Technical demonstration

```bash
# Expand-and-contract migration example (not executed — reference)

# Phase 1: Expand (run this, then deploy new code)
# psql -h postgres -U app -d brewbase << 'EOF'
# ALTER TABLE orders ADD COLUMN customer_email VARCHAR(255);
# COMMENT ON COLUMN orders.customer_email IS 'Added 2026-03-01: expand phase';
# EOF

# Verify the column was added
# \d orders

# Phase 2: Backfill (run while both old and new code serve traffic)
# psql -h postgres -U app -d brewbase << 'EOF'
# DO $$
# DECLARE batch INT := 0;
# BEGIN
#   WHILE batch < 1000000 LOOP
#     UPDATE orders o
#     SET customer_email = c.email
#     FROM customers c
#     WHERE o.id > batch AND o.id <= batch + 1000
#     AND o.customer_id = c.id
#     AND o.customer_email IS NULL;
#     batch := batch + 1000;
#   END LOOP;
# END $$;
# EOF

# Phase 3: Contract (run after old code is fully removed)
# ALTER TABLE orders ALTER COLUMN customer_email SET NOT NULL;
```

## 8. Hands-on lab

**Lab C26-LAB18: Zero-downtime schema migration**

Setup: Brewbase orders-api + PostgreSQL (CNPG or Docker) + load generator.

1. Run a load generator sending 100 orders/second. Confirm all succeed (200 OK, error rate = 0%).
2. Attempt a naive migration while load is running: `ALTER TABLE orders ADD COLUMN customer_email VARCHAR(255) NOT NULL`. Observe: this blocks until it can acquire an ACCESS EXCLUSIVE lock — existing transactions prevent it from completing. The load generator shows elevated latency.
3. Roll back (drop the column). Implement the expand phase: `ADD COLUMN customer_email VARCHAR(255)` (nullable — no lock wait because new rows are written without the column, NULLs are allowed). Confirm zero impact on load generator.
4. Deploy new code (reads both `customer_email` and falls back to NULL handling). Run the batch backfill script.
5. After backfill: run `SELECT COUNT(*) FROM orders WHERE customer_email IS NULL`. It should be 0 (all backfilled).
6. Contract: `ALTER COLUMN customer_email SET NOT NULL`. Since no NULLs exist, this is fast (metadata change). Confirm zero impact on load generator throughout.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Adding NOT NULL column without default in a large table | ACCESS EXCLUSIVE lock held for hours during backfill | Expand first (nullable), backfill, then set NOT NULL |
| Upgrading the Kafka leader first | Mass partition movement; possible duplicate message delivery | Upgrade followers first; upgrade leader last |
| Running schema migration in a single large transaction | Lock held for entire duration | Use batched updates (1,000 rows/batch) with `pg_sleep(0.01)` between batches |
| Deploying new code before the expand migration runs | New code reads a column that doesn't exist yet → 500 errors | Migrations always precede code deployment: expand → deploy → backfill → contract |
| Checking only happy-path in Jepsen-style tests | Anomalies appear only under failure | Inject failures during every test; test for linearizability, not just correctness on the happy path |

## 10. Best practices

1. **Expand-and-contract for every schema change** — never alter a column in a way the current production code cannot handle; always add before removing.
2. **Upgrade followers before leaders in any quorum-based cluster** — upgrading the leader first causes unnecessary re-elections; always find the leader, upgrade all followers first.
3. **Verify cluster health after each rolling upgrade step** — do not proceed to the next node until the upgraded node is fully healthy, in-sync, and serving traffic.
4. **Batch backfills with delays** — `UPDATE` on 100M rows in a single transaction locks the table and fills WAL; always batch (1,000 rows/batch) with `pg_sleep(0.01)` between batches.
5. **Test schema migrations in staging with production-scale data** — a migration that completes in 1 second on 100 rows takes 1 hour on 100M rows; always test with representative data volumes before running in production.

## 11. Knowledge check

1. The expand-and-contract migration pattern is needed because:

   a) PostgreSQL does not support transactional DDL, so schema changes cannot be rolled back
   b) During a rolling deployment, old and new versions of application code co-exist and both write to the same database; a schema change that the old code cannot handle (e.g., a NOT NULL column without a default) will cause the old code to fail when writing rows; expand-and-contract ensures the schema is always compatible with both old and new code throughout the migration window; expand (add new nullable column, old code ignores it), deploy new code (handles both), backfill historical data, contract (make NOT NULL or drop old column, after old code is fully replaced)
   c) PostgreSQL ALTER TABLE locks the entire database server during schema changes
   d) The expand phase is needed to warm the database buffer cache before the migration runs

2. When upgrading a Kafka cluster rolling, followers should be upgraded before the leader because:

   a) Kafka followers are stateless and can be replaced instantly; the leader holds all state
   b) Upgrading the leader causes a leader election for all partitions on that broker simultaneously — during the election window, producers may receive connection errors and retry, potentially causing duplicates (if idempotence is disabled) or increased latency; by upgrading followers first (each individual partition leader remains unchanged) and then upgrading the leader last (or transferring leadership before upgrading), the number of simultaneous partition leadership changes is minimised; upgrading followers is lower risk because followers are not the preferred path for producer requests
   c) Kafka's rolling upgrade protocol requires upgrading followers to prevent split-brain
   d) The leader holds the offset table; upgrading it first risks losing committed offsets

3. Jepsen tests verify that a distributed system is:

   a) Fault tolerant — able to continue operating when N/2 nodes fail
   b) Linearizable — the concurrent operations performed by multiple clients during failure injection can be explained by some valid sequential ordering, as if the system were a single atomic object; a non-linearizable result means the system allowed anomalies (stale reads, lost writes, phantom rows) under failure that would not have occurred on a single-node system; Jepsen tests are the gold standard for verifying distributed correctness, not performance; they reveal bugs in consensus algorithms, replication logic, and failure handling that only appear under specific timing conditions
   c) Performant under load — able to maintain sub-10ms p99 latency during failures
   d) Available — able to serve at least some requests during all tested failure scenarios

4. A batch backfill with `pg_sleep(0.01)` between batches is needed because:

   a) PostgreSQL has a 10ms minimum sleep requirement between batch transactions
   b) A single large UPDATE on millions of rows acquires and holds an ACCESS SHARE lock for the entire duration; it also generates a large WAL record that can cause replication lag on standby replicas and slow recovery time; batching (1,000 rows per transaction, brief sleep between batches) allows other transactions to complete between batches, keeps WAL growth rate manageable, reduces replication lag, and allows the operation to be paused or cancelled without losing progress; the `pg_sleep` yields CPU and I/O to concurrent transactions, preventing the backfill from starving normal application queries
   c) PostgreSQL checkpoints occur every 10ms; sleeping ensures each batch is checkpointed
   d) The sleep is needed to allow Kafka consumers to catch up between batch writes

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Plan a complete expand-and-contract migration for Brewbase: the `orders` table needs a new `customer_tier` column (ENUM: 'standard', 'premium') with a NOT NULL constraint. Write: (a) the expand SQL; (b) the new code that handles both old and new schema; (c) the backfill script with batching; (d) the contract SQL; (e) the deployment sequence (which steps happen before/after each code deploy).
2. Research `pg_repack` and `pg_partman`'s zero-downtime migration approach. How does `pg_repack` rebuild a table without locking? What is the limitation of `pg_repack` vs. `gh-ost` for MySQL? For Brewbase's 500M-row `orders` table, which tool would you use to add an index with zero downtime?
3. Research Kyle Kingsbury's Jepsen reports at jepsen.io. Find one distributed database that failed a Jepsen test (e.g., MongoDB, Elasticsearch, Cassandra). What anomaly was found? What was the root cause? Was it a configuration issue, a code bug, or a design flaw? How was it fixed?

## 13. Lesson summary

Rolling upgrades for stateful systems (Kafka, etcd, PostgreSQL) require upgrading followers before leaders, verifying health between each step, and respecting version skew windows. Schema migrations must follow the expand-and-contract pattern: add columns as nullable (old code compatible), deploy new code that handles both, batch-backfill historical data, then make NOT NULL or drop old columns after old code is fully replaced. Never run a schema migration as a single large transaction on a production table — batch with delays. Jepsen tests verify linearizability under failure — they are the standard for proving distributed correctness, not performance. Operational discipline for stateful systems: health check → upgrade one → verify → next.

## 14. Further learning

- [gh-ost: GitHub Online Schema Tool](https://github.com/github/gh-ost)
- [Jepsen distributed systems testing](https://jepsen.io/)
- [Expand and contract migration pattern — Fowler](https://martinfowler.com/bliki/ParallelChange.html)
- [CloudNativePG rolling upgrades](https://cloudnative-pg.io/documentation/current/rolling_update/)

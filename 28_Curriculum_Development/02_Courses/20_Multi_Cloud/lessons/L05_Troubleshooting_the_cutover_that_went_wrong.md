---
id: C20-L05
title: "Troubleshooting: the cutover that went wrong"
course: C20
module: C20-M2
lesson_number: 5
status: draft
validated_on: null
level: advanced
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

The runbook worked perfectly in staging. The cutover went live at 2 AM. And then the alerts started firing. This lesson is a simulation of exactly that scenario: a Brewbase database cutover completed, but three things went wrong simultaneously — duplicate key errors on new orders, a worker still writing to the old database, and the source disk filling because of an abandoned replication slot. This is a time-pressured diagnosis lesson: you have the monitoring dashboards, the logs, and the commands. You need to find each fault, decide whether to fix forward or roll back, and write the incident note.

## 2. Prerequisites

- C20-L04: Executing a migration with data, cutover and rollback (the cutover you will diagnose here)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose post-cutover failures caused by unsynchronised sequences, stale DNS, and lingering connections
2. Decide between fixing forward and rolling back under time pressure, and justify the decision
3. Write a cutover incident note and improve the runbook

## 4. Conceptual explanation

### The three failure modes

**Fault 1: Duplicate key errors from sequences**

Symptom: `ERROR: duplicate key value violates unique constraint "orders_pkey"`

Cause: Sequences were not synchronised before the cutover. The target's `orders_id_seq` sequence was at 1, but the target had already received rows with IDs up to 50,000 via logical replication. The first INSERT on the target tried to use ID 1, which already existed.

Diagnosis:
```sql
-- On target: check sequence current value vs max row ID
SELECT last_value FROM orders_id_seq;
SELECT max(id) FROM orders;
-- If last_value << max(id), sequences were not synced
```

Fix forward:
```sql
SELECT setval('orders_id_seq', (SELECT max(id) FROM orders) + 1000);
-- +1000 buffer in case of concurrent inserts during the fix
```

**Fault 2: Worker still writing to the old database**

Symptom: New orders appear in the source database after the cutover. The worker (`order-processor`) service was not restarted after the DNS change, and its connection pool cached the old IP address.

Diagnosis:
```bash
# On source: check for active connections after cutover
psql -U postgres -d brewbase -c \
  "SELECT pid, application_name, client_addr, backend_start
   FROM pg_stat_activity
   WHERE datname = 'brewbase' AND backend_type = 'client backend';"

# Identify the lingering worker's application_name and client_addr
```

Fix forward: restart the worker. Verify new connections go to target.

```bash
kubectl rollout restart deployment/order-processor
# After restart, source should show 0 connections from order-processor
```

**Fault 3: Replication slot filling the source disk**

Symptom: Source disk alert fires. `df -h` shows `/var/lib/postgresql` at 85%.

Cause: After the subscription was dropped on the target (or never dropped), the replication slot on the source continues accumulating WAL because it has not received an acknowledgement from the subscriber. The slot holds WAL to protect the subscriber in case it reconnects.

Diagnosis:
```sql
-- On source: check replication slot size
SELECT slot_name, active, pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn))
  AS slot_lag
FROM pg_replication_slots;
-- A disconnected slot can hold gigabytes of WAL
```

Fix: Drop the slot. First confirm migration is complete and rollback is off the table.
```sql
-- On source: safe to drop ONLY after confirming target is healthy
SELECT pg_drop_replication_slot('brewbase_sub');
-- Also drop from the target side (removes the slot on source automatically):
-- DROP SUBSCRIPTION brewbase_sub;  -- run on target if subscription still exists
```

### Fix forward vs. roll back

The decision must be made quickly. Use these criteria:

| Condition | Fix forward | Roll back |
|---|---|---|
| Data is consistent between source and target | Yes | No — data already split |
| Target is fundamentally broken (disk, network) | No | Yes |
| Root causes are identified and fixable in < 20 min | Yes | Consider |
| Application is returning 500s to users | Depends — if users are impacted heavily for >15 min, roll back | If fixable fast, fix forward |
| Rollback reversal would cause another sequence problem | Possibly | Plan the rollback carefully |

## 5. Architecture and working principles

```mermaid
%% Incident response workflow for cutover failure
flowchart TD
    ALERT[Alerts fire:\nduplicate key / 500 errors\ndisk filling] --> TRIAGE[Triage:\nhow many faults?\nuser impact?]
    TRIAGE --> SEQ[Fault 1:\nDuplicate key\nseq out of sync]
    TRIAGE --> WORKER[Fault 2:\nWorker on source\nstale DNS cache]
    TRIAGE --> SLOT[Fault 3:\nReplication slot\nfilling disk]

    SEQ --> SEQ_FIX[setval to\nmax(id) + buffer]
    WORKER --> WORKER_FIX[Restart order-processor\nverify source connections = 0]
    SLOT --> SLOT_FIX[Confirm forward;\ndrop replication slot]

    SEQ_FIX & WORKER_FIX & SLOT_FIX --> VERIFY[Verify:\nnew orders succeed\nno source connections\ndisk pressure resolved]
    VERIFY --> PIR[Post-incident review\nand runbook update]

    style ALERT fill:#ea4335,color:#fff
    style VERIFY fill:#34a853,color:#fff
    style PIR fill:#4285f4,color:#fff
```

## 6. Real-world engineering examples

**The sequence that wasn't synced:** A team at a European logistics company completed what they thought was a perfect cutover. Within 5 minutes, the orders service was returning 500 errors. The DBA recognised `duplicate key value violates unique constraint` immediately. The sequence sync script had been in the runbook, but the engineer had skipped it because "the rows are replicated, so the sequences should be fine." They were not. The fix took 90 seconds once diagnosed. The root cause was operator error, not a technical flaw. The runbook was updated to make sequence sync a mandatory, scripted, non-skippable step.

**The order-processor that wouldn't reconnect:** A batch order processor service was deployed as a Kubernetes CronJob. The CronJob ran every 5 minutes. After the cutover, it still connected to the source database because: (a) the DNS TTL had not been lowered before cutover (the engineer forgot), (b) the CronJob had a `terminationGracePeriodSeconds: 300` and the previous instance was still running. The source database received 15 minutes of orders that the target never saw. The team had to: (1) identify and extract the missing 15 minutes of orders from the source, (2) replay them against the target, (3) verify no duplicates. This took 4 hours. The fix cost: lower the DNS TTL 48 hours in advance and restart all batch jobs during the write-freeze window.

**The 200 GB replication slot:** A team completed a database migration and went to bed. The next morning, monitoring alerted on source disk: 94% full. The replication slot `brewbase_sub` on the source had accumulated 200 GB of WAL overnight. The subscription on the target had been dropped as part of the cleanup, but the slot on the source had not been removed (they ran `DROP SUBSCRIPTION` on the target after the restart, but the slot had already been disconnected and was no longer being cleaned up automatically). The source disk had 20 minutes before it would fill and PostgreSQL would stop accepting writes — which would have caused a secondary outage on the source (still serving some legacy batch jobs). They dropped the slot in time.

## 7. Technical demonstration

```bash
# This lab starts with a broken post-cutover state
# Run the setup script first: it applies all three faults
bash labs/LAB05_cutover_failure/setup_broken_state.sh

# --- DIAGNOSE FAULT 1: Duplicate key errors ---
docker exec -i target-db psql -U postgres -d brewbase -c \
  "SELECT last_value FROM orders_id_seq;"
docker exec -i target-db psql -U postgres -d brewbase -c \
  "SELECT max(id) FROM orders;"

# Fix:
docker exec -i target-db psql -U postgres -d brewbase << 'SQL'
SELECT setval('orders_id_seq',
  (SELECT max(id) FROM orders) + 1000);
SQL

# Verify: insert a new order
docker exec -i target-db psql -U postgres -d brewbase << 'SQL'
INSERT INTO orders (customer_id, total, status, created_at)
VALUES (999, 42.50, 'PENDING', NOW())
RETURNING id;
SQL

# --- DIAGNOSE FAULT 2: Worker still writing to source ---
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT pid, application_name, client_addr, backend_start
   FROM pg_stat_activity
   WHERE datname = 'brewbase' AND backend_type = 'client backend'
   ORDER BY backend_start;"

# Identify the order-processor container/process
# Fix: restart it
docker restart order-processor

# Verify: source should show 0 connections from order-processor
sleep 5
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT count(*) FROM pg_stat_activity
   WHERE application_name = 'order-processor';"

# --- DIAGNOSE FAULT 3: Replication slot filling disk ---
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT slot_name, active,
     pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) AS slot_lag
   FROM pg_replication_slots;"

# Check disk usage on source
docker exec source-db df -h /var/lib/postgresql/data

# Fix: drop the stale slot (confirm migration complete first)
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT pg_drop_replication_slot('brewbase_sub');"

# Verify: slot is gone, disk pressure easing
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT * FROM pg_replication_slots;"

# --- FINAL VALIDATION ---
echo "=== Validation ==="
echo "New order on target:"
docker exec -i target-db psql -U postgres -d brewbase -c \
  "SELECT id, customer_id, status, created_at FROM orders ORDER BY id DESC LIMIT 3;"

echo "Connections to source (should be 0 from app):"
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT application_name, count(*) FROM pg_stat_activity
   WHERE datname='brewbase' AND backend_type='client backend'
   GROUP BY application_name;"

echo "Replication slots on source (should be empty):"
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT * FROM pg_replication_slots;"
```

## 8. Hands-on lab

See [labs/LAB05_cutover_failure/README.md](../labs/LAB05_cutover_failure/README.md).

**Setup:** A script breaks the post-cutover environment with all three faults: unsynchronised sequences causing duplicate key errors, an order-processor container still writing to the source, and a replication slot filling the source disk.

**Goal:** Starting from "orders are failing with 500 errors", diagnose all three faults, fix them in order of user impact, verify the service is healthy, and write a post-incident note and runbook update.

**Success criteria:**
- New orders succeed on the target (no duplicate key error)
- Source database shows 0 connections from `order-processor`
- Replication slot dropped; source disk pressure resolved
- Post-incident note identifies each root cause, the fix, and the runbook update
- Fix-forward justified (or rollback justified with reasoning)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Fixing sequences without +buffer | Duplicate key error again after high-volume burst | Use `max(id) + 1000`; monitor for a few minutes |
| Rolling back without checking for data written to target | Data loss on rollback | Before rolling back, check if any data exists in target that does not exist in source |
| Dropping replication slot before cutover is confirmed | Cannot roll back | Confirm the target is healthy, the team agrees "forward", then drop |
| Restarting order-processor before stopping writes to source | Race condition — new writes go to source between restart and DNS propagation | Stop writes → verify DNS → restart order-processor |

## 10. Best practices

1. **Make sequence sync a scripted, non-skippable runbook step** — human memory fails under 2 AM pressure; the script either runs and succeeds or the runbook blocks.
2. **Restart all application services during the write-freeze window** — a service that never reconnects will cache the old IP indefinitely; restart during the freeze guarantees all connections go to the target.
3. **Drop the subscription (not just stop it) on the target when done** — `DROP SUBSCRIPTION` on the target also drops the replication slot on the source, preventing disk filling.
4. **Set a replication slot size alert** — `pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)` per slot; alert at 5 GB, emergency at 20 GB.
5. **Write the post-incident note within 24 hours** — the timeline is accurate; after 48 hours, details are lost.

## 11. Knowledge check

1. Duplicate key errors after a logical replication cutover are caused by:
   a) Replication lag that left some rows on the target
   b) Sequences on the target not being synchronised before the cutover
   c) The application connecting to both source and target simultaneously
   d) The WAL level being set too low on the source

2. A worker service continues writing to the source after cutover because:
   a) The DNS TTL was set too low
   b) The service's connection pool cached the old resolved IP; the DNS change did not force reconnection
   c) The worker's service account was not given access to the target
   d) Logical replication is still active and routing writes back to the source

3. An abandoned replication slot on the source PostgreSQL fills the disk because:
   a) The replication slot stores a copy of all data ever written
   b) The slot retains WAL segments from the point of its creation until the subscriber acknowledges receipt; without an active subscriber, WAL accumulates indefinitely
   c) PostgreSQL compresses WAL and stores it on disk automatically
   d) The slot causes all writes to be duplicated

4. When deciding between fix-forward and rollback, the primary consideration is:
   a) The cost of cloud compute during the extended downtime
   b) Whether user impact is severe enough to justify rollback risk (data integrity, rollback complexity) versus time to fix forward
   c) Which option the operations runbook recommends by default
   d) Whether the DBA has experience with the fix-forward procedure

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Update the cutover runbook from L04 with three new mandatory steps: (a) sequence sync after lag drain, (b) restart all application services during write freeze, (c) drop subscription on target after validation. Add a rollback trigger criterion: "if validation fails and new orders are still failing after 10 minutes of fix attempts, roll back."
2. Write the post-incident review for this simulation: incident title, severity, timeline (with times from your lab run), root causes (3), immediate fixes, long-term prevention actions. Use the PIR template from L04.
3. Research the difference between `DROP SUBSCRIPTION` on the target and manually calling `pg_drop_replication_slot()` on the source. When would you use each? What is the risk of using only one?

## 13. Lesson summary

Three common post-cutover failures: (1) duplicate key errors from unsynced sequences — fix by running `setval` to `max(id) + buffer`; (2) application services writing to the source because connection pools cache the old IP — fix by restarting services during the write-freeze window; (3) replication slots filling the source disk after the subscription is abandoned — fix by running `DROP SUBSCRIPTION` on the target (which removes the slot on the source). Fix forward if the target is healthy and fixes take under 20 minutes; consider rollback if user impact is severe and root cause is not identified quickly. Write the post-incident review within 24 hours and update the runbook before the next migration.

## 14. Further learning

- [PostgreSQL: Replication slots](https://www.postgresql.org/docs/current/warm-standby.html#STREAMING-REPLICATION-SLOTS) — slot management and monitoring
- [PostgreSQL: `pg_stat_replication` and `pg_stat_subscription`](https://www.postgresql.org/docs/current/monitoring-stats.html) — monitoring views for replication health
- [Citus: Safe PostgreSQL schema migrations](https://www.citusdata.com/blog/2018/02/15/postgresql-schema-migration/) — DDL migration patterns
- [Percona: PostgreSQL cutover checklist](https://www.percona.com/blog/) — pre-migration and post-migration validation steps

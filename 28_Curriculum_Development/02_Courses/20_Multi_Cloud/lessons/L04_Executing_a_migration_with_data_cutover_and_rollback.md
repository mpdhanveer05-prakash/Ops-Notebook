---
id: C20-L04
title: "Executing a migration with data, cutover and rollback"
course: C20
module: C20-M2
lesson_number: 4
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Planning a migration is straightforward; executing it with live data and minimal downtime is where migrations succeed or fail. This lesson covers the hardest part of any cloud migration: moving the database. The goal is a Brewbase PostgreSQL migration from an "on-premises" container to a cloud-like container with under 60 seconds of write downtime — using PostgreSQL logical replication to keep both environments synchronised until the cutover instant. By the end, you will have a reusable cutover runbook and experience running it under time pressure.

## 2. Prerequisites

- C20-L03: Migration strategy and wave planning
- C12-L13: Docker Compose multi-service environments
- Familiarity with PostgreSQL basics (tables, roles, pg_dump)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose a data migration method (dump and restore, logical replication, change data capture) based on downtime budget and data size
2. Migrate the Brewbase PostgreSQL database with logical replication
3. Write and execute a cutover runbook with DNS TTL preparation, write freeze, validation, and rollback
4. Explain the role and limits of managed database migration services

## 4. Conceptual explanation

### Choosing a migration method

| Method | Max acceptable downtime | Data size | Complexity |
|---|---|---|---|
| **pg_dump + pg_restore** | Hours (time for dump transfer restore) | Any (slower for large DBs) | Low |
| **PostgreSQL logical replication** | Seconds (write freeze only) | Any (continuous sync) | Medium |
| **Change data capture (Debezium)** | Near-zero | Very large (TB+) | High |
| **Managed migration service** | Varies by service | Varies | Low to medium |

For Brewbase's orders database (~10 GB, downtime budget 60 seconds), logical replication is the right choice: it keeps the target continuously synchronised so the cutover is just switching the DNS record, not waiting for a restore.

### PostgreSQL logical replication

Logical replication streams row-level changes from a **publication** on the source to a **subscription** on the target. Requirements:

1. Source `postgresql.conf`: `wal_level = logical`
2. Source pg_hba.conf: replication user allowed from target
3. Target: schema must exist before subscription starts (logical replication does not replicate DDL)
4. Sequences are **not** replicated — must be synchronised manually at cutover
5. Large objects are **not** replicated via logical replication

**Setup commands:**
```sql
-- On source
CREATE PUBLICATION brewbase_pub FOR ALL TABLES;
CREATE USER replicator WITH REPLICATION PASSWORD 'secret';

-- On target (schema already exists from pg_dump --schema-only)
CREATE SUBSCRIPTION brewbase_sub
  CONNECTION 'host=source-db dbname=brewbase user=replicator password=secret'
  PUBLICATION brewbase_pub;
```

### DNS TTL preparation

A common mistake: lowering DNS TTL at the moment of cutover. By then, every client has cached the old TTL. Clients will continue resolving to the old host until their cached record expires.

**TTL strategy:**
1. **48 hours before cutover**: lower the DNS TTL from 3600s to 60s
2. **At cutover**: update the DNS record; wait 60s for cache expiry
3. **24 hours after cutover**: raise TTL back to 3600s to reduce DNS query load

### The cutover runbook

A good cutover runbook has explicit steps, timing targets, and rollback criteria at each step:

```
CUTOVER RUNBOOK: Brewbase orders DB migration
Scheduled: 2026-12-01 02:00 UTC (low traffic window)
Owner: [Name]  Fallback: [Name]

T-48h  Lower DNS TTL for orders-db.internal from 3600s to 60s
T-0    BEGIN CUTOVER

Step 1 (02:00:00) — Verify replication lag < 10 seconds
  Command: SELECT * FROM pg_stat_subscription;
  Abort if: lag > 30 seconds (investigate before proceeding)

Step 2 (02:01:00) — Put orders-api in maintenance mode (write freeze)
  Command: kubectl set env deploy/orders-api DB_MODE=readonly
  Verify: POST /orders returns 503 Maintenance

Step 3 (02:02:00) — Wait for replication to drain to zero lag
  Command: SELECT received_lsn - latest_end_lsn FROM pg_stat_subscription;
  Target: 0 bytes lag
  Abort if: lag not zero within 60s

Step 4 (02:03:00) — Synchronise sequences
  Command: [sequence sync script - see below]

Step 5 (02:04:00) — Update DNS to target
  Command: gcloud dns record-sets update orders-db.internal ...
  or:      aws route53 change-resource-record-sets ...

Step 6 (02:04:30) — Re-enable writes
  Command: kubectl set env deploy/orders-api DB_MODE=readwrite

Step 7 (02:05:00) — Validate
  Check: row count matches between source and target
  Check: new order created successfully on target
  Check: no errors in orders-api logs

Step 8 (02:06:00) — CUTOVER COMPLETE

ROLLBACK (if Step 7 fails):
  - kubectl set env deploy/orders-api DB_HOST=source-db-host
  - Restart orders-api
  - Notify team; schedule post-incident review
```

### Sequence synchronisation

Sequences are not replicated by logical replication. At cutover, sequences on the target may be behind (the target has been receiving rows with IDs generated by the source, but the target's sequence counter never advanced). Without synchronisation, the first INSERT on the target will try to use a sequence value already taken and fail with a duplicate key error.

```sql
-- Run on the TARGET after replication drains to zero
DO $$
DECLARE
  seq_name text;
  tbl_name text;
  col_name text;
  max_val  bigint;
BEGIN
  FOR seq_name, tbl_name, col_name IN
    SELECT s.relname, t.relname, a.attname
    FROM   pg_class s
    JOIN   pg_depend d ON d.objid = s.oid
    JOIN   pg_class t  ON d.refobjid = t.oid
    JOIN   pg_attribute a ON a.attrelid = t.oid AND a.attnum = d.refobjsubid
    WHERE  s.relkind = 'S'
  LOOP
    EXECUTE format('SELECT max(%I) FROM %I', col_name, tbl_name) INTO max_val;
    IF max_val IS NOT NULL THEN
      EXECUTE format('SELECT setval(%L, %s)', seq_name, max_val);
    END IF;
  END LOOP;
END $$;
```

## 5. Architecture and working principles

```mermaid
%% Database cutover with logical replication
sequenceDiagram
    participant App as orders-api
    participant Src as Source DB
    participant Rep as Replication stream
    participant Tgt as Target DB
    participant DNS as DNS

    Note over App,DNS: T-48h: Lower DNS TTL to 60s

    App->>Src: Writes (normal operation)
    Src-->>Rep: WAL stream via logical replication
    Rep-->>Tgt: Row changes applied continuously

    Note over App,DNS: T-0 Cutover begins

    App->>Src: Maintenance mode (read-only)
    Note over Rep,Tgt: Replication drains to zero lag
    Note over Tgt: Sequences synchronised
    DNS-->>App: DNS record updated → Target DB
    App->>Tgt: Writes resume on Target
    Note over App,DNS: Cutover complete (~5 minutes write freeze)
```

## 6. Real-world engineering examples

**The 45-second cutover:** A UK fintech migrated their Brewbase-equivalent orders database (8 GB) using logical replication. Write freeze lasted 45 seconds. Row count validation passed in 12 seconds. The sequence synchronisation script ran in 3 seconds. The DNS TTL had been lowered 48 hours earlier. The on-call engineer ran the entire cutover with one hand while watching the monitoring dashboard — the other hand was on the rollback script.

**The dump-and-restore mistake:** A startup tried to migrate a 200 GB PostgreSQL database with pg_dump during a weekend maintenance window. The dump took 3 hours; the restore on the target took 4 hours; then they discovered the application had written 7 hours of orders to the source that weren't in the dump. They had not planned for the data written during the migration window. They spent an additional 6 hours applying differential patches. Using logical replication from the start would have reduced downtime from 13+ hours to under 2 minutes.

**The managed migration service gap:** A team used AWS Database Migration Service (DMS) to migrate PostgreSQL. DMS successfully migrated all tables — but silently skipped all foreign key constraints and triggers. The application worked for two days, then a background job that relied on a database trigger to update denormalised summary tables stopped working. The summary tables drifted from the source of truth for 2 days before anyone noticed. Lesson: validate the full schema (constraints, triggers, functions) after any managed migration service run.

## 7. Technical demonstration

```bash
# This lab uses two Docker containers: source-db and target-db

# --- SETUP ---

# 1. Start source and target databases
docker compose -f labs/LAB04_database_migration/docker-compose.yml up -d

# 2. Seed the source database with Brewbase schema and data
docker exec -i source-db psql -U postgres -d brewbase < \
  labs/LAB04_database_migration/seed.sql

# 3. Set wal_level=logical on source (requires restart)
docker exec source-db sed -i "s/#wal_level = replica/wal_level = logical/" \
  /var/lib/postgresql/data/postgresql.conf
docker restart source-db

# 4. Create the replication user on source
docker exec -i source-db psql -U postgres -d brewbase << 'SQL'
CREATE USER replicator WITH REPLICATION PASSWORD 'rep-secret-123';
GRANT SELECT ON ALL TABLES IN SCHEMA public TO replicator;
SQL

# --- SET UP REPLICATION ---

# 5. Create the publication on source
docker exec -i source-db psql -U postgres -d brewbase << 'SQL'
CREATE PUBLICATION brewbase_pub FOR ALL TABLES;
SQL

# 6. Create schema on target (without data)
docker exec -i source-db pg_dump -U postgres -d brewbase --schema-only | \
  docker exec -i target-db psql -U postgres -d brewbase

# 7. Create subscription on target
SOURCE_IP=$(docker inspect source-db \
  --format='{{.NetworkSettings.Networks.lab_network.IPAddress}}')
docker exec -i target-db psql -U postgres -d brewbase << SQL
CREATE SUBSCRIPTION brewbase_sub
  CONNECTION 'host=$SOURCE_IP dbname=brewbase user=replicator password=rep-secret-123'
  PUBLICATION brewbase_pub;
SQL

# 8. Verify replication is running
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT * FROM pg_stat_replication;"
docker exec -i target-db psql -U postgres -d brewbase -c \
  "SELECT * FROM pg_stat_subscription;"

# --- SIMULATE ONGOING WRITES ---

# 9. Run the write load generator (100 orders per second for 2 minutes)
python3 labs/LAB04_database_migration/load_gen.py \
  --host localhost --port 5432 --rate 100 &
LOAD_GEN_PID=$!

# 10. Verify row counts are synchronising
sleep 10
docker exec -i source-db psql -U postgres -d brewbase -c \
  "SELECT count(*) FROM orders;"
docker exec -i target-db psql -U postgres -d brewbase -c \
  "SELECT count(*) FROM orders;"

# --- EXECUTE CUTOVER ---

# 11. Put application in maintenance mode (write freeze)
echo "--- WRITE FREEZE ---"
kill $LOAD_GEN_PID  # stop the load generator

# 12. Wait for replication to drain
echo "Waiting for zero lag..."
for i in {1..30}; do
  LAG=$(docker exec -i target-db psql -U postgres -d brewbase -tAc \
    "SELECT pg_size_pretty(received_lsn - latest_end_lsn) FROM pg_stat_subscription;")
  echo "Lag: $LAG"
  [ "$LAG" = "0 bytes" ] && break
  sleep 2
done

# 13. Synchronise sequences
docker exec -i target-db psql -U postgres -d brewbase < \
  labs/LAB04_database_migration/sync_sequences.sql

# 14. Validate row counts match
SRC_COUNT=$(docker exec -i source-db psql -U postgres -d brewbase -tAc \
  "SELECT count(*) FROM orders;")
TGT_COUNT=$(docker exec -i target-db psql -U postgres -d brewbase -tAc \
  "SELECT count(*) FROM orders;")
echo "Source: $SRC_COUNT  Target: $TGT_COUNT"
[ "$SRC_COUNT" = "$TGT_COUNT" ] && echo "MATCH — cutover validated" || \
  echo "MISMATCH — investigate before proceeding"

# 15. Update DNS (simulated with /etc/hosts in this lab)
# In production: gcloud dns record-sets update / aws route53 change-resource-record-sets

echo "--- CUTOVER COMPLETE ---"

# --- CLEANUP ---
# docker compose -f labs/LAB04_database_migration/docker-compose.yml down -v
```

## 8. Hands-on lab

See [labs/LAB04_Brewbase_database_migration/README.md](../labs/LAB04_Brewbase_database_migration/README.md).

**Goal:** Set up logical replication between source-db and target-db containers; run the write load generator; execute the cutover runbook; validate row counts and sequence correctness; write a post-migration checklist.

**Success criteria:**
- Logical replication running (`pg_stat_replication` shows active slot)
- Row counts match between source and target after cutover
- Measured write downtime under 60 seconds
- New order inserted on target after cutover returns a unique non-colliding ID
- Rollback procedure documented and tested (switch back to source-db, verify orders created during validation are present)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| DNS TTL not lowered before cutover | Clients continue connecting to source for 1+ hours | Lower TTL 48 hours before the migration window |
| Sequences not synchronised | First INSERT on target fails with duplicate key | Run sequence sync script after replication lag reaches zero |
| Schema changes on source during replication | Subscription drops with error | Logical replication does not replicate DDL; schema changes must be applied to target manually |
| Replication slot never cleaned up | Source disk fills with WAL | Drop the subscription on the target (`DROP SUBSCRIPTION`); this drops the replication slot on the source |
| Large objects missed | Binary data not replicated | Migrate large objects separately with pg_dump --blobs; verify post-cutover |

## 10. Best practices

1. **Lower DNS TTL 48 hours before cutover** — not at cutover time; by then all clients have already cached the old TTL.
2. **Keep the cutover window under 10 minutes total** — longer windows increase the chance of an on-call interruption; practise the runbook in staging until it is under 5 minutes.
3. **Validate in staging with production data size** — a cutover that takes 2 minutes on 1 GB may take 20 minutes on 100 GB; test at scale.
4. **Never drop the replication slot from the source until validated** — the slot allows rollback to the source; dropping it too early removes the escape hatch.
5. **Write a rollback trigger criterion before the cutover** — "if validation fails within 5 minutes of cutover, roll back" is a decision made calmly in advance; "should we roll back?" decided under pressure during an incident produces inconsistent outcomes.

## 11. Knowledge check

1. PostgreSQL logical replication does NOT replicate:
   a) INSERT, UPDATE and DELETE operations
   b) Table schema changes (DDL) and sequences
   c) JSONB and array column values
   d) Writes to partitioned tables

2. The correct time to lower the DNS TTL from 3600s to 60s is:
   a) At the exact moment of cutover
   b) 48 hours before the cutover window
   c) 1 minute before the cutover window
   d) After the cutover is complete

3. The write freeze in a logical replication cutover is needed to:
   a) Allow the source database to compact its WAL logs
   b) Allow replication lag to drain to zero before updating DNS, so the target has all source writes
   c) Prevent new connections to the source database during the failover
   d) Allow the target database to rebuild its indexes

4. After a managed database migration service run, the most critical post-validation check is:
   a) Row count match only
   b) Row counts, schema constraints (foreign keys, triggers, functions), and application functionality
   c) Index count only
   d) Query performance benchmarks only

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Extend the lab cutover runbook to include: pre-migration checklist (replication running, lag < 10s, sequence sync script tested), cutover steps with timing, validation criteria, and rollback procedure with rollback trigger criterion.
2. Simulate a failed cutover: after completing the cutover, delete the target database, roll back to the source, and verify that orders created during the validation period are present on the source.
3. Research and document the limits of one managed migration service (AWS DMS, Azure DMS, or Google Database Migration Service). Specifically: which schema objects does it replicate and which does it skip? How would you validate a migration run by this service?

## 13. Lesson summary

Data migration method choice is driven by downtime budget and data size: pg_dump for small databases with hours-long windows; logical replication for near-zero downtime; CDC (Debezium) for very large databases or zero-downtime requirements. PostgreSQL logical replication continuously streams row changes but does not replicate DDL or sequences — schema must be created on the target first; sequences must be synchronised at cutover. The cutover runbook must include DNS TTL preparation (48 hours before), write freeze, lag drain, sequence sync, DNS update, re-enable writes, and validation — in that order. Managed migration services save setup time but require full schema validation after the run.

## 14. Further learning

- [PostgreSQL logical replication](https://www.postgresql.org/docs/current/logical-replication.html) — official documentation
- [Debezium documentation](https://debezium.io/documentation/) — change data capture for PostgreSQL and other databases
- [AWS DMS user guide](https://docs.aws.amazon.com/dms/) — setup, limitations, and validation
- [Google Database Migration Service](https://cloud.google.com/database-migration/docs) — PostgreSQL migration guide
- [Zalando Patroni](https://patroni.readthedocs.io/) — HA PostgreSQL with replication — relevant for post-migration HA setup

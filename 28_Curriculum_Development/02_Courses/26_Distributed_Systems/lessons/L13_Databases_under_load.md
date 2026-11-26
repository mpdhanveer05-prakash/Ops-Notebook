---
id: C26-L13
title: "Databases under load — pooling, partitioning and state on Kubernetes"
course: C26
module: C26-M3
lesson_number: 13
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A database is the most common bottleneck in a distributed system. Applications connect faster than the database can accept connections; queries grow slower as tables grow; a single node runs out of storage, CPU, or I/O. This lesson covers three responses: connection pooling (PgBouncer) to absorb connection storms, partitioning (range, hash, list) to distribute data and queries, and running stateful PostgreSQL on Kubernetes with CloudNativePG — the production-grade Kubernetes operator that replaces manual PostgreSQL deployments.

## 2. Prerequisites

- C26-L03: Replication and consistency models
- C15-L12: Kubernetes StatefulSets and storage
- C26-L12: Caching patterns with Valkey

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure PgBouncer as a connection pool in front of PostgreSQL and diagnose pool exhaustion
2. Choose between range, hash, and list partitioning and implement each in PostgreSQL
3. Deploy and operate PostgreSQL on Kubernetes using CloudNativePG
4. Design a database architecture for Brewbase at scale using pooling, read replicas, and partitioning

## 4. Conceptual explanation

### The PostgreSQL connection problem

PostgreSQL creates a process per connection. Each connection uses ~5-10MB of RAM. 1,000 connections = ~5-10GB RAM spent on connection overhead before any queries run. PostgreSQL's default `max_connections = 100` exists because more is expensive.

An application with 20 pods × 10 connection pool threads = 200 connections, which exceeds the default. Scaling to 100 pods = 1,000 connections = out of memory on a typical database server.

**PgBouncer** sits between the application and PostgreSQL, maintaining a small pool of real PostgreSQL connections and multiplexing many application connections onto them:

```
100 app pods × 10 app-threads = 1,000 application connections
           ↓ (all go to PgBouncer)
PgBouncer maintains only 50 real PostgreSQL connections
           ↓
PostgreSQL receives at most 50 concurrent sessions
```

### PgBouncer pooling modes

| Mode | Behaviour | Use case |
|---|---|---|
| **Session pooling** | A real connection is held for the entire client session | When client uses session-level state (temp tables, `SET` vars) |
| **Transaction pooling** | A real connection is assigned for the duration of a transaction, then returned to pool | Most applications — highest concurrency |
| **Statement pooling** | A real connection is assigned per statement | Only for simple SELECT-only workloads; no transactions |

Transaction pooling is the standard choice: a connection is held only during active query execution. Applications that hold a connection open for the entire request (even idle time) benefit dramatically from transaction pooling.

```ini
# pgbouncer.ini
[databases]
brewbase = host=postgres port=5432 dbname=brewbase

[pgbouncer]
pool_mode = transaction
max_client_conn = 1000      # maximum application connections
default_pool_size = 50      # real PostgreSQL connections per database/user pair
min_pool_size = 10          # minimum idle connections maintained
server_idle_timeout = 600   # close idle server connections after 10 min
listen_port = 5432
auth_type = scram-sha-256
```

### PostgreSQL table partitioning

Partitioning splits a large table into smaller physical tables (partitions) while presenting a single logical table to queries. Benefits: (1) partition pruning — queries only scan relevant partitions; (2) faster vacuuming — VACUUM operates per partition; (3) data lifecycle — drop old partitions instead of DELETE.

**Range partitioning (by time):**

```sql
-- Orders partitioned by month
CREATE TABLE orders (
    id          UUID DEFAULT gen_random_uuid(),
    store_id    INT NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    total_cents INT NOT NULL,
    status      VARCHAR(20) NOT NULL
) PARTITION BY RANGE (created_at);

-- Create monthly partitions
CREATE TABLE orders_2026_01 PARTITION OF orders
    FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');

CREATE TABLE orders_2026_02 PARTITION OF orders
    FOR VALUES FROM ('2026-02-01') TO ('2026-03-01');

-- Query: PostgreSQL only scans orders_2026_01 (partition pruning)
SELECT * FROM orders WHERE created_at >= '2026-01-01' AND created_at < '2026-02-01';

-- Drop old partition (instant, no DELETE needed)
DROP TABLE orders_2024_01;
```

**Hash partitioning (by store_id):**

```sql
-- Orders partitioned by hash of store_id — distributes load evenly
CREATE TABLE orders (
    id          UUID DEFAULT gen_random_uuid(),
    store_id    INT NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
) PARTITION BY HASH (store_id);

-- 8 partitions for even distribution
CREATE TABLE orders_p0 PARTITION OF orders FOR VALUES WITH (MODULUS 8, REMAINDER 0);
CREATE TABLE orders_p1 PARTITION OF orders FOR VALUES WITH (MODULUS 8, REMAINDER 1);
-- ... p2 through p7

-- Query: only scans the partition for store_id=42 (partition pruning)
SELECT * FROM orders WHERE store_id = 42;
```

**List partitioning (by region):**

```sql
-- Orders partitioned by region for data residency
CREATE TABLE orders (
    id      UUID DEFAULT gen_random_uuid(),
    region  VARCHAR(20) NOT NULL,
    store_id INT NOT NULL
) PARTITION BY LIST (region);

CREATE TABLE orders_us   PARTITION OF orders FOR VALUES IN ('us-east-1', 'us-west-2');
CREATE TABLE orders_eu   PARTITION OF orders FOR VALUES IN ('eu-west-1', 'eu-central-1');
CREATE TABLE orders_asia PARTITION OF orders FOR VALUES IN ('ap-southeast-1', 'ap-northeast-1');
```

### Consistent hashing (application-level sharding)

For sharding beyond what PostgreSQL partitioning can handle (truly separate database servers per shard), consistent hashing assigns each key to a node in a ring. Adding a node only moves a fraction of keys (1/N), not a full redistribution.

```python
import hashlib

class ConsistentHashRing:
    def __init__(self, nodes: list[str], replicas: int = 150):
        self.ring = {}
        self.sorted_keys = []
        for node in nodes:
            for i in range(replicas):
                virtual_key = int(hashlib.md5(f"{node}:{i}".encode()).hexdigest(), 16)
                self.ring[virtual_key] = node
                self.sorted_keys.append(virtual_key)
        self.sorted_keys.sort()

    def get_node(self, key: str) -> str:
        hash_val = int(hashlib.md5(key.encode()).hexdigest(), 16)
        for ring_key in self.sorted_keys:
            if hash_val <= ring_key:
                return self.ring[ring_key]
        return self.ring[self.sorted_keys[0]]  # wrap around

ring = ConsistentHashRing(["db-shard-0", "db-shard-1", "db-shard-2"])
shard = ring.get_node("store-42")  # always routes store-42 to the same shard
```

### CloudNativePG — PostgreSQL on Kubernetes

CloudNativePG (CNPG) is the CNCF operator for PostgreSQL on Kubernetes. It manages:
- Primary + replica topology (streaming replication)
- Automated failover (promotes a replica on primary failure)
- Backup to object storage (Barman protocol to S3)
- Rolling upgrades
- Connection pooling via PgBouncer integration

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata:
  name: brewbase-pg
  namespace: brewbase
spec:
  instances: 3                            # 1 primary + 2 replicas
  imageName: ghcr.io/cloudnative-pg/postgresql:16

  storage:
    size: 100Gi
    storageClass: fast-nvme              # use fast storage class

  postgresql:
    parameters:
      max_connections: "200"
      shared_buffers: "2GB"
      effective_cache_size: "6GB"
      work_mem: "16MB"
      wal_level: logical                 # required for CDC with Debezium

  backup:
    retentionPolicy: "30d"
    barmanObjectStore:
      destinationPath: s3://brewbase-pg-backups/
      s3Credentials:
        accessKeyId:
          name: pg-backup-secret
          key: ACCESS_KEY_ID
        secretAccessKey:
          name: pg-backup-secret
          key: SECRET_ACCESS_KEY

  monitoring:
    enablePodMonitor: true               # Prometheus metrics via PodMonitor
```

**PgBouncer pooler alongside CloudNativePG:**

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Pooler
metadata:
  name: brewbase-pg-pooler
  namespace: brewbase
spec:
  cluster:
    name: brewbase-pg
  instances: 2
  type: rw                               # read-write pooler (points to primary)
  pgbouncer:
    poolMode: transaction
    parameters:
      max_client_conn: "1000"
      default_pool_size: "50"
```

## 5. Architecture and working principles

```mermaid
graph TD
    APPS["orders-api (N pods)"]
    PGB["PgBouncer (Pooler)\n(1000 app conns → 50 real conns)"]
    PRI["PostgreSQL Primary\n(CNPG)"]
    REP1["PostgreSQL Replica 1\n(CNPG)"]
    REP2["PostgreSQL Replica 2\n(CNPG)"]
    S3["S3 (backups)"]

    APPS -->|"writes + reads"| PGB
    PGB -->|"50 real connections"| PRI
    PRI -->|"streaming replication"| REP1
    PRI -->|"streaming replication"| REP2
    PRI -->|"WAL archiving (Barman)"| S3
    REP1 -->|"read-only queries"| APPS

    style PRI fill:#1565c0,color:#fff
    style PGB fill:#2e7d32,color:#fff
```

## 6. Real-world engineering examples

**Instagram's sharding story:** Instagram ran PostgreSQL on 12 shards (application-level, consistent hashing by user_id) to handle hundreds of millions of user records. When a shard grew too large, they split it: add a new shard to the ring (1/N of keys move), migrate those users' data, then update the ring. The consistent hashing ring meant each split only moved 1/13 of the keys instead of a full table rebuild. Instagram's tooling for live shard splits without downtime is a standard reference for database sharding at scale.

**The Brewbase connection storm:** A Brewbase deployment with 50 pods and no PgBouncer hit the 100-connection limit on PostgreSQL during a load spike. FATAL: connection pool exhausted. All new requests failed with 500. The fix: add PgBouncer with `transaction` pooling mode; configure `max_client_conn=1000`, `default_pool_size=50`. After the fix: 50 pods × 20 threads = 1,000 application connections → 50 real PostgreSQL connections → no more connection exhaustion.

## 7. Technical demonstration

```bash
# Deploy CloudNativePG (not executed — lab reference)
# kubectl apply -f https://raw.githubusercontent.com/cloudnative-pg/cloudnative-pg/release-1.23/releases/cnpg-1.23.0.yaml

# Check operator is running
# kubectl get pods -n cnpg-system

# Create PostgreSQL cluster
# kubectl apply -f brewbase-pg-cluster.yaml

# Monitor cluster status
# kubectl get cluster brewbase-pg -n brewbase
# kubectl describe cluster brewbase-pg -n brewbase

# Connect to primary (via PgBouncer)
# kubectl port-forward svc/brewbase-pg-pooler 5432:5432 -n brewbase
# psql -h localhost -U app -d brewbase

# Check replication lag
# SELECT
#   client_addr,
#   state,
#   ROUND(EXTRACT(EPOCH FROM (NOW() - pg_last_xact_replay_timestamp()))) AS lag_seconds
# FROM pg_stat_replication;

# PgBouncer stats
# SHOW POOLS;   # active connections, waiting connections
# SHOW STATS;   # total queries, bytes in/out
```

## 8. Hands-on lab

**Lab C26-LAB13: Connection storm and partition pruning**

Setup: Brewbase orders-api + CloudNativePG (or docker PostgreSQL) + PgBouncer in Docker Compose.

1. Start PostgreSQL without PgBouncer. Run 200 concurrent connections. Observe `FATAL: sorry, too many clients already` at connection 101.
2. Add PgBouncer (`pool_mode=transaction`, `max_client_conn=500`, `default_pool_size=50`). Run 200 concurrent connections. All succeed; `SHOW POOLS` shows ≤50 real connections.
3. Create the `orders` table partitioned by range on `created_at` (monthly partitions for 2026-01 through 2026-12). Insert 1 million rows spread across all months.
4. Run `EXPLAIN ANALYZE SELECT * FROM orders WHERE created_at >= '2026-03-01' AND created_at < '2026-04-01'`. Observe partition pruning: only `orders_2026_03` is scanned. Record the actual rows scanned vs. total rows.
5. Run the same query without partition pruning condition (`WHERE store_id = 42`). Observe all partitions scanned. Add an index on the partitioned table and re-run.
6. Measure: add 10,000 rows to a single month partition. VACUUM that partition. Compare vacuum time for one partition vs. the full unpartitioned table.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using PgBouncer statement pooling with transactions | Transactions split across connections; data corruption possible | Use transaction pooling (default for most applications) |
| Partitioning on a column not included in every query | No partition pruning; all partitions scanned | Partition key must be in every query's WHERE clause |
| Creating too many partitions (>1000) | PostgreSQL query planner overhead; slow planning time | Keep partition count under 500; use sub-partitioning for very large tables |
| Not dropping old partitions | Table grows unboundedly | Automate partition management: create next month, drop old months on a schedule |
| CloudNativePG without fast storage class | WAL I/O bottleneck causes replication lag and slow writes | Use NVMe-backed storage class; configure `storageClass: fast-nvme` |

## 10. Best practices

1. **Always run PgBouncer in transaction mode** between application pods and PostgreSQL — it is a free performance multiplier; `max_client_conn=1000, default_pool_size=50` is a safe starting point.
2. **Partition by time first** — time-based partitioning enables data lifecycle management (drop old partitions) and partition pruning on time-range queries; for most OLTP tables, monthly or weekly partitions are appropriate.
3. **Use CloudNativePG for Kubernetes PostgreSQL** — manual PostgreSQL StatefulSets do not handle failover, backup, or upgrades safely; CNPG handles all of this.
4. **Test failover** — promote a CloudNativePG replica and verify that applications reconnect within your SLA (< 30 seconds); do this in staging before production.
5. **Monitor connection utilisation** — `SHOW POOLS` in PgBouncer shows active vs. waiting connections; if `cl_waiting > 0` for more than a few seconds, increase `default_pool_size` or add more PgBouncer instances.

## 11. Knowledge check

1. PgBouncer transaction pooling mode means:

   a) Each client application gets a dedicated PostgreSQL connection for all queries
   b) A real PostgreSQL connection is assigned to a client only while a transaction is active; when the transaction commits or rolls back, the connection is returned to the pool for another client; this allows thousands of application connections to be multiplexed onto tens of real PostgreSQL connections; the tradeoff is that features requiring a persistent session (advisory locks, prepared statements in some configurations, `SET` session-level variables) are not supported in transaction pooling mode; for most stateless web services, transaction pooling is the correct choice
   c) PgBouncer batches multiple small transactions into a single larger transaction for efficiency
   d) Multiple clients share a single connection simultaneously, with query serialisation

2. PostgreSQL range partitioning by `created_at` improves query performance because:

   a) The range partition stores data in memory instead of disk for the most recent partition
   b) The PostgreSQL query planner can prune partitions that cannot contain rows matching the query's WHERE clause — a query for `created_at >= '2026-03-01' AND created_at < '2026-04-01'` only scans the `orders_2026_03` partition instead of the entire table; for a table with 2 years of data (24 monthly partitions), partition pruning reduces I/O by up to 23/24 = 96%; this benefit requires the partition key to appear in the query's WHERE clause with a range that fits within partition boundaries
   c) Range partitioned tables use columnar storage for improved analytical query performance
   d) PostgreSQL automatically reorders data within each partition for sequential scan optimization

3. CloudNativePG is preferred over a manually managed PostgreSQL StatefulSet because:

   a) CloudNativePG provides better PostgreSQL performance than a standard PostgreSQL deployment
   b) A manually managed PostgreSQL StatefulSet does not handle failover (a primary pod crash requires manual promotion of a replica), backup (you must implement Barman or pg_dump yourself), rolling upgrades (risk of version mismatch between pods), or certificate rotation; CloudNativePG automates all of these: automated failover via Raft-based leader election, integrated Barman backup to object storage, controlled rolling upgrades, and PostgreSQL configuration management; operating PostgreSQL on Kubernetes without an operator is a significant operational burden that CNPG eliminates
   c) CloudNativePG provides stronger consistency guarantees than standard PostgreSQL replication
   d) CloudNativePG scales PostgreSQL horizontally across multiple write nodes

4. Consistent hashing is used for application-level sharding because:

   a) It guarantees that queries are always routed to the least loaded shard
   b) When adding a shard to a consistent hash ring, only 1/N of the keys need to move to the new shard (where N is the new total number of shards); with a simple modulo hash (`shard = hash(key) % N`), adding one shard changes N and requires a full redistribution — all keys move; with consistent hashing, the existing shards each give up 1/(N+1) of their keys to the new shard; this makes adding capacity online feasible; the tradeoff is uneven load distribution (which virtual nodes/replicas in the ring reduce)
   c) Consistent hashing uses a consensus protocol to ensure all shards agree on the routing table
   d) Consistent hashing is only needed when shard sizes differ by more than 10%

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the Brewbase database architecture for 1,000 stores with 100 orders/store/hour = 100,000 orders/hour. Calculate: (a) rows per year; (b) storage per year at 500 bytes/row; (c) PgBouncer configuration (`max_client_conn`, `default_pool_size`) for 200 application pods at 20 threads each; (d) partitioning strategy (range by month); (e) number of CNPG replicas needed for read scaling; (f) backup retention policy.
2. Implement automated partition management: a cron job (Kubernetes CronJob) that creates next month's partition on the 20th of each month and drops partitions older than 2 years. Test by advancing the partition creation date in a test environment.
3. Research pg_partman, the PostgreSQL partition management extension. How does it automate partition creation and dropping? What is a template partition? How would you migrate an existing unpartitioned `orders` table to a partitioned table with zero downtime? (Hint: research the `pg_partman` + logical replication migration approach.)

## 13. Lesson summary

PostgreSQL connection overhead (5-10MB per connection) limits direct connection counts; PgBouncer multiplexes thousands of application connections onto tens of real PostgreSQL connections using transaction pooling. Table partitioning splits large tables by range (time), hash (even distribution), or list (categorical); the query planner prunes irrelevant partitions, reducing I/O by up to 95%+. Application-level sharding with consistent hashing distributes data across multiple database servers with minimal key movement when shards are added. CloudNativePG manages PostgreSQL on Kubernetes: automated failover, backup to object storage, rolling upgrades, and PgBouncer pooler integration.

## 14. Further learning

- [CloudNativePG documentation](https://cloudnative-pg.io/docs/)
- [PgBouncer documentation](https://www.pgbouncer.org/)
- [PostgreSQL Table Partitioning](https://www.postgresql.org/docs/current/ddl-partitioning.html)
- [Consistent Hashing — Tom White](http://tom-e-white.com/2007/11/consistent-hashing.html)

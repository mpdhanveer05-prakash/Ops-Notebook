---
id: C26-L03
title: "Replication and consistency models"
course: C26
module: C26-M1
lesson_number: 3
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

Replication — keeping copies of data on multiple machines — is how distributed systems achieve availability and fault tolerance. But replication introduces a new problem: the copies diverge. A write to the primary is not immediately visible on replicas. A read from a replica may return stale data. This lesson maps the design space of replication strategies and consistency models, and makes the tradeoffs concrete by reproducing a real anomaly: a customer who reads from a PostgreSQL replica sees their own order as missing, even though they just placed it.

## 2. Prerequisites

- C26-L02: Time, clocks and ordering

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare single-leader, multi-leader, and leaderless replication and their failure behaviour
2. Distinguish linearizable, sequential, causal, and eventual consistency and session guarantees
3. Apply CAP and PACELC to explain the tradeoffs of a given datastore configuration
4. Measure replication lag and reproduce a read-your-writes violation with a PostgreSQL replica

## 4. Conceptual explanation

### Why replicate?

| Goal | Mechanism |
|---|---|
| **Fault tolerance** | If the primary fails, a replica takes over |
| **Read scaling** | Route reads to replicas to reduce primary load |
| **Latency** | Place replicas close to users (geo-distribution) |

The cost: replicas can be behind the primary. How far behind, and what guarantees you offer about reads from replicas, defines the consistency model.

### Single-leader replication

One node (the leader/primary) accepts all writes. Changes are replicated to followers (replicas/secondaries).

**Synchronous replication:** The write is not acknowledged to the client until at least one replica confirms it. Guarantees durability on the replica; adds write latency.

**Asynchronous replication:** The write is acknowledged immediately after the leader writes to its WAL. The replica applies changes later. Latency is minimal; replicas may lag seconds or minutes.

```
Client → Write to primary → ACK to client  (async: immediate)
Primary → replicate → replica1 (may lag 50–500ms under load)
Client → Read from replica1 → may see stale data
```

**PostgreSQL streaming replication:**
```sql
-- Check replication lag from primary
SELECT
    client_addr,
    state,
    pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) AS lag_bytes
FROM pg_stat_replication;

-- Check lag from replica
SELECT now() - pg_last_xact_replay_timestamp() AS replication_lag;
```

### Multi-leader replication

Multiple nodes accept writes. Each leader replicates to other leaders. Used for multi-datacenter deployments (write to nearest datacenter).

**Conflict problem:** If leader A and leader B both accept writes to the same row simultaneously, both replications arrive at the other leader with no natural ordering. Conflict resolution strategies: last-write-wins (LWW), custom merge function, operational transforms (CRDTs), or exposing conflicts to the application.

### Leaderless (quorum) replication

Amazon Dynamo-style: any node can accept a write. Writes are sent to W nodes; reads are sent to R nodes. If W + R > N (total replicas), reads and writes overlap — at least one node in the read set has the latest write.

```
N=3 replicas, W=2 write quorum, R=2 read quorum
Write: send to 2 of 3 → confirmed
Read: query 2 of 3 → at least 1 has the latest write (2+2>3)
```

**Anti-entropy:** Background process compares replicas and repairs divergence. Even with quorums, temporary inconsistency is possible (the quorum calculation assumes all nodes are up and communicating).

### Consistency models

Listed from strongest (most expensive) to weakest (cheapest):

| Model | Guarantee | Cost |
|---|---|---|
| **Linearizability** | Reads always see the latest completed write; operations appear instant | Requires coordination; high latency |
| **Sequential consistency** | All processes see operations in the same order; not necessarily real-time | Lower latency than linearizability |
| **Causal consistency** | Causally-related operations appear in causal order; concurrent ops may differ | Moderate; requires causal tracking |
| **Eventual consistency** | All replicas converge to the same value eventually; no timing guarantee | Lowest latency; highest availability |

**Session guarantees (practical middle ground):**

| Guarantee | Meaning |
|---|---|
| **Read-your-writes** | A process always sees its own writes in subsequent reads |
| **Monotonic reads** | A process never sees older data after seeing newer data |
| **Monotonic writes** | A process's writes are applied in order |
| **Writes follow reads** | If a process reads X and then writes Y, Y is applied after X |

Most applications need read-your-writes. Without it, a customer who places an order and immediately views their order list may see the order as missing.

### CAP theorem

Brewer (2000): In the presence of a **network partition**, a distributed system can provide either **Consistency** (every read returns the latest write) or **Availability** (every request receives a response), but not both.

- **CP systems** (choose consistency over availability): refuse requests if they cannot guarantee up-to-date data (HBase, Zookeeper, etcd)
- **AP systems** (choose availability over consistency): respond with potentially stale data during partitions (Cassandra, DynamoDB with eventual consistency, CouchDB)

**PACELC extension:** Even when there is No partition, there is a tradeoff between Latency and Consistency:
- **PA/EL** (partition: available; else: low latency): DynamoDB default, Cassandra
- **PC/EC** (partition: consistent; else: consistent): HBase, Zookeeper
- **PC/EL** (partition: consistent; else: low latency): MongoDB (surprising — achieves low-latency reads by allowing stale reads from secondaries)

### Failover risks

When a primary fails and a new leader is elected, any writes that were replicated asynchronously but not yet applied to the new leader may be lost. This is the asynchronous replication durability tradeoff: a write acknowledged by the primary but not yet replicated is lost on failover.

PostgreSQL with synchronous replication (`synchronous_commit = on`) prevents this but adds write latency equal to the replica round-trip.

## 5. Architecture and working principles

```mermaid
graph TD
    CLIENT["Client"]
    PRIMARY["PostgreSQL Primary\n(accepts writes)"]
    REPLICA["PostgreSQL Replica\n(read-only, may lag)"]
    APP["Application\n(reads from replica)"]

    CLIENT -->|"write: place_order"| PRIMARY
    PRIMARY -->|"async replication\n(100-500ms lag)"| REPLICA
    CLIENT -->|"read: view_orders"| APP
    APP -->|"SELECT"| REPLICA

    REPLICA -->|"stale data\n(order not yet here)"| APP
    APP -->|"'your order was not found'"| CLIENT

    style REPLICA fill:#ef6c00,color:#fff
    style CLIENT fill:#c62828,color:#fff
```

## 6. Real-world engineering examples

**GitHub's 2012 read-your-writes incident:** GitHub used MySQL with async replication. After merging a pull request, users were immediately redirected to the PR page. If the redirect hit a read replica that was 200ms behind, the PR appeared as "not found." GitHub's fix: after any write operation, always read from the primary for 2 seconds before switching back to replica reads. This is the "primary sticky" session guarantee.

**DynamoDB's eventual consistency tradeoff in Brewbase:** Suppose Brewbase uses DynamoDB (eventual consistency) for the inventory service. A customer adds the last scone to their cart (inventory_service writes stock=0). 300ms later, another customer queries inventory from a replica that hasn't received the update yet — it still shows stock=1. Both customers are shown "available" and both proceed to checkout. The system oversells one scone. This is an expected tradeoff for AP systems. Mitigation: use DynamoDB's strongly consistent reads (read quorum) for checkout, and eventual consistency only for catalog browsing.

## 7. Technical demonstration

```bash
# PostgreSQL streaming replication setup (not executed — lab reference)

# Primary configuration (postgresql.conf):
# wal_level = replica
# max_wal_senders = 3
# synchronous_commit = off  (async for this lab — to reproduce lag)

# Replica configuration (recovery.conf or standby.signal in PG 12+):
# primary_conninfo = 'host=postgres-primary port=5432 user=replication'

# Check replication lag during the lab:
# docker exec postgres-primary psql -U postgres -c \
#   "SELECT client_addr, state, pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) lag_bytes
#    FROM pg_stat_replication;"

# Reproduce read-your-writes violation:
# 1. Write a new order to the primary
# 2. Immediately read from the replica (before replication lag clears)
# 3. Order is missing from the replica's view

# Fix 1: Read from primary after write (sticky primary for 2 seconds)
# Fix 2: Read from primary if replica_lag > 500ms (lag-aware routing)
```

## 8. Hands-on lab

**Lab C26-LAB03: Read your own writes — or not**

Setup: PostgreSQL primary + streaming replica in Docker Compose.

1. Start the lab environment. Verify replication is working: `SELECT state FROM pg_stat_replication` on the primary.
2. Write a Brewbase order to the primary. Immediately query the replica for that order. With async replication, the order should be missing (or inconsistently present depending on timing). Confirm by measuring `pg_last_xact_replay_timestamp()` lag.
3. Use a Python script to inject continuous writes (100 orders/second) and concurrent reads from the replica. Record the percentage of reads that return stale data (order not found on replica when it exists on primary).
4. Implement Fix 1: in the application's database routing layer, route reads to the primary for 2 seconds after any write by the same session. Measure the percentage of stale reads — it should drop to zero.
5. Implement Fix 2: add a lag-aware router that queries `pg_last_xact_replay_timestamp()` and routes to the primary if lag > 500ms. Compare the two fixes: which produces higher read throughput? Which has lower latency?
6. Bonus: Enable `synchronous_commit = on` on the primary. Measure the write latency with and without sync replication. Confirm that read-your-writes violations disappear with sync replication.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Routing all reads to replicas without session guarantees | Users see their own writes as missing | Implement primary-sticky reads for 2 seconds after writes |
| Setting W+R ≤ N in a quorum system | Reads may miss the latest write | Ensure W + R > N; for N=3, use W=2, R=2 |
| Failing over to a replica without checking its replication lag | Acknowledged writes are lost | Use `pg_wal_lsn_diff` to verify replica is caught up before promoting |
| Using `max_wal_senders = 1` in production | A second replica cannot connect | Set `max_wal_senders` to the number of replicas plus monitoring connections |
| Not monitoring replication lag in production | Replica serves increasingly stale data without anyone noticing | Alert when `pg_last_xact_replay_timestamp() < now() - interval '30 seconds'` |

## 10. Best practices

1. **Define consistency requirements per read path** — write to primary (always), reads for inventory checkout (primary or strong quorum), reads for browsing (eventual/replica OK).
2. **Monitor replication lag actively** — alert when lag exceeds your SLA threshold (e.g., 30 seconds); replication lag during peak load can reach minutes.
3. **Never assume async replication provides durability** — a write acknowledged by the primary under async replication can be lost on failover; use `synchronous_commit = on` or `synchronous_commit = remote_write` for critical data.
4. **Test failover procedure regularly** — perform a planned failover in a staging environment quarterly; unplanned failovers under production load are not the time to discover the runbook is wrong.
5. **Use read-your-writes guarantees for all user-facing reads** — users who place orders and cannot immediately see them lose trust in the system; this is a correctness requirement, not just a performance preference.

## 11. Knowledge check

1. Why does asynchronous replication create a risk on failover?

   a) Async replication uses UDP packets that may be reordered, corrupting the replica's log
   b) With async replication, the primary acknowledges writes to the client before the replica has applied them; if the primary fails before the replica receives those writes, those acknowledged writes are lost on failover; the new primary (promoted replica) does not have them; the client received a successful acknowledgement for a write that no longer exists; this is an acknowledged data loss scenario — the primary promised durability and cannot deliver it after failure
   c) Failover is not possible with async replication; only synchronous replication supports it
   d) The replica's clock drift causes its WAL position to be incorrect after promotion

2. The read-your-writes session guarantee ensures:

   a) Any process reading a key will always see the globally latest write to that key
   b) A process always sees its own writes in subsequent reads — if process P writes X, then any read by process P to the same key will return X (or a later value); this does NOT guarantee that other processes see P's write immediately (that would require linearizability); it only guarantees self-consistency; without it, a user who places an order may query their order list from a stale replica and see the order as missing; this guarantee can be implemented by routing reads to the primary for a short window after any write from the same session
   c) Writes are always visible to all processes within 500ms globally
   d) All writes from a process are applied in the order they were sent

3. The CAP theorem's partition scenario refers to:

   a) The database's disk being partitioned into separate tablespaces
   b) A network partition: a split in the network that prevents some nodes from communicating with others — during a partition, a CP system (like etcd) will refuse writes on the minority partition rather than risk inconsistency; an AP system (like Cassandra) will accept writes on both sides of the partition, allowing them to diverge; when the partition heals, AP systems must reconcile divergent writes; the choice depends on the application's tolerance for stale reads vs. write unavailability during partition events
   c) A CPU cache partition that causes stale reads from L2 cache
   d) A Kubernetes NetworkPolicy that restricts pod-to-pod communication

4. PACELC extends CAP by:

   a) Adding "Efficiency" and "Latency" to the CAP acronym for three-way tradeoffs
   b) Observing that the CAP theorem only describes the tradeoff DURING a partition, but even when there is no partition (the else case in PACELC), there is a fundamental tradeoff between Latency and Consistency; a system that provides strong consistency even during normal operation must coordinate writes across replicas (adding latency) compared to a system that acknowledges writes immediately and applies them asynchronously (lower latency, potentially stale reads); PACELC makes the latency-consistency tradeoff explicit in the normal (non-partition) case
   c) Replacing "Availability" in CAP with "Atomicity" for transaction systems
   d) Extending CAP to cover cache-level consistency in addition to database-level consistency

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build the lag-aware router from Lab C26-LAB03. Publish it as a Python module that wraps SQLAlchemy's `create_engine`. The router should: (a) always route writes to the primary, (b) route reads from the same session to the primary for 2 seconds after any write, (c) route other reads to the replica if `pg_last_xact_replay_timestamp() > now() - interval '30 seconds'`, (d) fall back to the primary if the replica is unavailable.
2. Research CockroachDB's distributed SQL architecture. How does it achieve linearizable reads without a primary replica? What is the role of Raft in CockroachDB's data consistency? Compare its consistency guarantees to PostgreSQL async replication and PostgreSQL sync replication.
3. Research the tradeoffs of multi-leader replication for a Brewbase global deployment (EU + US + APAC). What are the benefits? What is the conflict resolution strategy you would choose for the `orders` table (which must be globally unique)? What is the conflict resolution strategy for the `inventory` table (which must never go below zero)?

## 13. Lesson summary

Replication provides availability and read scaling but introduces lag and potential inconsistency. Single-leader async replication is the most common PostgreSQL deployment, but acknowledged writes can be lost on failover. Consistency models range from linearizability (every read sees the latest write) to eventual consistency (replicas converge eventually). Session guarantees (read-your-writes, monotonic reads) provide practical middle ground. CAP theorem: during a network partition, choose CP (consistency, refuse requests on minority) or AP (availability, serve potentially stale data). PACELC adds: even without partition, choose EC (consistent but slower) or EL (eventually consistent but fast). The lab reproduces the most common production anomaly: read-your-writes violation when reads route to async replicas.

## 14. Further learning

- [Designing Data-Intensive Applications — Chapters 5 and 9 (Kleppmann)](https://dataintensive.net/)
- [PostgreSQL streaming replication documentation](https://www.postgresql.org/docs/current/warm-standby.html)
- [PACELC — Abadi (2012)](https://dbmsmusings.blogspot.com/2010/04/problems-with-cap-and-yahoos-little.html)
- [Amazon Dynamo paper](https://www.allthingsdistributed.com/files/amazon-dynamo-sosp2007.pdf)

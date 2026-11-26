---
id: C26-L21
title: "Design review — Brewbase at national scale"
course: C26
module: C26-M5
lesson_number: 21
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 150
---

## 1. Lesson introduction

This capstone lesson synthesises all of C26 by reviewing the actual Brewbase architecture at national scale — 50,000 stores, 5 million orders per day — and finding the design bugs that only appear at scale. The primary bug is a hot partition in Kafka caused by a skewed partition key: `store_id` causes flagship stores to dominate a single partition, creating consumer lag while other partitions are idle. We trace the bug from its first appearance in monitoring, diagnose it with Kafka partition metrics and consumer lag data, and design the fix.

## 2. Prerequisites

- C26-L10: Apache Kafka with KRaft (partition keys, consumer groups, lag)
- C26-L17: Scalability and performance models (Little's Law, USL)
- C26-L19: A system design method and back-of-the-envelope estimates
- C26-L16: High availability and failure domains

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Identify a hot partition bug from consumer lag metrics and partition-level throughput data
2. Design the fix: composite partition key, virtual sharding, or round-robin with explicit ordering
3. Conduct a system design review using the NALSD checklist
4. Identify at least five additional scale-related risks in the Brewbase architecture

## 4. The Brewbase national scale architecture

### Capacity (from C26-L19 estimation)

- **50,000 stores** across the US
- **100 orders/store/day** average = **5 million orders/day**
- **Peak QPS** (20× morning rush): `5M / 86,400 × 20 ≈ 1,160 order creations/second`
- **Kafka throughput**: 5 events/order × 500 bytes × 1,160 events/second = 2.9 MB/second
- **Kafka partitions**: at 100 MB/s per partition → 1 partition is sufficient for throughput; for parallelism, `partition_count = max_consumer_pods = 50` partitions
- **PostgreSQL**: 1,160 write QPS → needs PgBouncer (200 real connections) + 3 replicas for read scaling
- **Storage**: 5M × 1KB × 365 days = 1.8 TB/year (partitioned by range, monthly drops)

### The architecture diagram

```
Mobile/Web Clients
       ↓
Envoy Gateway (3 replicas, JWT auth, rate limiting via Valkey)
       ↓
orders-api (20 pods, PgBouncer → PostgreSQL primary + 2 replicas)
       ↓ (outbox relay)
Kafka (3 brokers, KRaft, 50 partitions, keyed by store_id) ← BUG HERE
       ↓
order-processor (KEDA, 1-50 pods, based on consumer lag)
       ↓
inventory-api (10 pods) + payments-api (10 pods)
       ↓
PostgreSQL (CloudNativePG, 1 primary + 2 replicas, range-partitioned by month)
Valkey (2 nodes, rate limit counters + menu cache + sessions)
Kafka (3 brokers, 50 partitions)
Linkerd mesh (mTLS, Golden Signals)
Prometheus + Loki + Tempo (observability)
```

## 5. The hot partition bug

### Symptoms (from monitoring, 3 months after national launch)

```
Kafka consumer group: order-processor
Alert: consumer lag > 10,000 messages on partition 7 (threshold: 1,000)

kafka-consumer-groups.sh output:
TOPIC          PARTITION  CURRENT-OFFSET  LOG-END-OFFSET  LAG
order-events   0          1,234,567       1,234,610       43
order-events   1          2,456,789       2,456,801       12
order-events   2          3,678,901       3,678,923       22
order-events   3          4,891,234       4,891,245       11
order-events   4          6,012,345       6,012,367       22
order-events   5          7,234,567       7,234,589       22
order-events   6          8,456,789       8,456,812       23
order-events   7          9,678,901       9,689,452       10,551  ← HOT PARTITION
order-events   8          11,890,123      11,890,145       22
...
order-events   49         59,891,234      59,891,257       23
```

Partition 7 has 10,551 messages of lag while all other partitions have < 50. Consumer lag is growing — it is not clearing.

### Root cause diagnosis

**Step 1: Which stores are going to partition 7?**

Partition assignment: `hash(store_id) % 50`

Identify which store_ids hash to partition 7:
```python
store_ids_on_partition_7 = [
    store_id for store_id in range(1, 50001)
    if hash(str(store_id).encode()) % 50 == 7
]
# Approx 1,000 store_ids map to partition 7
```

**Step 2: Check traffic per store for those store_ids**

```sql
SELECT store_id, COUNT(*) as order_count_today
FROM orders
WHERE created_at >= CURRENT_DATE
  AND store_id = ANY(ARRAY[...partition 7 stores...])
ORDER BY order_count_today DESC
LIMIT 10;
```

Result:
```
store_id  | order_count_today
----------+-----------------
1142      | 85,000
3891      | 72,000
7234      | 61,000
...
```

**Discovery:** Store 1142 (a flagship Times Square location) processes 85,000 orders/day — 17× the average store. Store 3891 (Grand Central) processes 72,000. Three flagship stores happen to hash to partition 7.

These three stores alone generate:
`(85,000 + 72,000 + 61,000) / 86,400 seconds = 2.5 orders/second`
Plus 997 other stores averaging 100/day: `997 × 100 / 86,400 = 1.15 orders/second`

Partition 7 receives 3.65 orders/second; average partition receives 1.16 orders/second — **3× the average load**.

**Step 3: Why is the consumer falling behind?**

Each order requires: inventory check (20ms) + payment processing (50ms) = 70ms per order.
Using Little's Law: at 3.65 orders/second × 70ms = 0.26 concurrent workers needed.
But the consumer only has 1 worker per partition (Kafka's guarantee) — so the consumer is using 0.26/1 = 26% of its single-threaded capacity. That should be fine.

**Further investigation:** The payment processor for flagship stores calls a fraud detection API for high-value orders. The fraud detection API has a 500ms p99 latency for large orders. High-value orders (Times Square) take 500ms instead of 50ms.

Revised calculation: 3.65 orders/second × 500ms (p99) = 1.83 concurrent workers. The consumer can handle 1 order at a time (single thread). **The consumer is overloaded at p99 latency.**

### The fix

**Option 1: Sub-partition the hot stores** (recommended)

Change partition key from `store_id` to `store_id:shard`:

```python
def get_partition_key(store_id: int, order_id: str, num_shards: int = 4) -> str:
    """
    For high-volume stores, distribute across multiple shards.
    For normal stores, use store_id directly (single shard).
    """
    HIGH_VOLUME_STORES = {1142, 3891, 7234}  # from monitoring

    if store_id in HIGH_VOLUME_STORES:
        # Distribute across 4 shards; shard by order_id for even distribution
        shard = int(order_id.replace('-', ''), 16) % num_shards
        return f"{store_id}:{shard}"
    else:
        return str(store_id)

# Producer side:
producer.produce(
    topic='order-events',
    key=get_partition_key(order['store_id'], order['id']).encode(),
    value=json.dumps(order).encode(),
)
```

**Consequence:** Orders for store 1142 now spread across 4 partitions (1142:0, 1142:1, 1142:2, 1142:3). Ordering is preserved within each shard but not across shards. For most order processing, this is acceptable — inventory and payment for different orders are independent.

**What is lost:** Total ordering for a single store's events across shards. If you need to process `store 1142`'s events in strict arrival order (e.g., for a "real-time store revenue total"), this approach fails. For that use case, see Option 3.

**Option 2: Increase parallelism per partition** (application-level)

Pull multiple messages from partition 7, process them in parallel within the consumer:

```python
consumer.assign([TopicPartition('order-events', 7)])

while True:
    messages = consumer.poll(timeout_ms=100, max_records=10)
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(process_order, msg) for msg in messages]
        for future in futures:
            future.result()  # wait for all to complete
    consumer.commit()       # commit after all 10 are processed
```

**Risk:** If processing fails mid-batch, all messages in the batch must be re-processed (at-least-once). With parallel processing, ordering is not preserved within the batch. Only use if order processing is idempotent and unordered.

**Option 3: Separate topic for high-volume stores**

```python
if store_id in HIGH_VOLUME_STORES:
    producer.produce('order-events-flagship', key=str(store_id), value=...)
else:
    producer.produce('order-events', key=str(store_id), value=...)
```

Flagship topic can have more partitions (e.g., 20 per flagship store) and a dedicated KEDA-scaled consumer group. This preserves strict per-store ordering within the flagship topic.

**Recommended fix for Brewbase:** Option 1 (sub-partitioning) for immediate relief + Option 3 (separate topic for flagship stores) for long-term scaling.

## 6. NALSD review of Brewbase at national scale

### Requirements review

| Requirement | Current Design | Risk |
|---|---|---|
| < 500ms p99 for order creation | Synchronous order creation + DB write; PgBouncer | At risk: PostgreSQL write QPS at 1,160/s may saturate connections at peak |
| At-least-once event delivery | Outbox pattern → Kafka | Covered |
| Zero-downtime deploys | Rolling deploy + expand-and-contract | Covered (C26-L18) |
| 99.9% availability | 20 orders-api pods, 3 AZs, PDB | At risk: single Kafka cluster (no cross-region) |
| Order events globally ordered per store | Kafka partition by store_id | Bug: hot partition breaks this under load |

### Five additional scale risks

**Risk 1: PostgreSQL write amplification at peak**

At 1,160 write QPS peak with 1 KB/write = 1.16 MB/s disk write. Plus WAL = 3–5× = 3.5–5.8 MB/s. Plus 2 replica streaming. The primary must sustain ~12 MB/s disk I/O. Need NVMe-backed storage (1+ GB/s), not standard SSD.

**Risk 2: Valkey rate limit counter hot key**

The gateway calls Valkey once per request for rate limiting. At peak 1,160 × 10 (menu + order requests) = 11,600 Valkey ops/second. A single Valkey node handles 1M ops/second — not at risk. But if Valkey is unavailable, all rate limits fail open — DDoS risk.

**Risk 3: KEDA over-scaling on lag spike**

A temporary consumer lag spike (Kafka broker restart during maintenance) could trigger KEDA to scale workers from 10 to 50 immediately. 50 workers × 50 database connections each = 2,500 connections to PostgreSQL — exceeds `max_connections`. Fix: set KEDA `maxReplicaCount = 20` and limit worker connection pool to 5 connections each = 100 connections max.

**Risk 4: Linkerd mesh overhead at scale**

50,000 orders/day × 5 inter-service calls each = 250,000 inter-service calls/day. The linkerd-proxy adds ~0.5ms per call. Total added latency per order: 5 × 0.5ms = 2.5ms. Within budget (< 500ms SLA). But at 1,160 QPS peak: 5,800 inter-service calls/second through Linkerd proxies. CPU budget for proxies: at ~100 CPU-ns per request × 5,800 req/s = 580 µs/s per pod = negligible. Not a risk.

**Risk 5: Single Kafka cluster (no cross-region)**

A Kafka broker failure (all 3 fail — unlikely but possible) means all order events stop flowing. KEDA would scale workers to 0 (no lag). When Kafka recovers, the outbox relay would publish all queued events. Workers would need to scale from 0 to 50 immediately. Load test this recovery scenario before it happens in production.

## 7. Applying C26 concepts to the design review

| Concept (lesson) | Application in Brewbase national scale review |
|---|---|
| Fallacies of distributed computing (L01) | Assumes network is reliable — Kafka broker failures need graceful handling |
| Lamport clocks / vector clocks (L02) | Not currently used; LWW ordering in event log → use Kafka offsets for ordering within partition |
| Replication and consistency (L03) | PostgreSQL primary for writes; replicas for reads; replication lag monitoring |
| Consensus and coordination (L04) | etcd (Kubernetes control plane); Kafka KRaft; CNPG leader election |
| Microservices boundaries (L05) | Brewbase services aligned to bounded contexts; no distributed monolith |
| API gateway (L06) | Envoy Gateway with Valkey rate limiting; JWT auth |
| Timeouts and retries (L07) | orders-api calls inventory-api with 500ms timeout, 3 retries, circuit breaker |
| Event-driven architecture (L08) | OrderPlaced event drives saga; choreography style |
| RabbitMQ (L09) | Used for in-store kitchen display queue (not for order events — that's Kafka) |
| Kafka (L10) | Order events backbone; **hot partition bug at store_id key** |
| Transactional outbox (L11) | orders-api → PostgreSQL outbox → relay → Kafka |
| Valkey caching (L12) | Menu cache (5-min TTL, jitter); session store; rate limit counters |
| Database pooling/partitioning (L13) | PgBouncer; orders table partitioned by month; CNPG |
| Istio / Linkerd (L14, L15) | Linkerd mesh (mTLS, Golden Signals); opaque ports for Kafka/Valkey |
| HA and failure domains (L16) | 3 AZs, TopologySpreadConstraints, PodDisruptionBudgets |
| Scalability models (L17) | KEDA on Kafka consumer lag; Little's Law for sizing |
| Stateful operations (L18) | CNPG rolling upgrades; expand-and-contract schema migrations |
| System design method (L19) | NALSD applied to national scale sizing |

## 8. Hands-on lab

**Lab C26-LAB21: Hot partition diagnosis and fix**

Setup: 3-broker Kafka (KRaft) + order-processor + Brewbase orders-api simulating 50,000 stores with realistic traffic distribution (Zipf distribution: top 0.1% of stores generate 10× average traffic).

1. Run the traffic generator with store_id-keyed partition assignment. After 5 minutes, check consumer lag per partition: `kafka-consumer-groups.sh --describe`.
2. Identify: which partition has the highest lag? Which store_ids map to it? (`hash(store_id) % partition_count`)
3. Correlate store traffic: query PostgreSQL for order count by store_id. Confirm the top-traffic stores are on the high-lag partition.
4. Apply fix 1: modify the producer to use `store_id:shard` for top-10 stores. Redeploy. Observe: lag on the previously hot partition drops to match others.
5. Apply fix 2: deploy a separate `order-events-flagship` topic with 20 partitions for the top-10 stores. Update the consumer to read from both topics. Verify: (a) flagship orders still processed correctly; (b) lag is distributed across 20 partitions.
6. Chaos test: kill 1 of 3 Kafka brokers. Observe: (a) partition leaders re-elect; (b) outbox relay pauses until a new leader is elected; (c) consumer lag rises during the outage, then clears when the broker recovers. Measure total downtime.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using store_id as partition key with skewed traffic | Hot partition: lag accumulates on the partition holding high-volume stores | Detect via per-partition lag monitoring; fix with sub-partitioning or separate topic |
| Setting KEDA maxReplicaCount without considering database connection limits | KEDA scales workers to 50; 50 × 50 = 2,500 DB connections; PostgreSQL crashes | Calculate max connections: `maxReplicaCount × pool_size ≤ max_connections` |
| Kafka topic with too few partitions for future scale | Partition count cannot be decreased; increasing requires rebalancing | Start with more partitions than you need (can't go back); 50 for 50K stores is appropriate |
| Not monitoring per-partition consumer lag | Hot partition accumulates lag silently until orders are severely delayed | Alert on max partition lag, not just total lag; `max(lag_per_partition) > threshold` |
| Flagship store in same partition as normal stores | Cannot independently scale processing for flagship vs normal stores | Use separate topics (or virtual shards) for high-volume tenants |

## 10. Best practices

1. **Monitor per-partition lag, not total lag** — total lag averages out hot partitions; a hot partition with 50,000 messages of lag and 49 cold partitions with 0 lag shows as 1,000 average — the alert fires too late.
2. **Choose partition keys for even distribution** — test with real traffic data before launch; use Zipf distribution (a few stores are very high traffic) in your load tests.
3. **Establish a maximum KEDA `maxReplicaCount` based on database connection budget** — always calculate `maxReplicaCount × connection_pool_size ≤ max_database_connections`.
4. **Design for the top 1% of tenants being 10×+ the average** — in B2B SaaS, power users are common; build sub-partitioning or separate topics before you need them.
5. **Conduct a design review at 10× planned scale** — estimates are for planned scale; design reviews should consider 10× that; find the next bottleneck before it hits production.

## 11. Knowledge check

1. The Brewbase hot partition bug (store_id key causing skewed partition load) is a specific instance of:

   a) The thundering herd problem, where many consumers compete for the same partition
   b) The write skew problem in distributed databases, where concurrent writes conflict
   c) Non-uniform key distribution in a hash-partitioned system — when the partition key is an application-domain identifier (store_id) with non-uniform traffic (some stores have 100× the traffic of others), the hash function distributes store_ids evenly across partitions but does not distribute traffic evenly; a partition that holds a few high-traffic stores may receive 10× the message rate of other partitions; this is a general problem in any hash-partitioned system (Kafka partitions, database shards, consistent hash rings) when the data has a Zipf-like distribution; the fix is always to either sub-partition the hot keys or use a different partition key that distributes traffic more evenly
   d) The thundering herd problem caused by simultaneous KEDA scale-ups during the morning rush

2. The recommended fix of `store_id:shard` as partition key is appropriate when:

   a) Strict total ordering for all events from a given store is required
   b) The ordering requirement is per-store but can tolerate messages from the same store being processed in parallel across shards — by appending a shard suffix to the store_id, related events (all events for store 1142) are still on the same partitions (shard 0, 1, 2, 3) rather than randomly distributed; events within each shard are ordered; events across shards are not; for typical order processing (charge payment for order A, reserve stock for order B — these are independent), cross-shard ordering is not required; for use cases requiring strict per-store ordering (e.g., real-time store revenue aggregation requiring events in exact arrival order), a separate single-partition topic per flagship store is needed
   c) When the hash function collisions exceed 5% of partition assignments
   d) When KEDA is configured with maxReplicaCount less than the partition count

3. The NALSD design review found that KEDA over-scaling is a risk because:

   a) KEDA has a known bug that scales workers to 10× the calculated target during reconnection
   b) A KEDA `maxReplicaCount` of 50 workers × 50 database connections each = 2,500 connections, which exceeds PostgreSQL's configured `max_connections`; when this happens during a lag spike (e.g., after a Kafka broker restarts), all 50 workers attempt to connect to PostgreSQL simultaneously; PgBouncer partially mitigates this but if `default_pool_size` is also too high, PgBouncer passes through connections until PostgreSQL rejects new ones; the fix requires calculating the connection budget: `maxReplicaCount × pool_size per worker ≤ PgBouncer default_pool_size`; and separately: `PgBouncer default_pool_size ≤ PostgreSQL max_connections - admin_reserve`
   c) KEDA cannot scale workers faster than the Kafka partition count allows
   d) PostgreSQL's connection limit is enforced per-schema, not per-database

4. The design review identified that the Brewbase architecture handles which C26 pattern correctly:

   a) At-exactly-once event delivery (by using Kafka transactions with `transactional.id`)
   b) At-least-once event delivery with idempotent consumers — the outbox pattern (C26-L11) ensures that every order committed to PostgreSQL eventually produces a Kafka event (at-least-once); the order-processor uses a `processed_events` deduplication table to handle redeliveries; this combination achieves effectively-once end-to-end semantics without requiring the operational complexity of Kafka transactions; the outbox relay may deliver an event twice (relay crash after publish before marking published=true), but the consumer's idempotency check prevents double-processing
   c) Exactly-once Kafka delivery using `enable.idempotence=true` on the producer alone
   d) Strongly consistent reads on the read replicas for all order status queries

**Answers:** 1-c, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Implement per-partition consumer lag monitoring in Prometheus: write a Kafka consumer metrics exporter that records `kafka_consumer_group_lag` with labels `{topic, partition, consumer_group}`. Create a Grafana alert that fires when `max(kafka_consumer_group_lag) by (partition) > 1000` for any partition. Test by injecting a hot partition scenario.
2. Design the Brewbase flagship store architecture: 500 flagship stores across the US that each generate 1,000 orders/hour. These stores need: (a) order processing latency < 200ms (vs 500ms for normal stores); (b) dedicated support SLA; (c) independent rollout of new features. Design the multi-tier architecture separating flagship and normal store traffic from Kafka through to PostgreSQL. What are the operational costs?
3. The design review found 5 risks. Assign each risk a probability (low/medium/high) and impact (low/medium/high) based on the Brewbase scenario. Create a risk matrix. For the top 2 risks (highest probability × impact), write a mitigation plan with specific Kubernetes and Kafka configuration changes.

## 13. Lesson summary

The Brewbase national scale design review revealed a hot partition bug: `store_id` as a Kafka partition key distributes stores evenly but not traffic evenly; flagship stores generate 10-100× average traffic, overloading their partition's consumer. Diagnosis: per-partition consumer lag metrics; the hot partition shows lag growing while others are near zero. Fix: composite partition key `store_id:shard` for high-volume stores (distributes traffic, loses strict total ordering) or separate topic for flagship stores (preserves ordering, easier to scale independently). The NALSD review also identified risks: PostgreSQL write amplification at peak, KEDA connection budget overflow, and single-cluster Kafka as a potential SPoF. All risks connect to specific C26 concepts — no new knowledge is needed, only the discipline to apply it systematically.

## 14. Further learning

- [Kafka: The Definitive Guide — Narkhede, Shapira, Palino](https://www.oreilly.com/library/view/kafka-the-definitive/9781491936153/)
- [Hot partition management in Kafka — Confluent Blog](https://www.confluent.io/blog/apache-kafka-at-scale/)
- [Zipf's Law in SaaS traffic distribution — stripe.com/blog](https://stripe.com/blog)
- [NALSD capstone: Designing systems at scale](https://sre.google/workbook/non-abstract-design/)

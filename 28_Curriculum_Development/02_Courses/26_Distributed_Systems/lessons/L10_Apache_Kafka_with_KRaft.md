---
id: C26-L10
title: "Apache Kafka with KRaft"
course: C26
module: C26-M3
lesson_number: 10
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 170
---

## 1. Lesson introduction

Kafka is a distributed commit log — a persistent, ordered, replayable stream of events. It is fundamentally different from RabbitMQ: messages are not deleted after consumption; each consumer group reads independently from its own offset; Kafka retains events for days, weeks, or forever. Kafka 4.0 removed ZooKeeper entirely — the KRaft (Kafka Raft) controller is now the only coordination mechanism. This lesson teaches Kafka's core abstractions and runs a single-node KRaft broker using the official Apache image.

> **Note:** DEP-27 affects Bitnami Kafka images. This course uses the official `apache/kafka` image in KRaft mode.

## 2. Prerequisites

- C26-L08: Event-driven architecture and delivery semantics
- C26-L04: Consensus, quorums and coordination

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain topics, partitions, offsets, consumer groups, and rebalancing
2. Configure producer acknowledgements, idempotence, and min.insync.replicas and explain the durability each gives
3. Run single-node Kafka in KRaft mode and publish Brewbase order events keyed for ordering
4. Measure and diagnose consumer lag and choose partition counts

## 4. Conceptual explanation

### The log abstraction

Kafka's core data structure is a distributed commit log: an ordered, immutable sequence of records. Producers append records. Consumers read from any point in the log using an offset. Records are retained for a configurable time (default: 7 days) or indefinitely (compact topics).

This is fundamentally different from a queue:
- **Queue:** message deleted after consumption; competing consumers share messages
- **Log:** message retained; each consumer group reads independently; multiple teams can consume the same event stream

```
Topic: order-events
Partition 0: [0: OrderPlaced{order_id: 1}] [1: OrderCompleted{order_id: 1}] [2: OrderPlaced{order_id: 3}] ...
Partition 1: [0: OrderPlaced{order_id: 2}] [1: OrderCancelled{order_id: 2}] ...
```

### Topics, partitions, and partition keys

**Topic:** A named stream of events. Similar to a RabbitMQ exchange + queue combination.

**Partition:** Topics are split into partitions for parallelism. Each partition is an ordered log on a single broker. Within a partition, ordering is guaranteed. Across partitions, there is no ordering guarantee.

**Partition key:** The key determines which partition a message goes to: `partition = hash(key) % num_partitions`. Choosing the right key ensures that related messages (e.g., all events for the same order) land in the same partition and are processed in order.

```python
# Brewbase: key by store_id to ensure all orders for a store are processed in order
producer.produce(
    topic='order-events',
    key=str(order['store_id']).encode(),   # same store → same partition → ordered
    value=json.dumps(order).encode(),
)
```

### Consumer groups and offsets

**Consumer group:** A group of consumers that together consume a topic. Each partition is assigned to exactly one consumer in the group. Consumers in the same group do not duplicate work.

**Offset:** The position in the log. Consumers commit offsets to Kafka (or manage them externally). On restart, the consumer resumes from the last committed offset.

**Rebalancing:** When a consumer joins or leaves the group, Kafka reassigns partitions among remaining consumers. During rebalancing, consumption stops briefly (seconds to minutes for large groups).

```python
consumer = KafkaConsumer(
    'order-events',
    bootstrap_servers='kafka:9092',
    group_id='order-processor',       # consumer group
    auto_offset_reset='earliest',     # start from beginning if no committed offset
    enable_auto_commit=False,         # manual offset management
    value_deserializer=lambda x: json.loads(x.decode('utf-8'))
)

for message in consumer:
    process_order(message.value)
    # Only commit offset after successful processing
    consumer.commit({
        TopicPartition(message.topic, message.partition): \
            OffsetAndMetadata(message.offset + 1, None)
    })
```

### Producer configuration: durability vs. throughput

| `acks` setting | Meaning | Risk | Use case |
|---|---|---|---|
| `acks=0` | Fire-and-forget; no acknowledgement | Highest loss risk | Telemetry, non-critical metrics |
| `acks=1` | Leader acknowledges | Loss if leader fails before replication | Moderate durability |
| `acks=all` (or `-1`) | All in-sync replicas (ISR) acknowledge | Highest durability | Financial events, order processing |

**min.insync.replicas:** When `acks=all`, the minimum number of replicas in the ISR that must acknowledge. If ISR < min.insync.replicas, the produce call fails. For N=3 replicas: `min.insync.replicas=2` tolerates 1 replica failure.

**Idempotent producer:** Prevents duplicate messages when the producer retries after a network failure. Kafka assigns each producer a PID (Producer ID) and sequence number. If a duplicate arrives, the broker detects and drops it.

```python
producer = KafkaProducer(
    bootstrap_servers='kafka:9092',
    acks='all',
    enable_idempotence=True,          # deduplicates retried produces
    value_serializer=lambda v: json.dumps(v).encode('utf-8'),
    key_serializer=str.encode,
    retries=5,
)
```

### Kafka KRaft (Kafka 4.0)

In Kafka 4.0, ZooKeeper was removed entirely. KRaft uses a metadata topic (`__cluster_metadata`) with a Raft log for all cluster coordination: topic configurations, partition assignments, broker registrations, and controller election.

```yaml
# Single-node KRaft configuration (for development labs)
# Official apache/kafka image — NOT Bitnami (DEP-27)
kafka:
  image: apache/kafka:3.9.0
  environment:
    KAFKA_NODE_ID: 1
    KAFKA_PROCESS_ROLES: broker,controller
    KAFKA_LISTENERS: PLAINTEXT://:9092,CONTROLLER://:9093
    KAFKA_ADVERTISED_LISTENERS: PLAINTEXT://kafka:9092
    KAFKA_CONTROLLER_LISTENER_NAMES: CONTROLLER
    KAFKA_LISTENER_SECURITY_PROTOCOL_MAP: CONTROLLER:PLAINTEXT,PLAINTEXT:PLAINTEXT
    KAFKA_CONTROLLER_QUORUM_VOTERS: 1@kafka:9093
    KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR: 1
    KAFKA_LOG_DIRS: /var/kafka/logs
  volumes:
    - kafka-data:/var/kafka/logs
  ports:
    - "9092:9092"
```

### Consumer lag

Consumer lag = latest offset − committed offset for a partition. A growing lag means the consumer is processing messages slower than they are produced.

```bash
# Check consumer lag using kafka-consumer-groups.sh
kafka-consumer-groups.sh --bootstrap-server kafka:9092 \
  --describe --group order-processor

# Output:
# TOPIC          PARTITION  CURRENT-OFFSET  LOG-END-OFFSET  LAG
# order-events   0          1234            1298            64
# order-events   1          2456            2510            54
```

**Causes of consumer lag:**
- Consumer processing is too slow (CPU, database writes)
- Too few consumers for the number of partitions (add consumers up to partition count)
- Rebalancing causing processing pause

### Partition count selection

Rule of thumb: `partitions = desired_throughput / per_partition_throughput`

For Brewbase:
- Desired throughput: 10,000 orders/second
- Per-partition throughput (limited by consumer processing): 500 orders/second
- Partitions needed: 10,000 / 500 = 20 partitions

More partitions = more parallelism but higher overhead (more file handles, more Raft overhead in KRaft). Start with 10–20 partitions for most use cases.

## 5. Architecture and working principles

```mermaid
graph TD
    OA["orders-api\n(producer, acks=all)"]
    K["Kafka (KRaft)\n(single-node dev)"]
    CG1["consumer group: order-processor\n(2 consumers × 10 partitions each)"]
    CG2["consumer group: analytics\n(reads same events independently)"]

    OA -->|"produce(key=store_id)"| K
    K -->|"partition 0–9"| CG1
    K -->|"partition 0–9"| CG2

    style K fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**LinkedIn's origin:** LinkedIn created Kafka (2011) to solve a specific problem: operational metrics and event data needed to be consumed by multiple teams (monitoring, analytics, ML recommendations, security). With a queue, each team needed their own queue — multiplying the producer's publish cost. With a log, all teams read from the same topic with independent consumer groups and offsets. LinkedIn now processes trillions of messages per day on Kafka.

**The hot partition problem at Brewbase national scale (preview of C26-L21):** When Brewbase keys orders by `store_id`, a flagship store with 10× the traffic of a regular store sends 10× the events to one partition. That partition becomes a bottleneck — the consumer for that partition falls behind (high lag) while other partitions are idle. The fix is to key on `store_id + shard` or use round-robin partitioning with explicit ordering within the consumer logic.

## 7. Technical demonstration

```bash
# Run single-node Kafka in KRaft mode (not executed — lab reference)
# docker compose up kafka -d

# Create a topic
# docker exec kafka kafka-topics.sh --create \
#   --bootstrap-server localhost:9092 \
#   --topic order-events \
#   --partitions 10 \
#   --replication-factor 1

# List topics
# docker exec kafka kafka-topics.sh --list --bootstrap-server localhost:9092

# Describe topic (show partitions, ISR)
# docker exec kafka kafka-topics.sh --describe \
#   --topic order-events --bootstrap-server localhost:9092

# Produce a test message
# echo '{"order_id": 1, "store_id": 42}' | \
#   docker exec -i kafka kafka-console-producer.sh \
#   --bootstrap-server localhost:9092 \
#   --topic order-events \
#   --property parse.key=true \
#   --property key.separator=: \
#   --property print.key=true

# Consume from beginning
# docker exec kafka kafka-console-consumer.sh \
#   --bootstrap-server localhost:9092 \
#   --topic order-events \
#   --from-beginning \
#   --group test-group

# Check consumer lag
# docker exec kafka kafka-consumer-groups.sh \
#   --bootstrap-server localhost:9092 \
#   --describe --group order-processor
```

## 8. Hands-on lab

**Lab C26-LAB10: Brewbase order events on Kafka**

Setup: Single-node Kafka (KRaft, official `apache/kafka` image) in Docker Compose. Memory budget: ~1–1.5GB for the broker.

1. Start Kafka and verify it is healthy: `kafka-topics.sh --list`.
2. Create topic `order-events` with 10 partitions.
3. Write a Python producer that publishes 1,000 Brewbase order events keyed by `store_id`. Run it.
4. Write a Python consumer group (`order-processor`) with 2 consumers. Each consumer logs: partition, offset, and `store_id`. Confirm that all events for the same `store_id` are processed by the same consumer (same partition assignment).
5. Scale to 4 consumers. Observe the rebalancing event in the consumer logs. Record: (a) how long the rebalancing took, (b) which partitions moved to the new consumers.
6. Check consumer lag using `kafka-consumer-groups.sh`. Throttle the consumer (add `time.sleep(0.1)` per message) and observe lag growing.
7. Set `acks=0` on the producer and kill Kafka during a large publish. Observe messages lost. Restart Kafka; set `acks=all, enable_idempotence=True`. Kill Kafka again during publish. Confirm no messages are lost (by comparing produced vs. consumed count).

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using Bitnami Kafka image (DEP-27) | Bitnami Broadcom images have changed terms; use official Apache image | Use `apache/kafka:3.9.0` from Docker Hub |
| `acks=1` with min.insync.replicas not set | Leader failure after `acks=1` but before replication = message loss | Use `acks=all` + `min.insync.replicas=2` for important topics |
| `auto_offset_reset='latest'` on a new consumer group | Consumer misses all events published before it started | Use `earliest` for new consumer groups that need full replay; `latest` only for real-time only |
| More consumers than partitions | Extra consumers sit idle; Kafka cannot assign more than one consumer per partition per group | Add more partitions (partition count must be ≥ consumer count for full utilisation) |
| Large messages (> 1MB) without increasing `message.max.bytes` | Produce fails with `MESSAGE_TOO_LARGE` | Increase `message.max.bytes` on broker and `max.request.size` on producer |

## 10. Best practices

1. **Use `acks=all` + `enable_idempotence=True` for all business-critical events** — financial events, order placements, and state-changing events must never be silently lost.
2. **Choose partition keys that distribute load evenly** — `store_id` is good if stores have similar traffic; if flagship stores have 100× the traffic, use `store_id + shard` to distribute more evenly.
3. **Monitor consumer lag per consumer group** — a growing lag for a consumer group means the consumer is falling behind production rate; add consumers (up to partition count) or optimise processing.
4. **Start with 10–20 partitions** — too few partitions limits parallelism; too many increases controller overhead and rebalancing time; resize only after measuring.
5. **Use official Apache Kafka images** — Bitnami Kafka images changed terms (DEP-27); use the official `apache/kafka` image for all new deployments.

## 11. Knowledge check

1. Kafka's log-based architecture differs from a message queue in that:

   a) Kafka uses TCP push delivery; message queues use polling
   b) Events in Kafka are retained after consumption and multiple independent consumer groups can read the same events at their own pace — an `analytics` consumer group and an `order-processor` consumer group both read all events on the same topic from their independent offsets; neither affects the other; a message queue delivers each message to one consumer and deletes it after acknowledgement; Kafka's model enables fan-out (many teams consuming the same events), replay (a new consumer group starts from the beginning), and event sourcing patterns; the tradeoff is that Kafka retains data on disk indefinitely (or until TTL/compaction), requiring more storage than a queue
   c) Kafka guarantees at-exactly-once delivery natively; queues only offer at-least-once
   d) Kafka processes messages in LIFO (last-in-first-out) order; queues use FIFO

2. Setting `acks=all` on a Kafka producer ensures:

   a) Every consumer in every consumer group has acknowledged processing the message
   b) All in-sync replicas (ISR) for the partition have written the message to their log before the broker acknowledges the produce call — combined with `min.insync.replicas=2` on a 3-replica setup, this means at least 2 replicas have durably stored the message; if the partition leader fails after this acknowledgement, one of the other 2 ISR replicas becomes leader and the message is not lost; `acks=all` adds latency proportional to the replica round-trip but prevents the acknowledged-but-then-lost scenario that `acks=1` has
   c) The message is replicated to all brokers in the Kafka cluster
   d) The consumer group has committed the offset before the producer receives the acknowledgement

3. Consumer lag is dangerous when it is:

   a) Above zero for more than 10 seconds
   b) Growing continuously — a steady non-zero lag (e.g., 100 messages) means the consumer is slightly behind production but processing at the same rate; this is normal; a continuously growing lag means the consumer cannot keep up with the production rate; at some point the lag will exceed the topic's retention period and the consumer group's committed offset will fall off the log's start, causing a data loss scenario (the consumer must reset to `earliest` or `latest`, losing events); growing lag requires investigation: is the consumer processing too slowly? Are there too few consumers? Is the consumer stuck on a poison message?
   c) Greater than 1,000 messages on a topic with more than 10 partitions
   d) Present in development environments but not production

4. Kafka 4.0 removed ZooKeeper because:

   a) ZooKeeper was licensed under GPL and caused compliance issues for Apache
   b) ZooKeeper was an external dependency that required its own cluster management, its own monitoring, and its own operational expertise; it was a bottleneck for Kafka scaling (all partition metadata changes went through ZooKeeper); KRaft (Kafka Raft) embeds metadata management directly into Kafka brokers using a dedicated metadata topic (`__cluster_metadata`) with a Raft log, eliminating the external ZooKeeper dependency; KRaft also scales to millions of partitions more efficiently than ZooKeeper, faster startup times, and simpler operations (one fewer system to manage)
   c) ZooKeeper could not support KRaft's new leader election algorithm
   d) ZooKeeper was not available on ARM (Apple Silicon) machines

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build the Brewbase Kafka order event pipeline: (a) producer with `acks=all`, `enable_idempotence=True`, keyed by `store_id`; (b) consumer group `order-processor` that processes orders and writes to PostgreSQL; (c) consumer group `analytics-sink` that writes events to a JSON file; (d) lag monitoring with alerting if lag > 1,000 messages. Submit the code and demonstrate both consumer groups running independently on the same events.
2. Research Kafka transactions. How do transactional producers work in Kafka? What is the `transactional.id` property? How does a Kafka transaction enable atomic writes across multiple topics? For Brewbase, how would you use a Kafka transaction to atomically write `OrderPlaced` to `order-events` AND update a PostgreSQL record in a single atomic operation? (Hint: they cannot be truly atomic — research the outbox pattern instead.)
3. Research Kafka Streams. How does it differ from using a plain Kafka consumer for stream processing? What is a KTable? How would Kafka Streams compute the total revenue per store per hour from the `order-events` topic in real time? Compare this approach to Apache Flink for the same use case.

## 13. Lesson summary

Kafka is a distributed commit log — ordered, persistent, and replayable. Topics are split into partitions (parallelism); each partition is an ordered log. Consumer groups allow multiple independent teams to consume the same topic. `acks=all` + `min.insync.replicas=2` provides strong durability. Idempotent producers prevent duplicate messages on retry. Consumer lag (committed offset vs. log-end offset) measures how far behind a consumer group is; continuously growing lag requires adding consumers or optimising processing. Partition key design determines load distribution — skewed keys create hot partitions. Kafka 4.0 uses KRaft (Kafka Raft) for all coordination; ZooKeeper has been removed. Use the official `apache/kafka` image — Bitnami images have changed terms (DEP-27).

## 14. Further learning

- [Apache Kafka documentation](https://kafka.apache.org/documentation/)
- [Kafka KRaft architecture](https://kafka.apache.org/documentation/#kraft)
- [Designing Event-Driven Systems — Ben Stopford (free book)](https://www.oreilly.com/library/view/designing-event-driven-systems/9781492038252/)
- [confluent-kafka-python documentation](https://docs.confluent.io/kafka-clients/python/current/overview.html)

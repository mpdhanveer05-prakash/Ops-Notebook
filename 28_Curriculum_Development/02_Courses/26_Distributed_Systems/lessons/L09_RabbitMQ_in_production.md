---
id: C26-L09
title: "RabbitMQ in production"
course: C26
module: C26-M3
lesson_number: 9
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

RabbitMQ is a battle-tested AMQP message broker used by hundreds of thousands of organisations. Brewbase uses it as the backbone for order processing: orders-api publishes to an exchange; a worker consumes from a queue and processes orders. This lesson makes RabbitMQ production-ready: quorum queues for durability, publisher confirms for delivery assurance, dead-letter exchanges for poison messages, and prefetch tuning for throughput.

## 2. Prerequisites

- C26-L08: Event-driven architecture and delivery semantics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure exchanges, bindings, quorum queues, publisher confirms, and consumer acknowledgements for reliable delivery
2. Configure dead-lettering, TTLs, and prefetch to control redelivery and throughput
3. Diagnose a growing backlog, a redelivery loop, and a memory alarm that blocks publishers

## 4. Conceptual explanation

### AMQP model

RabbitMQ implements AMQP 0-9-1. The key entities:

- **Exchange:** receives messages from producers; routes them to queues based on routing rules
- **Queue:** stores messages until consumed
- **Binding:** connects exchange to queue with a routing rule (routing key or headers)
- **Message:** has a routing key, headers, body, and delivery properties (persistent, TTL, etc.)
- **Virtual host (vhost):** namespace isolation; separate brokers within one RabbitMQ instance

```
Producer → Exchange → Binding (routing key) → Queue → Consumer
```

### Exchange types

| Type | Routing rule | Use case |
|---|---|---|
| **Direct** | Exact routing key match | Work queues (route `order.process` to workers) |
| **Topic** | Wildcard routing key (`*.created`, `order.#`) | Event fanout with filtering |
| **Fanout** | All bound queues receive a copy | Broadcast (send to all services) |
| **Headers** | Message header attribute matching | Complex routing by metadata |

```python
# Direct exchange: orders go to workers
channel.exchange_declare(exchange='orders', exchange_type='direct')
channel.queue_declare(queue='order-processing', durable=True, arguments={
    'x-queue-type': 'quorum'
})
channel.queue_bind(queue='order-processing', exchange='orders', routing_key='process')
```

### Classic vs quorum queues

**Classic queues:** Per-node with optional (deprecated) mirroring. Do not use mirrored classic queues in production — they have incorrect behaviour on network partition.

**Quorum queues:** Raft-based replication (requires 3+ nodes for fault tolerance, or single node for development). Correct durability guarantees on network partition. Required for production RabbitMQ 4.x.

**Streams:** Persistent log-style (append-only, offset-based consumption like Kafka). For high-throughput event streaming.

```yaml
# docker-compose.yml — RabbitMQ 4.x single node for development
rabbitmq:
  image: rabbitmq:4-management
  environment:
    RABBITMQ_DEFAULT_USER: brewbase
    RABBITMQ_DEFAULT_PASS: brewbase
  ports:
    - "5672:5672"    # AMQP
    - "15672:15672"  # Management UI
```

```python
# Declare a quorum queue
channel.queue_declare(
    queue='order-processing',
    durable=True,
    arguments={
        'x-queue-type': 'quorum',
        'x-delivery-limit': 3,              # dead-letter after 3 failures
        'x-dead-letter-exchange': 'orders-dlx',
        'x-dead-letter-routing-key': 'failed',
    }
)
```

### Publisher confirms

Publisher confirms are RabbitMQ's mechanism for the producer to know that the broker has accepted and persisted a message.

```python
# Enable publisher confirms
channel.confirm_select()

# Publish with confirm
channel.basic_publish(
    exchange='orders',
    routing_key='process',
    body=json.dumps(order).encode(),
    properties=pika.BasicProperties(
        delivery_mode=2,  # persistent message
        content_type='application/json',
    )
)

# Wait for confirm (synchronous — use async for production)
# In production: use channel.add_on_return_callback() for mandatory=True
# and handle NACKs from the broker
```

Without publisher confirms, a network failure between the producer and broker means the message may be silently lost (at-most-once delivery). With publisher confirms, the producer knows whether the message was accepted by the broker before returning success to the caller.

### Consumer acknowledgements

```python
def process_order(ch, method, properties, body):
    try:
        order = json.loads(body)
        # Process the order...
        result = process_order_in_db(order)
        # Only acknowledge after SUCCESSFUL processing
        ch.basic_ack(delivery_tag=method.delivery_tag)
    except Exception as e:
        logger.error(f"Failed to process order: {e}")
        # nack with requeue=False → goes to DLQ after delivery_limit
        ch.basic_nack(delivery_tag=method.delivery_tag, requeue=False)

channel.basic_qos(prefetch_count=10)  # process up to 10 messages at once
channel.basic_consume(queue='order-processing', on_message_callback=process_order)
channel.start_consuming()
```

**Prefetch count:** Controls how many unacknowledged messages the broker delivers to a consumer at once. High prefetch = high throughput but more in-flight work at risk on consumer crash. Low prefetch = low risk but low throughput.

**Requeue vs. dead-letter on nack:**
- `requeue=True`: message goes back to the head of the queue; use only for transient errors (database temporarily unavailable)
- `requeue=False`: message goes to DLQ (after delivery_limit); use for unrecoverable errors

### Dead-letter exchange and TTL

```python
# Dead letter exchange setup
channel.exchange_declare(exchange='orders-dlx', exchange_type='direct')
channel.queue_declare(queue='order-failed', durable=True)
channel.queue_bind(queue='order-failed', exchange='orders-dlx', routing_key='failed')

# A message lands in order-failed when:
# 1. Consumer NACKs with requeue=False and delivery count >= x-delivery-limit
# 2. Message TTL expires (x-message-ttl)
# 3. Queue length limit exceeded (x-max-length)
```

### Memory and disk alarms

RabbitMQ has a memory high-watermark (default: 40% of system RAM). When memory usage exceeds the watermark:
1. RabbitMQ blocks all producers (flow control)
2. Publishers receive a TCP backpressure signal — their `basic_publish` calls block
3. Consumers continue to drain the queue

**Diagnosis:**
```bash
# Check memory alarm
rabbitmqctl status | grep -A5 "memory"

# Via management API
curl -u admin:password http://rabbitmq:15672/api/nodes | python -m json.tool | grep -A3 "mem_alarm"

# Via Prometheus metrics (Prometheus plugin must be enabled)
# rabbitmq_node_mem_alarm == 1 → memory alarm active
# rabbitmq_queue_messages → queue depth
# rabbitmq_queue_messages_unacknowledged → in-flight messages
```

## 5. Architecture and working principles

```mermaid
graph TD
    OA["orders-api\n(publisher)"]
    EX["orders exchange\n(direct)"]
    Q["order-processing\n(quorum queue)"]
    W["worker\n(consumer, prefetch=10)"]
    DLX["orders-dlx\n(dead-letter exchange)"]
    DLQ["order-failed\n(DLQ)"]

    OA -->|"publish + confirm"| EX
    EX -->|"routing_key=process"| Q
    Q -->|"deliver (up to 10)"| W
    W -->|"basic_ack"| Q
    W -->|"basic_nack (requeue=False)"| Q
    Q -->|"after 3 failures"| DLX
    DLX --> DLQ
```

## 6. Real-world engineering examples

**The growing backlog at Brewbase:** A worker bug caused 100% of messages to be NACKed with `requeue=True`. The messages were immediately re-delivered (no delay), and immediately NACKed again. The queue depth stayed flat, but the broker's CPU was 100% re-queuing and re-delivering the same 100 messages at thousands of times per second. The broker's memory usage grew as it tracked redelivery counts. Fix: change the worker's error handling to `requeue=False` after the first failure + implement a DLQ.

**The memory alarm that blocked the checkout service:** A batch analytics job published 10 million messages to a RabbitMQ exchange in 30 seconds. The queue depth grew to 8 million. RabbitMQ's memory reached the 40% watermark. The checkout service (also a RabbitMQ publisher) was blocked — its `basic_publish` calls blocked for 20 minutes while the batch was processed. All new orders failed for 20 minutes. Fix: separate the analytics pipeline onto a dedicated RabbitMQ vhost with its own memory limit; use `x-max-length` on the analytics queue; use flow control at the application level.

## 7. Technical demonstration

```bash
# RabbitMQ management API — diagnose queue health
# (not executed — lab reference)

# List all queues with depth and consumer count
# curl -u brewbase:brewbase http://localhost:15672/api/queues | \
#   python -m json.tool | grep -E '"name"|"messages"|"consumers"'

# Check memory alarm
# curl -u brewbase:brewbase http://localhost:15672/api/nodes | \
#   python -m json.tool | grep -E '"mem_alarm"|"mem_used"|"disk_free_alarm"'

# Check specific queue details (DLQ, delivery count)
# curl -u brewbase:brewbase \
#   'http://localhost:15672/api/queues/%2F/order-processing' | python -m json.tool

# Enable Prometheus plugin (do once)
# docker exec rabbitmq rabbitmq-plugins enable rabbitmq_prometheus

# Prometheus metrics at http://localhost:15692/metrics
# Key metrics:
# rabbitmq_queue_messages_total{queue="order-processing"} = queue depth
# rabbitmq_queue_messages_unacknowledged_total = in-flight messages
# rabbitmq_channel_messages_published_total = publish rate
# rabbitmq_channel_messages_confirmed_total = confirmed rate
```

## 8. Hands-on lab

**Lab C26-LAB09: The queue that never drains**

Setup: Brewbase with `WORKER_CRASH_RATE=0.5` (50% of orders fail processing) and `WORKER_REQUEUE=true` (failed messages immediately requeued).

1. Start the lab environment. Within 60 seconds, observe: (a) queue depth (should not grow but CPU is high), (b) message delivery rate vs. confirm rate, (c) `x-delivery-count` on messages in the management UI.
2. Identify the poison message loop: messages are NACKed with `requeue=True` and immediately redelivered. Record the CPU usage of the RabbitMQ container during the loop.
3. Fix step 1 — set `requeue=False` on NACK. Observe: messages now dead-letter after 3 failures. The DLQ begins filling. The queue drains.
4. Fix step 2 — set `x-delivery-limit=3` and configure the DLQ. Verify: failed messages go to `order-failed` DLQ; successful messages are acknowledged normally.
5. Inject a memory alarm: publish 100,000 messages rapidly to a test queue. Observe: RabbitMQ's memory reaches the watermark; publishers block. Drain the queue; observe publishers unblocking. Configure `x-max-length=10000` on the test queue to prevent future memory alarms from this queue.
6. Add prefetch tuning: measure throughput at `prefetch_count=1`, `10`, `50`, `200`. Plot throughput vs. prefetch. Find the optimal prefetch for the lab's worker processing time (~50ms per order).

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Classic mirrored queues in RabbitMQ 4.x | Deprecated; incorrect behaviour on partition; not supported in RabbitMQ 4.x | Use quorum queues for all durable queues |
| NACKing with `requeue=True` for unrecoverable errors | Infinite redelivery loop; CPU spike; never-draining queue | Use `requeue=False`; configure delivery limit + DLQ |
| Publishing without publisher confirms | Messages silently lost on network failure | Enable confirms; handle NACKs from the broker |
| Prefetch = unlimited (or very high) | Consumer crash loses all in-flight messages | Set prefetch to 10–50× worker throughput/second |
| No DLQ configured | Poison messages blocked forever after reaching delivery limit | Always configure `x-dead-letter-exchange` on production queues |

## 10. Best practices

1. **Use quorum queues for all production durable queues** — classic mirrored queues are deprecated; quorum queues provide correct Raft-based durability.
2. **Always use publisher confirms for order-critical messages** — without confirms, a network disruption between publisher and broker silently drops messages.
3. **Set delivery-limit + DLQ on all queues** — without delivery-limit, a consumer that always fails keeps the message forever; delivery-limit + DLQ caps this.
4. **Monitor queue depth and consumer count** — a rising queue depth with consumers present indicates slow consumers or a worker bug; zero consumers means no one is processing.
5. **Enable the Prometheus plugin and alert on `rabbitmq_node_mem_alarm == 1`** — memory alarms block publishers silently; they are operational emergencies.

## 11. Knowledge check

1. Publisher confirms guarantee:

   a) That the consumer has successfully processed the message
   b) That the RabbitMQ broker has accepted and durably persisted the message — the producer receives a broker `ack` after the message has been written to the quorum queue's Raft log on a majority of nodes; this provides at-least-once delivery at the producer→broker boundary; publisher confirms do NOT guarantee consumer processing; they only guarantee that the broker will not lose the message; without publisher confirms, a network failure between producer and broker is silent — the producer believes the publish succeeded but the broker never received it
   c) That the message will be delivered to a consumer within 1 second
   d) That the message routing key matches at least one binding

2. The purpose of `basic_qos(prefetch_count=10)` is:

   a) To limit the total number of messages the broker stores in the queue to 10
   b) To limit the number of unacknowledged messages the broker delivers to this consumer at once — with prefetch=10, the consumer can have up to 10 in-flight messages; once 10 are unacknowledged, the broker stops delivering until at least one is acknowledged; this prevents a fast broker from overwhelming a slow consumer; it also controls the risk window — if the consumer crashes with prefetch=100, up to 100 messages are redelivered (or lost if not persistent); finding the right prefetch is a throughput-latency tradeoff: too low = underutilised consumer; too high = large redelivery blast on crash
   c) To set the minimum number of consumers required before the queue starts delivering messages
   d) To restrict message delivery to 10 messages per second (rate limiting)

3. A quorum queue provides better guarantees than a classic mirrored queue because:

   a) Quorum queues use UDP for lower replication latency
   b) Quorum queues use Raft consensus for replication — a message is only confirmed to the producer after a quorum (majority) of nodes have written it to their log; on network partition, the minority partition refuses to accept new writes; classic mirrored queues used asynchronous mirroring and had a "split-brain" vulnerability where both sides of a partition could accept writes independently, leading to data divergence and potential message loss when the partition healed; quorum queues have correct partition semantics at the cost of slightly higher write latency (waiting for quorum acknowledgement)
   c) Quorum queues support at-exactly-once delivery natively; classic queues only support at-most-once
   d) Quorum queues persist messages to disk synchronously; classic queues use asynchronous disk writes

4. When a RabbitMQ memory alarm fires:

   a) The broker automatically rejects all new message publishes with a 503 error
   b) The broker sends a TCP backpressure signal to all publishers, blocking their `basic_publish` calls until memory drops below the threshold — publishers experience their publish calls hanging; consumers are not affected and continue processing; the memory alarm is resolved by consumers draining the queues or by an operator manually clearing the high-watermark; this is a silent failure from the publisher's perspective without monitoring; the alert is `rabbitmq_node_mem_alarm == 1` in Prometheus
   c) The broker closes all connections and restarts automatically
   d) The broker switches all queues to disk-only mode until memory recovers

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a production-ready Brewbase order processing pipeline with RabbitMQ: (a) direct exchange (`orders`) with quorum queue (`order-processing`), delivery limit 5, DLQ (`order-failed`); (b) publisher confirms with retry on NACK; (c) consumer with `prefetch_count=20`, acknowledgement after DB commit, NACKs with `requeue=False` on unrecoverable errors; (d) Prometheus metrics and Grafana dashboard showing queue depth, consumer count, and publish/confirm rate. Submit the Python code and dashboard JSON.
2. Research RabbitMQ Streams (the stream queue type, available since RabbitMQ 3.9). How do streams differ from quorum queues? What is the offset-based consumption model? When would you choose a stream over a quorum queue for Brewbase? What are the tradeoffs?
3. Research flow control and backpressure in AMQP 0-9-1. How does RabbitMQ's per-connection credit system work? What is the difference between producer throttling (via publisher confirms) and broker-level flow control (memory alarm)? How should a producer handle the case where `basic_publish` blocks indefinitely due to a memory alarm?

## 13. Lesson summary

RabbitMQ 4.x uses AMQP 0-9-1. Exchanges route messages to queues via bindings. Use quorum queues for all production durable queues — classic mirrored queues are deprecated and have incorrect partition behaviour. Publisher confirms ensure at-least-once delivery at the producer→broker boundary. Consumer acknowledgements (basic_ack/nack) must be sent after successful processing — acknowledging before processing risks data loss. DLQ + delivery-limit prevents poison message loops. Prefetch tuning (prefetch_count=10–50) balances throughput and redelivery risk. Memory alarms (40% of RAM) block all publishers — alert and monitor proactively. The Prometheus plugin exposes queue depth, consumer count, and memory metrics for Grafana dashboards.

## 14. Further learning

- [RabbitMQ documentation — quorum queues](https://www.rabbitmq.com/docs/quorum-queues)
- [RabbitMQ publisher confirms](https://www.rabbitmq.com/docs/confirms)
- [RabbitMQ flow control and alarms](https://www.rabbitmq.com/docs/alarms)
- [RabbitMQ 4.x release notes](https://www.rabbitmq.com/blog/2024/08/07/rabbitmq-4.0-release-candidate-1)

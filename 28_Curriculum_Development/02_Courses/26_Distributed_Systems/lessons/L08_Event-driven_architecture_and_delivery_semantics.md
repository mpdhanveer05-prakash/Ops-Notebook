---
id: C26-L08
title: "Event-driven architecture and delivery semantics"
course: C26
module: C26-M3
lesson_number: 8
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 110
---

## 1. Lesson introduction

Synchronous request-response has a fundamental problem: the caller must wait while the callee processes the request. When the work is long-running (send a confirmation email, charge a payment, update a recommendation model), this wait is wasted time for the caller and creates tight coupling between services. Event-driven architecture replaces synchronous calls with asynchronous events: the caller publishes an event ("order placed") and continues; interested services consume the event in their own time. This lesson teaches the vocabulary — commands, events, queues vs. logs, delivery semantics — that all later messaging labs depend on.

## 2. Prerequisites

- C26-L05: Microservices, boundaries and communication styles

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Distinguish commands, events, and queries, and queues from logs/streams
2. Explain at-most-once, at-least-once, and effectively-once delivery and what each requires of producers and consumers
3. Compare choreography and orchestration and design a saga with compensating actions

## 4. Conceptual explanation

### Commands, events, and queries

**Command:** "Do this thing." Sent to a specific service that processes it. Response expected. Examples: `PlaceOrder`, `ChargePayment`, `ReserveStock`. Commands can fail and return errors.

**Event:** "This happened." Published to all interested consumers. No specific recipient. No response expected. Examples: `OrderPlaced`, `PaymentCharged`, `StockReserved`. Events are facts about the past — they cannot fail (the fact already happened).

**Query:** "Tell me the current state." Sent to a specific service. Response expected (the current state). Pure query — no side effects. Examples: `GetOrder`, `GetStock`.

**Why this matters:** Mixing event semantics with command semantics creates bugs. An event processed twice should be idempotent (processing `OrderPlaced` twice should not create two orders). A command processed twice may not be idempotent — sending the same payment command twice charges twice.

### Message queues vs event logs/streams

| Dimension | Message queue | Event log/stream |
|---|---|---|
| **Model** | Work items (tasks) consumed once | Ordered log of events; consumers track their position |
| **Consumption** | Competing consumers: one consumer per message | Each consumer group reads all events independently |
| **Retention** | Messages deleted after consumption (or DLQ) | Events retained for configurable duration (days to forever) |
| **Replay** | Not supported (message is gone after consumption) | Supported: reset offset to re-read historical events |
| **Ordering** | FIFO within a queue | Strict ordering within a partition |
| **Example** | RabbitMQ queues | Kafka topics |

**When to use a queue:** background jobs (send email, process image), work distribution (N workers compete for tasks), one-consumer workflows.

**When to use a log/stream:** event sourcing, audit trails, feeding multiple downstream consumers (analytics, notifications, ML) from a single event stream, replay for new consumers, real-time streaming pipelines.

### Delivery semantics

| Semantic | Producer behavior | Consumer behavior | Risk |
|---|---|---|---|
| **At-most-once** | Fire-and-forget (no retry) | No acknowledgement | Messages may be lost |
| **At-least-once** | Retry until acknowledged | Idempotent processing required | Messages may be delivered multiple times |
| **Effectively-once** | Idempotent producer + transactional publish | Idempotent consumer + deduplication | Complex; requires coordination |

**"Exactly-once" is a misnomer:** Exactly-once processing cannot be guaranteed by the broker alone. The broker can deduplicate messages at the network level (Kafka idempotent producer). But consumer-side processing of a message must also be idempotent — the consumer may crash after processing but before committing the offset, causing re-processing on restart. "Effectively-once" is the more accurate term: the system appears to process each message exactly once from the application's perspective, through a combination of broker deduplication + consumer idempotency.

**Ordering guarantees:**
- RabbitMQ queue: FIFO within a single queue (not across queues)
- Kafka: strict ordering within a partition; no ordering across partitions
- Kafka keyed messages: messages with the same key go to the same partition → ordered processing for that key

**Dead-letter queues (DLQ) and poison messages:**
A poison message is one that cannot be processed successfully (deserialization error, business logic rejection). Without a DLQ, a failed message blocks the queue indefinitely (if re-queued on failure). The DLQ captures messages that have failed N times for manual inspection.

### Choreography vs orchestration

**Choreography:** Each service reacts to events and publishes its own events. No central coordinator.

```
orders-api publishes: OrderPlaced
inventory-api subscribes: OrderPlaced → reserves stock → publishes: StockReserved
payments-api subscribes: StockReserved → charges payment → publishes: PaymentCharged
kitchen-api subscribes: PaymentCharged → queues preparation → publishes: OrderReady
```

**Orchestration:** A central orchestrator sends commands to each service and coordinates the flow.

```
order-orchestrator:
  1. command inventory-api: ReserveStock
  2. command payments-api: ChargePayment
  3. command kitchen-api: QueuePreparation
  4. publish: OrderCompleted
```

**Saga pattern:** A sequence of local transactions across services, each with a compensating transaction on failure.

```
Brewbase order saga (choreography style):

Steps:
1. orders-api: create order (status=pending)
2. inventory-api: reserve stock
3. payments-api: charge payment
4. kitchen-api: start preparation
5. orders-api: mark order complete

Compensating transactions (on failure at step N):
- If step 3 fails (payment declined): inventory-api: release reservation; orders-api: cancel order
- If step 4 fails (kitchen system down): payments-api: refund; inventory-api: release; orders-api: cancel
```

**Choreography tradeoffs:** easier to add new consumers; harder to track the overall flow; debugging requires cross-service correlation.

**Orchestration tradeoffs:** easier to track flow state; central coordinator is a single point of failure; harder to add new consumers.

### Schema evolution and contracts

Consumers and producers in an event-driven system must agree on message schemas. When schemas change:
- **Backward compatible:** add optional fields; existing consumers ignore them
- **Forward compatible:** remove optional fields; new consumers handle their absence
- **Breaking change:** changing field types, removing required fields, renaming fields

Schema registries (Confluent Schema Registry, Apicurio) enforce compatibility at publish time.

## 5. Architecture and working principles

```mermaid
graph TD
    OA["orders-api\n(publisher)"]
    RMQ["RabbitMQ\n(message broker)"]
    WORKER["worker\n(subscriber)"]
    INV["inventory-api"]
    PAY["payments-api"]
    DLQ["Dead Letter Queue\n(failed messages)"]

    OA -->|"OrderPlaced event"| RMQ
    RMQ -->|"deliver message"| WORKER
    WORKER -->|"reserve stock"| INV
    WORKER -->|"charge payment"| PAY
    WORKER -->|"ack (success)"| RMQ
    WORKER -->|"nack (after 3 retries)"| RMQ
    RMQ -->|"dead-letter"| DLQ
```

## 6. Real-world engineering examples

**Shopify's Black Friday event backbone:** Shopify processes millions of orders on Black Friday. Their checkout service publishes `OrderPlaced` events to Kafka. Downstream consumers (inventory reservation, payment processing, email notifications, analytics, fraud detection) each consume independently from their own consumer group offset. This fan-out model allows each consumer to scale independently (payment processing needs more resources than email) and allows new consumers to be added without changing the checkout service. If a consumer is down during Black Friday, it replays from its last committed offset when it recovers — no events are lost.

**The saga compensation bug:** A food delivery company implemented a choreographed saga: order created → delivery driver dispatched → payment charged. When payment declined (step 3), the compensating transaction cancelled the order. But the compensating transaction for dispatching the driver was not implemented — the driver was already en route when the order was cancelled. The driver arrived with no order to pick up. The fix was to add `DriverDispatchCancelled` as a compensation event that the driver dispatch service handled.

## 7. Technical demonstration

```python
# At-least-once delivery with idempotent consumer (RabbitMQ)
# (not executed — reference implementation)

import json
import pika
import psycopg2

def process_order_idempotently(ch, method, properties, body):
    """Process an OrderPlaced event exactly once using a deduplication table."""
    event = json.loads(body)
    order_id = event["order_id"]

    with psycopg2.connect(DB_URL) as conn:
        with conn.cursor() as cur:
            # Idempotency check: has this order already been processed?
            cur.execute(
                "INSERT INTO processed_events (order_id) VALUES (%s) ON CONFLICT DO NOTHING",
                (order_id,)
            )
            if cur.rowcount == 0:
                # Already processed: acknowledge without re-processing
                ch.basic_ack(delivery_tag=method.delivery_tag)
                return

            # Process the order (reserve stock, etc.)
            reserve_stock(conn, order_id, event["items"])
            conn.commit()

    # Only acknowledge AFTER successful processing and commit
    ch.basic_ack(delivery_tag=method.delivery_tag)
```

## 8. Hands-on lab

**Lab C26-LAB08: Browser simulation — delivery semantics**

This lesson's lab runs in the browser (SIM-DIST simulation): configure at-most-once, at-least-once, and effectively-once delivery, inject failures (producer crash before ack, consumer crash after processing before ack), and observe which messages are lost vs. duplicated in each configuration.

For the full hands-on lab, complete C26-LAB09 (RabbitMQ) and C26-LAB11 (idempotent consumer with outbox).

Concept exercise (complete before the next lesson):
1. For Brewbase, classify each inter-service call as either command, event, or query. Document the classification in a table.
2. For the order placement saga (see section 4), write the full saga with compensating transactions for every failure scenario.
3. Choose choreography or orchestration for Brewbase's order saga. Justify the choice with at least two specific reasons (not just "choreography is simpler").

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Processing a message without an idempotency check under at-least-once delivery | Duplicate messages processed multiple times; duplicate orders, duplicate charges | Insert into a `processed_events` table before processing; skip if already exists |
| Acknowledging a message BEFORE processing it completes | Message is removed from the queue before processing succeeds; message is lost on consumer crash | Always acknowledge AFTER a successful commit |
| Publishing an event BEFORE the database transaction commits | Consumer receives event but database has no matching record | Publish inside the transaction (or use the outbox pattern — C26-L11) |
| Treating events as commands (expected one specific consumer) | Adding a new consumer breaks the semantic assumption | Events should be consumable by any number of consumers; design events as facts, not instructions |
| Missing compensating transactions in a saga | Partial saga completion leaves data in an inconsistent state | Write compensating transactions before writing the saga steps; test failure scenarios explicitly |

## 10. Best practices

1. **Design events as immutable facts** — `OrderPlaced` with a payload is a fact; `PlaceOrder` is a command; keep them semantically distinct.
2. **At-least-once + idempotent consumer = effectively-once** — this is the most practical and common approach; exactly-once at the broker level adds significant complexity for marginal benefit.
3. **Always implement compensating transactions before going to production** — a saga without compensation is a data corruption waiting to happen; the happy path is easy, the failure path is what matters.
4. **Use dead-letter queues for all production queues** — without a DLQ, a poison message blocks the queue; a DLQ allows the queue to drain while the failed message is handled manually.
5. **Choose choreography for simple, stable event flows; orchestration for complex, long-running sagas** — a saga with 8+ steps or conditional branching is easier to implement and debug as an orchestrated workflow.

## 11. Knowledge check

1. "Exactly-once" delivery is described as "effectively-once" because:

   a) Modern message brokers can only guarantee at-most-once; at-least-once requires application code
   b) Even if the broker deduplicates messages at the network level (producer idempotency), the consumer may crash after processing a message but before committing its offset; on restart, the broker will redeliver the message; for the system to appear to process each message exactly once, the consumer must implement application-level idempotency (e.g., a deduplication table); "effectively-once" reflects that this requires both broker-level and application-level coordination, not just a broker setting
   c) Exactly-once is only achievable with Kafka; RabbitMQ cannot support it
   d) Exactly-once requires the producer and consumer to be the same application

2. At-least-once delivery requires the consumer to implement idempotency because:

   a) Message brokers always deliver messages in duplicate as a performance optimization
   b) Under at-least-once delivery, the broker will redeliver a message if it does not receive an acknowledgement within a timeout — this can happen when the consumer processes the message successfully but crashes before sending the acknowledgement; the consumer restarts and receives the message again; without idempotency, the same order is processed twice; with idempotency (checking a `processed_events` table before processing), the second delivery is detected and ignored without side effects
   c) At-least-once delivery automatically creates duplicate messages to prevent loss
   d) Message brokers under at-least-once delivery route messages to two consumers in parallel

3. The key difference between choreography and orchestration in a saga is:

   a) Choreography uses REST; orchestration uses messaging
   b) In choreography, each service reacts to events published by others and publishes its own events — there is no central coordinator; each service only knows about the events it subscribes to and publishes; in orchestration, a central coordinator explicitly commands each service in sequence and handles failures; choreography is more decoupled (easy to add consumers) but harder to trace the overall flow; orchestration is easier to reason about and debug but the central coordinator is a single point of failure and coupling point; for Brewbase's order saga with 4–5 steps, either works; for complex sagas with branching logic and timeouts, orchestration (or Temporal.io) is typically easier to maintain
   c) Choreography guarantees exactly-once delivery; orchestration guarantees at-least-once
   d) Orchestration requires a Raft cluster for coordinator leader election; choreography does not

4. A dead-letter queue is needed because:

   a) RabbitMQ deletes all messages after 7 days by default; DLQs extend retention
   b) Without a DLQ, a poison message (one that cannot be processed successfully) will be requeued after failure and immediately redelivered; this creates an infinite loop of delivery and failure that blocks all other messages in the queue; the DLQ captures messages that have failed N times (the delivery-limit), allowing the queue to drain normally while the failed message is held for manual inspection and debugging; every production queue should have a DLQ configured
   c) DLQs provide at-exactly-once delivery by storing duplicate messages for deduplication
   d) Dead-letter queues are only needed for Kafka; RabbitMQ automatically handles poison messages

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the complete event schema for Brewbase's order saga: `OrderPlaced`, `StockReserved`, `StockReservationFailed`, `PaymentCharged`, `PaymentDeclined`, `OrderCompleted`, `OrderCancelled`. For each event, write the JSON schema (fields, types, required/optional). Document which service publishes each event and which services subscribe.
2. Research the CQRS (Command Query Responsibility Segregation) pattern. How does it separate the write model (commands) from the read model (queries) in an event-driven system? What is the relationship between CQRS and event sourcing? Give an example of how CQRS would apply to Brewbase's order history feature (a customer views all past orders).
3. Research the Saga pattern vs. the Two-Phase Commit (2PC) protocol. What is the fundamental difference in how they handle distributed transactions? Why is 2PC generally avoided in microservices? What consistency guarantee does a saga provide, and when is that weaker guarantee acceptable?

## 13. Lesson summary

Events are immutable facts about the past; commands are requests to do something; queries are requests for current state. Message queues (RabbitMQ) deliver work items to competing consumers; event logs (Kafka) retain ordered events for independent consumer groups. Delivery semantics: at-most-once (may lose messages), at-least-once (may deliver duplicates, requires idempotent consumer), effectively-once (at-least-once + application idempotency). Sagas coordinate distributed transactions through a sequence of local transactions with compensating actions on failure. Choreography (each service reacts to events) decouples services; orchestration (central coordinator) makes flow easier to trace. Dead-letter queues prevent poison messages from blocking queues indefinitely.

## 14. Further learning

- [Enterprise Integration Patterns — Hohpe & Woolf (book)](https://www.enterpriseintegrationpatterns.com/)
- [Saga pattern — Richardson Microservices Patterns](https://microservices.io/patterns/data/saga.html)
- [CQRS and Event Sourcing — Martin Fowler](https://martinfowler.com/bliki/CQRS.html)
- [The Log: What every software engineer should know — Jay Kreps](https://engineering.linkedin.com/distributed-systems/log-what-every-software-engineer-should-know-about-real-time-datas-unifying)

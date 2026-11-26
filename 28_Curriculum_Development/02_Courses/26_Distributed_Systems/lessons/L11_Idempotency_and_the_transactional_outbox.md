---
id: C26-L11
title: "Idempotency and the transactional outbox"
course: C26
module: C26-M3
lesson_number: 11
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 120
---

## 1. Lesson introduction

The hardest problem in distributed systems is not network failures — it is knowing what happened after a failure. When an orders-api writes an order to PostgreSQL and then publishes an `OrderPlaced` event to Kafka, there are exactly three bad outcomes: (1) database write succeeds, event publish fails; (2) database write fails, event publish succeeds; (3) both fail. The dual-write problem is that you cannot atomically write to two different systems. This lesson teaches idempotency keys and the transactional outbox pattern — the standard solution to making distributed writes safe and consistent.

## 2. Prerequisites

- C26-L08: Event-driven architecture and delivery semantics
- C26-L10: Apache Kafka with KRaft
- C26-L03: Replication and consistency models

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the dual-write problem and why it causes data inconsistency
2. Implement idempotency keys at the API and consumer layer
3. Design and implement the transactional outbox pattern with a Kafka relay
4. Choose between outbox, Kafka Transactions, and Change Data Capture (CDC)

## 4. Conceptual explanation

### The dual-write problem

```
Orders API (the broken approach):

1. INSERT INTO orders VALUES (...);           ← PostgreSQL write
2. producer.produce('order-events', event);   ← Kafka publish

Failure scenarios:
- Crash between step 1 and step 2: order exists in DB, event never published
  → inventory never reserved, payment never charged
  → ORDER STUCK

- Step 1 succeeds, step 2 returns network timeout:
  Did Kafka receive it? Unknown.
  Retry step 2: possible duplicate event
  → possible double-charge
```

This is called the **dual-write problem**: you cannot atomically write to a database and a message broker. If you try, you will have inconsistencies under failure.

### Idempotency keys

An idempotency key is a client-generated unique token that the server uses to deduplicate requests. If the client retries a request (network timeout, 5xx), the server processes it at most once.

**API-level idempotency:**

```python
# Client: generate a UUID for each distinct operation
import uuid

idempotency_key = str(uuid.uuid4())
response = requests.post(
    'https://api.brewbase.io/orders',
    json={"store_id": 42, "items": [...]},
    headers={"Idempotency-Key": idempotency_key}
)
# If network fails: retry with the SAME idempotency key
# Server returns the cached response from first execution
```

**Server-side idempotency store:**

```python
def create_order(request):
    idempotency_key = request.headers.get("Idempotency-Key")
    if not idempotency_key:
        return 400, "Idempotency-Key header required for order creation"

    with db.transaction():
        # Check if this key has already been processed
        existing = db.execute(
            "SELECT response_body, response_status FROM idempotency_keys WHERE key = %s",
            (idempotency_key,)
        ).fetchone()

        if existing:
            # Replay the original response — do not re-execute
            return existing.response_status, existing.response_body

        # Process the order
        order = create_order_in_db(request.body)

        # Store the idempotency key with the response WITHIN the same transaction
        db.execute(
            "INSERT INTO idempotency_keys (key, response_body, response_status, created_at) "
            "VALUES (%s, %s, %s, NOW())",
            (idempotency_key, json.dumps(order), 201)
        )

    return 201, order
```

**Key design rule:** The idempotency key table must be written in the same database transaction as the order. If they are separate writes, the dual-write problem reappears.

### The transactional outbox pattern

The outbox pattern solves the dual-write problem by writing the event to a table in the same database transaction as the business data. A separate relay process reads the outbox table and publishes to Kafka.

```
Transactional Outbox Pattern:

┌─────────────────────────────────────────────────────────────────┐
│ PostgreSQL transaction (atomic)                                  │
│                                                                  │
│  INSERT INTO orders (id, store_id, status) VALUES (...);         │
│  INSERT INTO outbox (event_type, payload, published) VALUES (    │
│    'OrderPlaced',                                                │
│    '{"order_id": 1, "store_id": 42, ...}',                      │
│    false                                                         │
│  );                                                              │
│                                                                  │
│  COMMIT                                                          │
└─────────────────────────────────────────────────────────────────┘
              ↓ relay process (separate)
        SELECT * FROM outbox WHERE published = false ORDER BY id;
              ↓
        producer.produce('order-events', payload)
              ↓
        UPDATE outbox SET published = true WHERE id = ?;
```

**Why it works:**
- If the database transaction commits: both the order and the outbox row exist. The relay will eventually publish it.
- If the database transaction rolls back: neither the order nor the outbox row exists. Nothing to publish.
- If the relay crashes after publishing but before marking published=true: it re-reads the row and publishes again (at-least-once). Consumers must be idempotent.
- If Kafka is down: the relay retries. The order is safe in the database.

**Outbox table schema:**

```sql
CREATE TABLE outbox (
    id           BIGSERIAL PRIMARY KEY,
    event_type   VARCHAR(100) NOT NULL,
    aggregate_id VARCHAR(100) NOT NULL,  -- e.g., order_id for routing key
    payload      JSONB        NOT NULL,
    published    BOOLEAN      DEFAULT false,
    created_at   TIMESTAMPTZ  DEFAULT NOW(),
    published_at TIMESTAMPTZ
);

CREATE INDEX ON outbox (published, id) WHERE published = false;
```

**Outbox relay (polling):**

```python
def outbox_relay(db, producer, interval_seconds=1):
    """Poll outbox table and publish unpublished events to Kafka."""
    while True:
        with db.transaction():
            rows = db.execute(
                "SELECT id, event_type, aggregate_id, payload "
                "FROM outbox WHERE published = false "
                "ORDER BY id LIMIT 100 "
                "FOR UPDATE SKIP LOCKED"
            ).fetchall()

            for row in rows:
                producer.produce(
                    topic=event_type_to_topic(row.event_type),
                    key=row.aggregate_id.encode(),
                    value=json.dumps(row.payload).encode(),
                )
            producer.flush()

            ids = [row.id for row in rows]
            if ids:
                db.execute(
                    "UPDATE outbox SET published = true, published_at = NOW() "
                    "WHERE id = ANY(%s)",
                    (ids,)
                )

        time.sleep(interval_seconds)
```

**`FOR UPDATE SKIP LOCKED`:** Prevents multiple relay instances from processing the same row. If two relay pods run, each locks different rows without blocking each other.

### Change Data Capture (CDC)

A more sophisticated alternative to polling the outbox: Debezium reads PostgreSQL's Write-Ahead Log (WAL) and streams every INSERT/UPDATE/DELETE to Kafka. This eliminates the polling delay and reduces database load.

```
PostgreSQL WAL → Debezium connector → Kafka Connect → Kafka topic (order-events)
```

CDC requires the database to have logical replication enabled (`wal_level=logical`). The tradeoff: Debezium is a complex operational dependency. The polling outbox is simpler and appropriate for most use cases.

### Kafka Transactions

Kafka supports producer transactions: atomic writes across multiple topics.

```python
producer.init_transactions()
producer.begin_transaction()
try:
    producer.produce('order-events', key=order_id, value=event1)
    producer.produce('inventory-events', key=order_id, value=event2)
    producer.commit_transaction()
except Exception:
    producer.abort_transaction()
```

**Limitation:** Kafka transactions are atomic across Kafka topics only. They do not span a database write. If you produce to Kafka and also write to PostgreSQL in the same "transaction," the dual-write problem remains. Use the outbox pattern for database-to-Kafka atomicity.

## 5. Architecture and working principles

```mermaid
graph TD
    OA["orders-api"]
    PG["PostgreSQL\n(orders + outbox tables)"]
    RELAY["outbox-relay\n(polling)"]
    K["Kafka"]
    INV["inventory-api\n(idempotent consumer)"]

    OA -->|"BEGIN tx\nINSERT orders\nINSERT outbox\nCOMMIT"| PG
    RELAY -->|"SELECT unpublished\nFOR UPDATE SKIP LOCKED"| PG
    RELAY -->|"produce(key=order_id)"| K
    RELAY -->|"UPDATE published=true"| PG
    K -->|"OrderPlaced event"| INV
    INV -->|"INSERT INTO processed_events\nreserve stock\nCOMMIT"| INV

    style PG fill:#1565c0,color:#fff
    style K fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**Shopify's outbox:** Shopify uses the transactional outbox pattern for all order events. When a checkout completes, the checkout service writes the order record and the outbox row in a single database transaction. A separate relay process publishes events to Kafka for downstream services (inventory, payments, notifications). This ensures that a checkout that completes always results in an event — even if Kafka is briefly unavailable or the checkout service restarts immediately after the commit.

**The double-charge incident:** A payments startup processed charges by writing to their payments database and publishing to their event bus in separate operations. During a network partition, the database write succeeded but the event publish failed with a timeout. The retry logic republished the event without an idempotency key. The payment processor received the charge twice. Customer was charged twice. The fix: idempotency keys on the payment event + outbox pattern for the payment database write.

## 7. Technical demonstration

```python
# Full outbox pattern for Brewbase order creation (not executed — reference)

import uuid
import json
import psycopg2
from confluent_kafka import Producer

def create_order_with_outbox(store_id: int, items: list, idempotency_key: str):
    """Create order and queue outbox event in a single atomic transaction."""
    with psycopg2.connect(DB_URL) as conn:
        with conn.cursor() as cur:
            # Idempotency check
            cur.execute(
                "SELECT order_id FROM idempotency_keys WHERE key = %s",
                (idempotency_key,)
            )
            existing = cur.fetchone()
            if existing:
                return {"order_id": existing[0], "status": "already_created"}

            # Create order
            order_id = str(uuid.uuid4())
            cur.execute(
                "INSERT INTO orders (id, store_id, status, created_at) "
                "VALUES (%s, %s, 'pending', NOW())",
                (order_id, store_id)
            )

            # Write outbox event (same transaction)
            payload = {"order_id": order_id, "store_id": store_id, "items": items}
            cur.execute(
                "INSERT INTO outbox (event_type, aggregate_id, payload) "
                "VALUES ('OrderPlaced', %s, %s)",
                (order_id, json.dumps(payload))
            )

            # Store idempotency key (same transaction)
            cur.execute(
                "INSERT INTO idempotency_keys (key, order_id, created_at) "
                "VALUES (%s, %s, NOW())",
                (idempotency_key, order_id)
            )

        conn.commit()  # All three writes are atomic

    return {"order_id": order_id, "status": "created"}
```

## 8. Hands-on lab

**Lab C26-LAB11: Break and fix the dual-write**

Setup: Brewbase orders-api + PostgreSQL + Kafka (KRaft) + outbox-relay in Docker Compose.

1. Start the broken version: orders-api writes to PostgreSQL first, then publishes to Kafka directly (no outbox). Start Kafka, place 10 orders. All succeed.
2. Inject failure: `docker stop kafka` after the 5th order. Place orders 6-10. Observe: order records 6-10 appear in PostgreSQL, but no events reach the inventory-api consumer. Restart Kafka — the events never appear.
3. Fix the orders-api to use the outbox pattern: write both the order and the outbox row in a single transaction. Restart Kafka and deploy the outbox-relay.
4. Repeat the failure injection: stop Kafka, place 5 more orders, restart Kafka. Observe: all orders' events eventually arrive at inventory-api (the relay publishes them when Kafka recovers).
5. Inject a relay failure: `docker stop outbox-relay` after publishing 3 events, before marking them published=true. Restart the relay. Verify: events are re-published (duplicates). Verify: inventory-api's idempotent consumer deduplicates them (checks `processed_events` table).

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Writing idempotency key in a separate transaction from the business data | Dual-write problem reappears for the idempotency key itself | Write idempotency key in the same transaction |
| Polling outbox without `FOR UPDATE SKIP LOCKED` | Multiple relay instances process the same row; duplicate events published | Use `FOR UPDATE SKIP LOCKED` or partition relay by aggregate_id |
| Publishing to Kafka before marking outbox row published=true | Relay crash causes re-read and re-publish; duplicates at consumer | Consumers must always be idempotent; marking published after flush is correct |
| Outbox table without an index on `(published, id) WHERE published = false` | Polling query does a full table scan; relay falls behind under load | Create partial index on unpublished rows only |
| Using idempotency keys for PUT/GET requests | Idempotency keys are for non-idempotent mutations (POST); GET is naturally idempotent; PUT should be idempotent by design | Apply idempotency keys only to POST (create) operations and other non-idempotent mutations |

## 10. Best practices

1. **Always use the outbox pattern for event publishing from a database service** — direct publish to Kafka or RabbitMQ from application code has a race condition; the outbox is the standard solution.
2. **Write idempotency keys in the same transaction as the business data** — the idempotency key table is part of the atomic unit, not a separate step.
3. **Make all event consumers idempotent** — the outbox pattern guarantees at-least-once delivery; consumers will sometimes process the same event twice; always check a `processed_events` table before processing.
4. **Keep outbox rows small** — store only the event identifier and minimal payload; large outbox payloads slow polling and increase row size; consider storing only the aggregate ID and letting the consumer fetch the full state if needed.
5. **Monitor outbox lag** — the difference between the age of the oldest unpublished outbox row and now; if this exceeds your SLA, the relay is behind; alert on `MAX(age) FROM outbox WHERE published = false > 30s`.

## 11. Knowledge check

1. The dual-write problem arises when:

   a) Two database writes happen within the same transaction and one fails
   b) An application writes to two different systems (e.g., a database and a message broker) in separate operations — these two writes cannot be wrapped in a single atomic transaction; if the application crashes between the first and second write, one system has the data and the other does not; this is the fundamental source of data inconsistency in distributed systems; the transactional outbox pattern solves it by reducing the two writes to one atomic write (database + outbox row), then using a separate reliable relay to perform the second write asynchronously
   c) Two replicas of the same database receive conflicting writes simultaneously
   d) A message broker delivers a message to two consumers simultaneously

2. The transactional outbox pattern guarantees:

   a) Exactly-once event delivery from the database to Kafka
   b) Atomicity between the business data write and the event record write — both are in the same database transaction; either both are committed or neither is; the relay then provides at-least-once delivery to Kafka; combined with idempotent consumers, this gives effectively-once end-to-end semantics; the pattern cannot guarantee exactly-once because the relay may publish an event and then crash before marking it published=true, causing re-publication on restart
   c) The event is always published to Kafka before the HTTP response is returned to the client
   d) The relay will process outbox rows within 100ms of the database commit

3. `FOR UPDATE SKIP LOCKED` in the outbox relay query is needed because:

   a) PostgreSQL requires explicit locking for UPDATE operations on JSONB columns
   b) When multiple relay instances run for high availability or throughput, without row-level locking they will all SELECT the same unpublished rows and publish duplicate events; `FOR UPDATE` locks the selected rows; `SKIP LOCKED` causes any row already locked by another relay instance to be skipped (rather than waiting for the lock), allowing each relay instance to process a distinct subset of outbox rows; the two clauses together enable safe, non-blocking parallel processing of outbox rows
   c) The SKIP LOCKED clause prevents the relay from locking the entire outbox table during batch processing
   d) FOR UPDATE is needed to prevent readers from seeing unpublished outbox rows

4. CDC (Change Data Capture via Debezium) is preferred over polling the outbox table when:

   a) The database is on-premises rather than in a cloud provider
   b) The polling interval is too high and you need sub-second event delivery latency, or the polling query is creating excessive database load; CDC reads PostgreSQL's Write-Ahead Log (WAL) directly, capturing every committed change as a stream event with sub-millisecond latency and near-zero additional load on the primary; the tradeoff is operational complexity: CDC requires enabling logical replication on the database (`wal_level=logical`), running and managing Debezium/Kafka Connect, and handling schema evolution carefully; for most services, the simpler polling outbox (1-second interval) is appropriate; CDC is worth it for high-throughput services or when sub-second event propagation is required
   c) The outbox table grows too large to fit in a single PostgreSQL instance
   d) Kafka transactions are not available in the target Kafka version

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Implement the full Brewbase order creation flow with the transactional outbox: (a) orders-api with idempotency key support; (b) outbox table with partial index; (c) outbox relay with `FOR UPDATE SKIP LOCKED` and retry on Kafka failure; (d) idempotent inventory-api consumer. Test with failure injection: stop Kafka during order creation, restart, verify all events are eventually delivered and processed exactly once.
2. Research the Saga pattern's interaction with the outbox: each step of a saga publishes an event. Sketch how the Brewbase order saga (order placed → stock reserved → payment charged → order completed) would be implemented using the outbox pattern. Where does each outbox write happen? What happens if the payment step fails? How does the compensating transaction for stock reservation get triggered?
3. Research Debezium and PostgreSQL logical replication. What is a replication slot? What is `wal_level=logical`? What happens to WAL disk usage if Debezium falls behind (or is stopped)? What is the `max_replication_slots` PostgreSQL configuration? For Brewbase, would you use Debezium or the polling outbox? Justify with specific criteria.

## 13. Lesson summary

The dual-write problem: writing to a database and a message broker are two separate operations — a crash between them leaves the systems inconsistent. The transactional outbox pattern solves this by writing the event to an outbox table in the same database transaction as the business data; a relay process then publishes the outbox to Kafka. This reduces the problem to a single atomic database write plus at-least-once relay delivery. Combined with idempotent consumers (a `processed_events` deduplication table), the system achieves effectively-once end-to-end semantics. `FOR UPDATE SKIP LOCKED` enables multiple relay instances to process outbox rows in parallel without duplicates at the relay layer. CDC (Debezium) is an alternative that reads the WAL directly for sub-second latency but adds operational complexity.

## 14. Further learning

- [Pattern: Transactional Outbox — microservices.io](https://microservices.io/patterns/data/transactional-outbox.html)
- [Debezium documentation](https://debezium.io/documentation/)
- [Idempotency Keys — Stripe Engineering Blog](https://stripe.com/blog/idempotency)
- [Designing Data-Intensive Applications — Chapter 11 (Stream Processing) — Kleppmann](https://dataintensive.net/)

---
id: C26-L20
title: "System design practice set"
course: C26
module: C26-M5
lesson_number: 20
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 180
---

## 1. Lesson introduction

System design skills improve through deliberate practice: applying the NALSD framework to real problems, making trade-off decisions, and justifying them under constraints. This lesson provides four practice problems — a rate limiter, a notification system, a payment ledger, and a job scheduler — each chosen to highlight a specific distributed systems challenge from earlier in the course. Each problem includes requirements, a worked answer outline, and commentary on the key decisions.

## 2. Prerequisites

- C26-L19: A system design method and back-of-the-envelope estimates
- C26-L07: Timeouts, retries, circuit breakers and load shedding
- C26-L08: Event-driven architecture and delivery semantics
- C26-L11: Idempotency and the transactional outbox

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply the NALSD framework to a system design problem in under 45 minutes
2. Design a distributed rate limiter with correct token bucket semantics
3. Design a notification system with at-least-once delivery and idempotency
4. Design a payment ledger with strong consistency and auditability
5. Design a job scheduler with exactly-once execution guarantees

## 4. Practice problems

---

### Problem 1: Distributed rate limiter

**Requirements:**
- Limit each API client to 100 requests/minute globally (across all gateway pods)
- Support 100,000 clients
- 99.9% of rate limit checks < 5ms
- One gateway pod failure should not reset rate limit counters

**Estimation:**
- 100,000 clients × 100 req/min = 10M requests/minute = ~167,000 QPS at peak (all clients at limit simultaneously)
- Counter size per client: 8 bytes (int64 counter) + 8 bytes (timestamp) = 16 bytes
- Storage: 100,000 clients × 16 bytes = 1.6 MB — fits in a single Valkey node
- Counter update QPS: 167,000 updates/second → Valkey handles ~1M ops/second → single node is sufficient

**Data model:**
```
Key: "ratelimit:{client_id}:{minute_window}"
Value: integer (count of requests in this window)
TTL: 2 minutes (keep the previous window for smooth transition)
```

**High-level design:**

```
Client → Gateway (N pods) → Valkey (rate limit counter store)
                            ↓ (if counter < 100)
                           Backend services
```

**Algorithm: sliding window with Valkey sorted set**

```python
def is_allowed(client_id: str, limit: int, window_seconds: int) -> bool:
    now = time.time()
    window_start = now - window_seconds
    key = f"ratelimit:{client_id}"

    pipe = valkey.pipeline()
    # Remove entries older than the window
    pipe.zremrangebyscore(key, 0, window_start)
    # Count entries in the window
    pipe.zcard(key)
    # Add this request
    pipe.zadd(key, {str(now): now})
    # Set TTL
    pipe.expire(key, window_seconds * 2)

    results = pipe.execute()
    count = results[1]  # count before this request

    return count < limit
```

**Key decisions:**
- **Sliding window over fixed window** — avoids boundary doubling (see C26-L06)
- **Valkey pipeline** — atomic: removes old entries, counts, adds, sets TTL in one network round-trip
- **Valkey, not application-local** — global accuracy across N gateway pods
- **Failure mode** — if Valkey is unavailable: fail open (allow all requests) to prevent false 429s; lose global rate limiting temporarily; alert immediately

**What can go wrong:**
- Valkey node failure: counters lost, rate limit reset for all clients → fail open
- Valkey is slow (> 5ms): budget is tight; need fast Valkey (same DC, NVMe-backed)
- Skewed key distribution: clients that hit limits frequently → all requests target the same Valkey key → Valkey hot key

---

### Problem 2: Brewbase notification system

**Requirements:**
- Send order status notifications (push, SMS, email) to customers
- 500,000 orders/day × 5 notifications each = 2.5M notifications/day
- Each notification delivered at least once; no duplicate notifications visible to customer
- Notification delivery < 30 seconds of triggering event
- Notification history queryable per customer for 90 days

**Estimation:**
- Peak QPS: 2.5M / 86,400 × 10 (peak factor) ≈ 290 notifications/second
- Storage: 2.5M notifications/day × 500 bytes × 90 days = 112.5 GB
- Kafka throughput: 290 events/second × 500 bytes = 145 KB/s — trivial

**Data model:**
```sql
CREATE TABLE notifications (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id      UUID NOT NULL,
    customer_id   UUID NOT NULL,
    type          VARCHAR(20) NOT NULL,  -- 'push', 'sms', 'email'
    channel       VARCHAR(20) NOT NULL,  -- 'order_placed', 'ready', 'delivered'
    status        VARCHAR(20) DEFAULT 'pending',
    idempotency_key VARCHAR(100) UNIQUE NOT NULL,
    sent_at       TIMESTAMPTZ,
    created_at    TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX ON notifications (customer_id, created_at DESC);
CREATE INDEX ON notifications (order_id);
```

**High-level design:**

```
OrderPlaced event → Kafka (order-events)
  → notification-service (consumer)
  → notification router (which channels?)
  → Kafka (notification-jobs) [keyed by customer_id]
  → push-worker / sms-worker / email-worker
  → external provider (FCM, Twilio, SendGrid)
  → notifications table (status update)
```

**Key design decisions:**

1. **Idempotency key per notification** — `idempotency_key = SHA256(order_id + event_type + channel)` — prevents duplicate sends if the consumer retries
2. **Outbox pattern for notification table writes** — write to `notifications` table and `outbox` in same transaction; relay publishes to Kafka; prevents dual-write problem (see C26-L11)
3. **Separate Kafka topics per channel type** — push/SMS/email have different throughput, latency, and failure modes; don't mix them in one partition
4. **Retry with exponential backoff for external providers** — FCM/Twilio can fail; retry up to 3 times with jitter; after 3 failures, dead-letter the notification for manual review

**What can go wrong:**
- FCM rate limit: batch notifications, use FCM topic subscriptions for order status broadcasts
- SMS provider down: fail open → switch to email channel; alert
- Duplicate notifications: idempotency key table prevents — always check before sending

---

### Problem 3: Payment ledger

**Requirements:**
- Record all payment charges, refunds, and transfers
- Never lose a payment record (strong durability)
- Queryable: balance per customer, transaction history
- Auditable: every change must be traceable to a specific API call
- 100,000 transactions/day; 5-year retention

**Estimation:**
- 100,000 transactions/day = 1.2 QPS average; 12 QPS peak
- Storage: 100,000 × 1 KB × 365 × 5 = 182.5 GB (5 years) — fits in one PostgreSQL cluster
- Balance query: `SELECT SUM(amount) FROM ledger WHERE customer_id = ? AND status = 'settled'` — needs index

**Core design decision: append-only ledger**

```sql
-- Append-only: never UPDATE or DELETE, only INSERT
CREATE TABLE ledger_entries (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    customer_id     UUID NOT NULL,
    order_id        UUID,
    idempotency_key VARCHAR(100) UNIQUE NOT NULL,
    type            VARCHAR(20) NOT NULL,  -- 'charge', 'refund', 'transfer'
    amount_cents    INT NOT NULL,          -- positive for charges, negative for refunds
    currency        CHAR(3) NOT NULL DEFAULT 'USD',
    status          VARCHAR(20) NOT NULL DEFAULT 'pending',  -- pending, settled, failed
    initiated_by    UUID NOT NULL,         -- API client / service account that initiated
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    settled_at      TIMESTAMPTZ,
    metadata        JSONB
);

CREATE INDEX ON ledger_entries (customer_id, created_at DESC);
CREATE INDEX ON ledger_entries (order_id);
CREATE UNIQUE INDEX ON ledger_entries (idempotency_key);
```

**Balance calculation:**
```sql
-- Current balance = sum of all settled amounts
SELECT COALESCE(SUM(amount_cents), 0) AS balance_cents
FROM ledger_entries
WHERE customer_id = $1 AND status = 'settled';
```

**Key design decisions:**

1. **Append-only** — ledger entries are never modified; a refund is a new negative-amount entry; this preserves the complete audit history
2. **Idempotency key** — prevents duplicate charges; `UNIQUE` constraint enforces it at the database level
3. **Strong consistency: PostgreSQL primary only** — balance calculation must be linearizable; never read from a replica
4. **Outbox pattern** — charge event published to Kafka only after ledger entry commits
5. **Two-phase settlement** — `pending` → `settled` after payment processor confirms; allows reconciliation

---

### Problem 4: Distributed job scheduler

**Requirements:**
- Schedule jobs to run at a specific time (once) or on a cron expression
- Each job runs exactly once (at-least-once delivery + idempotent job)
- 100,000 jobs/day; jobs can take 1 second to 1 hour
- Job status queryable; failed jobs retried up to 3 times

**Estimation:**
- 100,000 jobs/day = 1.2 jobs/second average; burst: depends on cron patterns (all jobs at :00 of hour)
- Job record size: 1 KB × 100,000 × 365 = 36.5 GB/year
- Worker pods: at peak 1,000 concurrent 1-hour jobs → 1,000 pods? Use KEDA + queue depth

**Data model:**
```sql
CREATE TABLE scheduled_jobs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            VARCHAR(255) NOT NULL,
    cron_expression VARCHAR(100),          -- NULL for one-shot jobs
    next_run_at     TIMESTAMPTZ NOT NULL,
    payload         JSONB NOT NULL,
    status          VARCHAR(20) DEFAULT 'pending',
    attempt_count   INT DEFAULT 0,
    max_attempts    INT DEFAULT 3,
    locked_by       VARCHAR(100),          -- worker ID holding the lock
    locked_until    TIMESTAMPTZ,
    last_run_at     TIMESTAMPTZ,
    created_at      TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX ON scheduled_jobs (next_run_at, status)
    WHERE status = 'pending';
```

**Scheduling algorithm (polling approach):**
```python
def scheduler_tick(db, kafka_producer):
    """Claim and enqueue jobs due in the next 30 seconds."""
    with db.transaction():
        jobs = db.execute("""
            UPDATE scheduled_jobs
            SET status = 'running',
                locked_by = %s,
                locked_until = NOW() + INTERVAL '10 minutes',
                attempt_count = attempt_count + 1
            WHERE id IN (
                SELECT id FROM scheduled_jobs
                WHERE status = 'pending'
                  AND next_run_at <= NOW() + INTERVAL '30 seconds'
                ORDER BY next_run_at
                LIMIT 100
                FOR UPDATE SKIP LOCKED
            )
            RETURNING id, payload, next_run_at
        """, (WORKER_ID,))

        for job in jobs:
            kafka_producer.produce('job-queue', key=job.id, value=job.payload)
```

**Key design decisions:**

1. **`FOR UPDATE SKIP LOCKED`** — multiple scheduler pods claim different jobs without blocking each other (same pattern as outbox relay — C26-L11)
2. **Locking with `locked_until` timeout** — if a worker crashes, the lock expires and another worker can claim the job (zombie job recovery)
3. **At-least-once + idempotent job** — a job may be delivered twice (scheduler crash after enqueue but before marking complete); job code must be idempotent
4. **Kafka for job queue** — durable; allows KEDA autoscaling of workers based on queue depth
5. **Cron recalculation** — after a job runs, `next_run_at = calculate_next(cron_expression, NOW())`; set status back to `pending`

## 5. Key design patterns across all four problems

| Problem | Critical pattern | Why |
|---|---|---|
| Rate limiter | Shared state (Valkey sorted set) | Global accuracy across N pods |
| Notification system | Idempotency key + outbox | Exactly-once visible delivery |
| Payment ledger | Append-only + idempotency | Auditability + duplicate prevention |
| Job scheduler | `FOR UPDATE SKIP LOCKED` + lock timeout | Exactly-once execution + crash recovery |

## 6. Knowledge check

1. The payment ledger uses an append-only design (never UPDATE or DELETE) because:

   a) PostgreSQL does not support UPDATE on JSONB columns efficiently
   b) An append-only ledger preserves the complete audit history of every transaction — a refund is not an update to the original charge record but a new negative-amount entry; this means every state change is permanently recorded with a timestamp and initiator; regulators can reconstruct the complete history of any customer's account; UPDATE-based designs lose history (the previous state is overwritten); the tradeoff is that balance calculation requires summing all entries, not reading a single balance field — this is fast with the right index on `(customer_id, status)` and acceptable for financial reconciliation use cases
   c) PostgreSQL row-level locking prevents concurrent UPDATEs on payment records
   d) An append-only design avoids write amplification on SSD storage

2. The job scheduler uses `FOR UPDATE SKIP LOCKED` for the same reason as:

   a) Kafka consumer groups, which use partition assignment to distribute work
   b) The outbox relay pattern — both need multiple concurrent workers to claim and process rows from a database table without duplicating work; `FOR UPDATE` locks the rows being claimed; `SKIP LOCKED` allows other workers to skip those rows and claim different ones, enabling parallel processing; without this, all workers would queue waiting for the same lock, achieving no parallelism; the job scheduler and outbox relay are both implementing the competing-consumers pattern on a PostgreSQL table
   c) Istio's waypoint proxy, which routes requests to specific pod instances
   d) Kafka's min.insync.replicas setting, which requires acknowledgement from multiple brokers

3. A notification system using idempotency keys prevents:

   a) External API providers (FCM, Twilio) from rate limiting the notification service
   b) Duplicate notifications visible to the customer — if a notification worker crashes after calling FCM but before marking the notification as sent, the message broker redelivers the job; the worker calls FCM again (at-least-once delivery); FCM receives a second call; without idempotency, the customer receives two push notifications for the same event; with an idempotency key (stored in the notifications table with a UNIQUE constraint), the second delivery is detected and skipped before the external call; note: this requires the notifications table write and the idempotency check to be in the same database transaction
   c) The notification service from sending to customers who have opted out of notifications
   d) Race conditions between multiple notification workers sending to the same customer

4. The rate limiter uses Valkey (not application-local state) because:

   a) Application-local state is not thread-safe in Python
   b) With N gateway pods, an application-local counter tracks only the requests that arrive at that specific pod; if the rate limit is 100 req/min and there are 10 pods, each pod allows 100 req/min — the actual effective rate becomes 1,000 req/min per client; a shared Valkey counter is atomically updated by all gateway pods, enforcing the global limit accurately regardless of how many pods are running; the tradeoff is a network round-trip to Valkey per request (~0.5ms), which must fit within the 5ms rate limit check SLA
   c) Application-local state is lost when a pod restarts; Valkey provides durability
   d) Kubernetes does not support inter-pod communication for distributed counters

**Answers:** 1-b, 2-b, 3-b, 4-b

## 7. Practical assignment

1. Time yourself: pick one of the four problems above and design it from scratch in 45 minutes without looking at the worked answer. Use the NALSD framework. After 45 minutes, compare your design to the worked answer. Document: (a) which components you got right; (b) which trade-offs you missed; (c) what you would change in your design.
2. Design a fifth system: a distributed search service for Brewbase menus. Requirements: (a) stores add menu items and they appear in search within 5 seconds; (b) search by name, category, and price range; (c) 50,000 stores, 100 items each = 5M searchable items; (d) peak search QPS = 1,000. Apply the full NALSD framework. Choose between Elasticsearch, PostgreSQL full-text search (`tsvector`), and Meilisearch. Justify.
3. Research how Stripe implements idempotency keys on their payment API. What is their idempotency key storage design? How do they handle the case where a request with an idempotency key is received while the original request is still in progress? What is the idempotency key TTL? Compare to the payment ledger design in this lesson.

## 8. Lesson summary

Four practice problems illuminate recurring patterns: distributed rate limiting requires shared state (Valkey sorted set) for global accuracy; notification systems need idempotency keys to prevent duplicate visible delivery; payment ledgers use append-only design for auditability and idempotency keys for duplicate-charge prevention; job schedulers use `FOR UPDATE SKIP LOCKED` for safe concurrent claiming with lock expiry for zombie recovery. The NALSD sequence (requirements → estimate → data model → design → deep dive → operations) applies to all four. Idempotency and at-least-once delivery + deduplication are the recurring solution to exactly-once semantics.

## 9. Further learning

- [Designing Data-Intensive Applications — Martin Kleppmann](https://dataintensive.net/)
- [System Design Interview (Vol 1 & 2) — Alex Xu](https://bytebytego.com/)
- [Stripe API: Idempotent Requests](https://stripe.com/docs/api/idempotent_requests)
- [Temporal.io: Durable execution for job scheduling](https://temporal.io/)

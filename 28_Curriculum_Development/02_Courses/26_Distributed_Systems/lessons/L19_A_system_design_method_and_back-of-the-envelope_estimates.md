---
id: C26-L19
title: "A system design method and back-of-the-envelope estimates"
course: C26
module: C26-M5
lesson_number: 19
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 130
---

## 1. Lesson introduction

System design interviews test whether you can reason about scale before writing code. But the method is more than interview prep: good back-of-the-envelope estimates prevent you from designing a system that can never meet its requirements, or over-engineering a system for traffic it will never see. This lesson teaches the NALSD (Non-Abstract Large System Design) method from Google's SRE book, the standard latency numbers every engineer should know, and a systematic approach to QPS, storage, and bandwidth estimation.

## 2. Prerequisites

- C26-L17: Scalability and performance models
- C26-L16: High availability and failure domains
- C26-L10: Apache Kafka with KRaft

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply the NALSD framework to structure a system design from requirements to operations
2. Estimate QPS, storage, and bandwidth from basic user and traffic numbers
3. Identify the resource that limits scale (CPU, memory, disk, bandwidth, network)
4. Explain the standard latency numbers and use them to estimate system-level latency budgets

## 4. Conceptual explanation

### Latency numbers every engineer should know (2024 approximations)

| Operation | Latency |
|---|---|
| L1 cache reference | 0.5 ns |
| L2 cache reference | 7 ns |
| Main memory reference | 100 ns |
| Read 1MB sequentially from memory | 250 µs |
| SSD random read | 100 µs |
| SSD sequential read (1MB) | 1 ms |
| HDD random seek | 10 ms |
| Datacenter round-trip (same DC) | 500 µs |
| Cross-region round-trip (US → EU) | 150 ms |
| DNS resolution | 1-100 ms |
| TCP handshake | 1 RTT (~1ms in same DC) |
| TLS handshake | 2 RTTs (~2ms in same DC) |

**Practical implication for Brewbase:**
- PostgreSQL query (index scan, same host): ~1 ms
- PostgreSQL query (network hop): ~1 ms + 1 ms query = ~2 ms
- Valkey GET (same DC): ~0.5 ms
- External API call (same region): ~5-50 ms
- External API call (cross-region): ~150-300 ms

A 100ms latency budget for `GET /menu` consists of:
- 1 Valkey GET (cache hit): 0.5ms → remaining: 99.5ms
- If cache miss: 1 PostgreSQL query: 2ms → still comfortably under 100ms
- If cache miss and PostgreSQL is slow: 50ms query → 50ms remaining for other operations

### Standard number magnitudes

Useful powers of 10 for estimation:

| Order | Description |
|---|---|
| 10³ (1K) | Small team, 1,000 requests/day for a small service |
| 10⁶ (1M) | Medium service: 1M users, 1M records |
| 10⁹ (1B) | Large service: 1B users, 1B messages/day (WhatsApp) |
| 10¹² (1T) | Very large: 1 trillion events/year |

**Storage magnitudes:**
| Unit | Magnitude |
|---|---|
| 1 KB | A tweet, a small JSON object |
| 1 MB | A photo, 1,000 short messages |
| 1 GB | 1,000 photos, 1 hour of HD video |
| 1 TB | 1M photos, 1 year of logs |
| 1 PB | Netflix's entire catalog (compressed) |

### The NALSD (Non-Abstract Large System Design) method

Google SRE's structured approach to system design:

**Step 1: Requirements**
- Functional: what does the system do? (create orders, retrieve menus, process payments)
- Non-functional: SLA (p99 latency, error rate), scale (users, QPS), consistency requirements, geographic distribution

**Step 2: Capacity estimation**
- QPS: `DAU × average_requests_per_user / 86400_seconds`
- Storage: `records_per_day × record_size_bytes × retention_days`
- Bandwidth: `peak_QPS × average_response_size_bytes`

**Step 3: Data model**
- What entities exist? (order, store, customer, menu item)
- What are the relationships? (order has many items, store has many orders)
- What are the access patterns? (read by order_id, read by store+time range, write on order placement)
- Which database is appropriate? (PostgreSQL for OLTP, Kafka for event log, Valkey for cache)

**Step 4: High-level design**
- Draw the components: clients, gateway, services, databases, caches, message queues
- Label the communication style: synchronous REST, asynchronous event, gRPC

**Step 5: Deep dive** (chose 2-3 critical components)
- Schema design for the database
- Partitioning strategy (how to shard for scale)
- Consistency/availability tradeoff (what happens if the database is unavailable?)

**Step 6: Operational concerns**
- How is the system deployed? (Kubernetes, CD pipeline)
- How is it monitored? (SLI/SLO, alerts)
- How does it fail gracefully? (circuit breaker, rate limiting)
- How is it upgraded without downtime? (rolling deploy, expand-and-contract migrations)

### Back-of-the-envelope estimation framework

**QPS estimation:**
```
QPS = (DAU × actions_per_user_per_day) / 86,400

Brewbase example:
- 10,000 active stores
- 50 orders per store per day
- Total orders per day = 500,000
- Average QPS (order creation) = 500,000 / 86,400 ≈ 6 QPS
- Peak QPS (morning rush, 2× average) ≈ 12 QPS

For read-heavy API (menu fetch):
- Each store checks menu 100× per day
- Total menu reads per day = 10,000 × 100 = 1,000,000
- Average read QPS = 1,000,000 / 86,400 ≈ 12 QPS
- Peak read QPS = 12 × 10 (peak factor for a food ordering service) = 120 QPS
```

**Storage estimation:**
```
Storage = records_per_day × record_size × retention_days

Orders:
- 500,000 orders/day
- 1 KB per order record (order + items JSON)
- 365 days retention
- Storage = 500,000 × 1KB × 365 = 182.5 GB/year

Order events (Kafka):
- 1 event per order state change, avg 5 state changes per order
- 500,000 × 5 events = 2,500,000 events/day
- 500 bytes per event
- 7-day Kafka retention = 2,500,000 × 500B × 7 = 8.75 GB

Logs (Loki):
- 10 services × 100 log lines/second each = 1,000 log lines/second
- 200 bytes/log line
- 7-day retention = 1,000 × 200B × 86,400 × 7 = 120 GB
```

**Bandwidth estimation:**
```
Bandwidth = peak_QPS × average_response_size

Menu endpoint:
- Peak 120 QPS
- Menu response: 50 items × 200 bytes = 10 KB
- Bandwidth = 120 × 10 KB = 1.2 MB/s outbound (trivial)

Order creation:
- Peak 12 QPS
- Request body: 1 KB
- Bandwidth = 12 × 1 KB = 12 KB/s inbound (trivial)
```

**Finding the bottleneck:**

For each resource, calculate utilisation:
- CPU: `peak_QPS × processing_time_ms / 1000 / cores`
- Memory: `concurrent_requests × request_state_bytes`
- Database connections: `peak_QPS × query_time_ms / 1000`
- Disk: `writes_per_second × write_size`

The first resource to hit 70% utilisation is the bottleneck.

### Consistency and availability decisions at design time

| Data | Access pattern | Consistency requirement | Technology |
|---|---|---|---|
| Orders | Write once, read many | Linearizable (must not lose orders) | PostgreSQL primary |
| Order history | Read-heavy | Eventual OK (read replica is fine) | PostgreSQL read replica |
| Menu items | Read-heavy, infrequent updates | Eventual (cache TTL is acceptable) | Valkey (5min TTL) + PostgreSQL |
| Order events | Append-only stream | At-least-once + idempotent consumer | Kafka |
| Sessions | Read/write per request | Read-your-writes | Valkey |

## 5. Architecture and working principles

```mermaid
graph TD
    REQ["Requirements\n(functional + non-functional)"]
    EST["Capacity Estimation\n(QPS, storage, bandwidth)"]
    DATA["Data Model\n(entities, access patterns)"]
    DESIGN["High-Level Design\n(components, communication)"]
    DEEP["Deep Dive\n(schema, sharding, consistency)"]
    OPS["Operational Concerns\n(deploy, monitor, fail gracefully)"]

    REQ --> EST
    EST --> DATA
    DATA --> DESIGN
    DESIGN --> DEEP
    DEEP --> OPS

    style REQ fill:#1565c0,color:#fff
    style OPS fill:#2e7d32,color:#fff
```

## 6. Real-world engineering examples

**Jeff Dean's latency numbers:** Jeff Dean's "Numbers Every Engineer Should Know" (Google I/O 2009) established the now-canonical latency reference table. The numbers matter because they constrain architectures: a system that makes 10 sequential database queries per request has a theoretical minimum latency of 10 × 2ms = 20ms, before any application logic. If the SLA is 10ms, the design is impossible — which should be discovered during estimation, not after launch.

**Estimation prevents over-engineering:** A team at a startup estimated Kafka throughput for their logging pipeline: 100 services × 10 log lines/second × 200 bytes = 200 KB/s. A single Kafka partition handles 100 MB/s. They needed 1 partition. They were considering 32 partitions and 3 brokers. The estimate saved months of unnecessary infrastructure complexity.

## 7. Technical demonstration

```python
# NALSD capacity estimation tool (not executed — reference)

class CapacityEstimator:
    def __init__(self, dau: int, actions_per_user: int, 
                 record_size_bytes: int, retention_days: int,
                 peak_factor: float = 2.0):
        self.dau = dau
        self.actions_per_user = actions_per_user
        self.record_size_bytes = record_size_bytes
        self.retention_days = retention_days
        self.peak_factor = peak_factor

    def average_qps(self) -> float:
        return (self.dau * self.actions_per_user) / 86400

    def peak_qps(self) -> float:
        return self.average_qps() * self.peak_factor

    def storage_bytes(self) -> int:
        daily_records = self.dau * self.actions_per_user
        return daily_records * self.record_size_bytes * self.retention_days

    def report(self):
        print(f"Daily actions: {self.dau * self.actions_per_user:,.0f}")
        print(f"Average QPS: {self.average_qps():.1f}")
        print(f"Peak QPS: {self.peak_qps():.1f}")
        storage = self.storage_bytes()
        print(f"Storage: {storage / 1e9:.1f} GB")

# Brewbase order estimation
e = CapacityEstimator(
    dau=10_000,              # active stores
    actions_per_user=50,     # orders per store per day
    record_size_bytes=1024,  # 1 KB per order
    retention_days=365,
    peak_factor=10,          # 10× morning rush
)
e.report()

# Output:
# Daily actions: 500,000
# Average QPS: 5.8
# Peak QPS: 57.9
# Storage: 182.5 GB
```

## 8. Hands-on lab

**Lab C26-LAB19: Estimate Brewbase at national scale**

This is a paper-and-whiteboard exercise:

1. Brewbase expands to national scale: 50,000 stores across the US, each with 100 orders/day on average, with a 20× morning rush peak. Calculate:
   - Average order creation QPS
   - Peak order creation QPS
   - Storage per year (at 1 KB/order, 2-year retention)
   - Kafka throughput required (5 events per order, 500 bytes/event)
   - Required Kafka partition count (at 100 MB/s per partition)
   - Number of PostgreSQL replicas needed (at 1,000 read QPS per replica)

2. For the menu endpoint (each store fetches menu 500×/day, menu = 10 KB):
   - Total daily menu requests
   - Peak menu QPS
   - Bandwidth required (outbound)
   - Cache hit rate required to keep database QPS under 500 QPS

3. Draw the high-level architecture diagram for Brewbase at national scale. Label each component with its scale number (N replicas, N partitions, N GB storage).

4. Identify the bottleneck: which component runs out of capacity first (CPU, connections, disk, bandwidth)?

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using average QPS instead of peak QPS for capacity planning | System underprovisioned for peak traffic | Use peak = average × peak_factor (10× for consumer apps during rush) |
| Forgetting replication overhead in storage estimates | Storage estimate too low; disks full in production | Multiply by replication factor (3× for Kafka default replicas) |
| Ignoring cross-region latency in latency budget | Latency SLA impossible to meet when calling cross-region APIs | Use latency numbers table; design sync cross-region calls out of hot paths |
| Skipping operational concerns | Architecture looks good on paper but can't be deployed or monitored | NALSD step 6 is not optional; include deploy, monitor, and failover in every design |
| Estimating storage in gigabytes when answer is petabytes | Planning for 1 rack when you need 1,000 | Work in powers of 10; check units at each step |

## 10. Best practices

1. **Estimate before designing** — QPS, storage, and bandwidth estimates constrain your design; a design that cannot meet the QPS requirement under the resource budget is wrong before the first line is written.
2. **Use peak QPS, not average** — systems are designed for peak, not average; for consumer-facing services, peak ≈ average × 10 is a reasonable assumption without traffic data.
3. **Know the latency numbers** — memorise the table; they constrain what is architecturally possible (a 10ms SLA with 5 serial database queries is impossible).
4. **Identify the bottleneck explicitly** — say "the bottleneck is PostgreSQL connections" or "the bottleneck is Kafka partition throughput"; a design without an identified bottleneck is not complete.
5. **Follow the NALSD sequence** — requirements → estimate → data model → design → deep dive → operations; jumping directly to component selection without estimating is a common mistake that leads to over- or under-engineered systems.

## 11. Knowledge check

1. The purpose of back-of-the-envelope capacity estimation in system design is:

   a) To generate precise SLA requirements that the engineering team must meet
   b) To constrain the design space before choosing components — an estimate that shows average QPS = 6 means a single PostgreSQL instance is sufficient; average QPS = 60,000 means you need sharding; without estimation, component choices are arbitrary; estimation also reveals when a stated SLA is architecturally impossible (e.g., 1ms p99 with 5 serial cross-region API calls); the goal is not precision but order-of-magnitude correctness — being off by 2× is acceptable; being off by 100× means the architecture is wrong
   c) To create a detailed cost model for cloud infrastructure budget approval
   d) To measure the system's actual throughput before the design is built

2. For a consumer app with 1M DAU making 10 actions per user per day, the peak QPS is approximately:

   a) 1M × 10 / 86,400 = 115 QPS (average)
   b) Average QPS × peak factor = 115 × 10 = 1,150 QPS — consumer apps have highly bursty traffic; most activity occurs during morning and evening hours (the 2-hour morning rush concentrates 20% of daily traffic into 7% of the day, implying a ~3× peak factor; for food ordering or shopping apps, the peak factor can be 10× or higher); peak QPS determines infrastructure sizing; designing for average QPS results in outages during peaks
   c) 1M / 86,400 = 11.6 QPS (DAU only, ignoring actions)
   d) 1M × 10 = 10M QPS (incorrect units — total daily actions, not per-second rate)

3. The latency numbers table shows that a cross-region network round trip takes ~150ms because:

   a) Cloud provider inter-region links throttle bandwidth to 150ms minimum
   b) The speed of light in fiber is approximately 2/3 the speed of light in vacuum; a New York to London fiber round trip covers ~12,000 km; at 200,000 km/s effective speed, the minimum round-trip time is 60ms; actual cross-region latencies are ~150ms due to routing overhead, switching, and queueing in intermediate nodes; this is a physical constant that cannot be optimised away with better software — a system that makes a synchronous cross-region call in its critical path has a minimum 150ms latency for that path
   c) Cloud provider APIs add 150ms of authentication overhead per cross-region call
   d) HTTP/1.1 requires a new TCP connection per request; the 150ms is the TCP + TLS handshake overhead

4. The NALSD "operational concerns" step (Step 6) is included in a system design because:

   a) Google SRE requires all systems to have documented operational runbooks before deployment
   b) A system that cannot be deployed, monitored, upgraded, or failed over safely is not a complete design; operational concerns constrain component choices (a component that cannot be upgraded without downtime is a liability; a component that generates no metrics is unmonitorable); including operational concerns at design time — not after the fact — surfaces operational constraints early; examples: a Kafka cluster without a Jepsen-tested failure scenario is not production-ready; a schema that cannot be migrated without ALTER TABLE locks is not deployable; a service with no SLO is not operable
   c) The step is optional and only required for systems with more than 10 services
   d) Operational concerns are addressed during the deep-dive step and Step 6 is a summary

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Apply the full NALSD method to design a URL shortener for Brewbase's marketing team: (a) functional requirements (shorten URL, redirect, analytics); (b) estimate (1M shortened URLs, 100M redirects/day, 100-byte record); (c) data model (entity design, SQL schema); (d) high-level design; (e) deep dive on redirect performance (how to serve 100M redirects/day at < 10ms p99); (f) operational concerns (zero-downtime deploy, monitor redirect success rate).
2. Practice estimation: for a Twitter-scale notification service (500M DAU, each user receives 5 notifications/day, 500 bytes per notification), calculate: average QPS (write), peak QPS (write), storage per year, Kafka throughput required. How many Kafka partitions? How many notification worker pods (at 1,000 notifications/second per pod)?
3. Research Google's Non-Abstract Large System Design (NALSD) method from the Google SRE Workbook. What are the specific differences from other system design frameworks (e.g., the Gaurav Sen / Alex Xu approach)? What is the "abstract large system design" anti-pattern that NALSD is designed to avoid?

## 13. Lesson summary

NALSD provides a 6-step framework: requirements → capacity estimation → data model → high-level design → deep dive → operational concerns. Capacity estimation uses three formulas: `QPS = DAU × actions / 86,400`, `storage = records × size × retention`, `bandwidth = peak_QPS × response_size`. Always use peak QPS (average × peak_factor, typically 10× for consumer apps). The standard latency table constrains architectures: a 10ms SLA with 5 serial database queries is impossible; design the critical path to match the latency budget. NALSD's operational concerns step is not optional — a design that cannot be deployed, monitored, and upgraded safely is not complete.

## 14. Further learning

- [The Google SRE Workbook — Chapter: Non-Abstract Large System Design](https://sre.google/workbook/)
- [System Design Interview (Vols 1 & 2) — Alex Xu](https://bytebytego.com/)
- [Jeff Dean: Numbers Every Engineer Should Know (updated)](https://colin-scott.github.io/personal_website/research/interactive_latency.html)
- [Designing Data-Intensive Applications — Martin Kleppmann](https://dataintensive.net/)

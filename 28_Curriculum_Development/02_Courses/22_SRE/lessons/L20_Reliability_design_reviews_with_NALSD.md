---
id: C22-L20
title: "Reliability design reviews with NALSD"
course: C22
module: C22-M8
lesson_number: 20
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

Before a system is built, its failure modes are cheapest to fix. NALSD (Non-Abstract Large System Design) is Google's framework for designing distributed systems with reliability as a first-class requirement — not an afterthought. This lesson teaches the NALSD method applied to Brewbase's future architecture (adding a loyalty service), quantifying the system's design constraints, and identifying failure modes before a single line of code is written.

## 2. Prerequisites

- C22-L14: Performance engineering with USE, RED and queueing

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply the NALSD framework to quantify a system's design requirements
2. Identify failure modes and reliability risks in a proposed architecture
3. Conduct a reliability design review using the NALSD questions
4. Produce a design review document with specific, measurable recommendations

## 4. Conceptual explanation

### What is NALSD?

NALSD (Non-Abstract Large System Design) is a framework developed by Google SRE for designing distributed systems. The "non-abstract" means: every design decision is backed by a number, not a vague claim like "it's scalable."

The NALSD questions:
1. **What is the load?** (requests/second, users, data volume)
2. **What are the latency and throughput requirements?** (SLO target → budget → maximum allowed latency)
3. **What is the data model?** (how is data stored, accessed, and durability-guaranteed)
4. **What are the dependencies?** (what must succeed for this service to function)
5. **What are the failure modes?** (what can go wrong, and what happens when it does)
6. **What is the resource footprint?** (CPU, memory, storage, bandwidth per request)
7. **How does it scale?** (at 10×, 100× load — what breaks first?)
8. **How is it deployed and updated?** (canary, blue-green, or rolling; rollback procedure)

### NALSD for Brewbase's loyalty service

**1. Load**
```
Target users: 10,000 registered, 1,000 DAU
Orders per day: 2,000 (peak: 200/hour → ~0.056 rps average, 0.5 rps peak)
Loyalty queries (check points per order): 2,000/day = 0.023 rps
Loyalty updates (award points): 2,000/day = 0.023 rps
SMS notifications: 2,000/day (each order confirmation)
Peak multiplication (Diwali / happy hour): 5×
Peak RPS: 0.5 rps × 5 = 2.5 rps (small service; use a single pod with HPA)
```

**2. Latency and throughput**
```
Composite SLO ceiling:
  orders-api (99.9%) × loyalty-api (new, TBD) × SMS provider (99.5%) = ?
  If loyalty-api target = 99.9%: composite = 0.999 × 0.999 × 0.995 = 0.993 (99.3%)
  Composite SLO target for the loyalty flow: 99.5% (below the ceiling)

Latency budget for loyalty-api:
  Order confirmation total budget: 500ms (from orders-api SLO)
  Existing order processing: 150ms
  Remaining budget for loyalty: 350ms
  Loyalty DB query: target < 50ms
  SMS provider call: target < 200ms (async; acceptable)
  Total: 50 + (async 200ms) = well within budget if SMS is async
```

**3. Data model**
```
loyalty_points table:
  user_id (UUID, indexed)
  balance (integer, points)
  updated_at (timestamp)

order_points_log table:
  order_id (UUID, PK)
  user_id (UUID, indexed)
  points_awarded (integer)
  created_at (timestamp)

Durability: PostgreSQL, synchronous replication, daily backup
Access pattern: 1 read (check balance) + 1 write (award points) per order
Data volume: 2,000 rows/day × 365 = 730,000 rows/year → trivial
```

**4. Dependencies**
```
Synchronous dependencies:
  - PostgreSQL (loyalty DB): 99.8% SLA; circuit breaker required
  - orders-api (order context): call is synchronous; must have timeout

Asynchronous dependencies:
  - SMS provider (Twilio / MSG91): 99.5% SLA; async queue with retry
  - If SMS fails: order confirmation is not affected; SMS retried up to 3×
```

**5. Failure modes**
| Failure | Impact | Mitigation |
|---|---|---|
| loyalty-api pod crash | Points not awarded for in-flight orders | Idempotent award endpoint; re-queue on restart |
| PostgreSQL slow | Order confirmation latency degraded | Circuit breaker: timeout 100ms; fallback: award 0 points, correct async |
| SMS provider down | Customers do not receive SMS confirmation | Async retry queue; order status visible in app (no SMS required for order completion) |
| Points double-awarded | Customer balance incorrect | Idempotent award: check `order_points_log` before awarding |

**6. Resource footprint**
```
Single Go binary: 50MB container image
Memory: 64MB per pod (points DB query is not memory-intensive)
CPU: 0.1 vCPU at peak (2.5 rps is very low)
Storage: PostgreSQL rows trivial (~10KB/day)
HPA: min 1 pod, max 3 pods, target CPU 60%
```

**7. How does it scale?**
```
At 10× load (25 rps): HPA scales to 3 pods; PostgreSQL still trivially loaded
At 100× load (250 rps): PostgreSQL becomes the bottleneck (single instance)
  → Add read replica for balance checks; writes still to primary
At 1000× load (2,500 rps): requires sharding or PostgreSQL upgrade → redesign needed
Conclusion: current design supports 10× without changes; 100× requires a read replica
```

**8. Deployment and update strategy**
```
Canary with Argo Rollouts (from C22-L13): 5% → 25% → 50% → 100%
Analysis: availability SLI ≥ 99.5%
Rollback: automated if analysis fails
```

### Reliability design review output

A design review produces a document with:
- Quantified design parameters (RPS, latency budget, resource footprint)
- Failure mode table with mitigations
- Scaling cliff (where the design breaks)
- Specific recommendations (SLO target, circuit breaker timeout, idempotency requirement)

## 5. Architecture and working principles

```mermaid
graph TD
    REQS["Requirements\n(load, latency, durability)"]
    NALSD["NALSD framework\n(8 questions)"]
    MODEL["Data model\n+ dependency map"]
    FAILURES["Failure mode table\n(5 modes, 5 mitigations)"]
    SCALE["Scaling analysis\n(1×, 10×, 100×, 1000×)"]
    REVIEW["Design review\n(SRE + architect)"]
    RECS["Recommendations\n(specific, measurable)"]
    BUILD["Build with confidence"]

    REQS --> NALSD --> MODEL & FAILURES & SCALE --> REVIEW --> RECS --> BUILD

    style FAILURES fill:#c62828,color:#fff
    style RECS fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The NALSD that prevented the double-write:** A team designing a loyalty service for Brewbase discovered during the NALSD failure mode analysis that if the loyalty-api pod crashed between awarding points and committing the transaction, points could be awarded twice (the retry would re-award). The NALSD question ("what are the failure modes?") surfaced this before coding began. Fix: idempotency key (order_id) in the award endpoint; check `order_points_log` before writing. No code was written without this design.

**The scaling cliff that changed the architecture:** An e-commerce team's NALSD showed their cart service would hit a scaling cliff at 50× current load (which their Black Friday model projected). The cliff was a single Redis instance for cart storage. At 50× load, the Redis CPU would max out. The NALSD analysis was done 6 months before Black Friday. Redesign: Redis Cluster (3 shards). The Black Friday peak was 42× — below the cliff, but the team had the headroom. Without the NALSD, the cliff would have been discovered during the actual event.

**The latency budget that eliminated a synchronous call:** A team designing a notification service originally planned to call the SMS provider synchronously during order confirmation. NALSD question 2 (latency requirements): the order confirmation total budget was 500ms; SMS providers have P99 latency of 350ms on their own. The latency budget was exceeded. NALSD recommendation: make SMS asynchronous (put on a queue; order confirmation returns immediately). Design changed before implementation.

## 7. Technical demonstration

```python
# nalsd_capacity.py — quantify NALSD design parameters

def nalsd_resource_calculation(
    rps_average,
    peak_multiplier,
    latency_budget_ms,
    db_query_ms,
    async_calls_ms,
    memory_mb_per_request=0.1
):
    rps_peak = rps_average * peak_multiplier
    total_latency_ms = db_query_ms + async_calls_ms
    latency_ok = total_latency_ms < latency_budget_ms

    # Little's Law: concurrency = rate × latency
    concurrency_at_peak = rps_peak * (db_query_ms / 1000)
    # (async calls don't hold the thread if truly async)

    print(f"\n=== NALSD Resource Calculation ===")
    print(f"Average RPS: {rps_average}")
    print(f"Peak RPS (×{peak_multiplier}): {rps_peak}")
    print(f"Latency budget: {latency_budget_ms}ms")
    print(f"DB query: {db_query_ms}ms, Async calls: {async_calls_ms}ms")
    print(f"Total synchronous latency: {db_query_ms}ms ({'OK' if latency_ok else 'EXCEEDS BUDGET'})")
    print(f"Concurrency at peak (Little's Law): {concurrency_at_peak:.1f}")
    print(f"Min DB connections: {max(2, int(concurrency_at_peak) + 2)}")

def scaling_analysis(rps_base, breaking_point_rps):
    print(f"\n=== Scaling cliff analysis ===")
    for multiplier in [1, 2, 5, 10, 50, 100]:
        rps = rps_base * multiplier
        ok = rps < breaking_point_rps
        print(f"{multiplier:4}× ({rps:6.1f} rps): {'OK' if ok else 'EXCEEDS BREAKING POINT'}")

if __name__ == '__main__':
    nalsd_resource_calculation(
        rps_average=0.5,
        peak_multiplier=5,
        latency_budget_ms=350,
        db_query_ms=50,
        async_calls_ms=0,  # SMS is async; not in the synchronous budget
        memory_mb_per_request=0.1
    )
    scaling_analysis(rps_base=0.5 * 5, breaking_point_rps=100)
```

## 8. Hands-on lab

See [labs/LAB20_nalsd_review/README.md](../labs/LAB20_nalsd_review/README.md).

**Goal:** Conduct a NALSD reliability design review for Brewbase's proposed analytics service (a service that aggregates order data into daily reports). Using the 8 NALSD questions, quantify the load, latency budget, failure modes, and scaling cliff. Produce a 2-page design review document with ≥3 specific recommendations.

**Success criteria:**
- All 8 NALSD questions answered with specific numbers (not "it scales well")
- Failure mode table with ≥4 failure modes and ≥4 mitigations
- Scaling cliff identified with the specific resource that breaks first
- ≥3 recommendations: each tied to a NALSD finding, specific, and measurable

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Vague load estimates ("thousands of users") | Cannot calculate resource footprint or scaling cliff | Require a specific number: daily active users, orders per day, peak RPS |
| Synchronous calls to slow or unreliable dependencies | Latency budget exceeded; cascading failures | NALSD question 4 (dependencies) must classify each as sync or async |
| No idempotency analysis for write operations | Double-writes on retries; data corruption | For every write operation, ask: "What happens if this is called twice?" |

## 10. Best practices

1. **Every design claim must have a number** — "it's scalable" is not acceptable; "it handles 100 rps with 70% CPU headroom" is.
2. **Classify all dependencies as sync or async** — synchronous calls that can be made async should be; synchronous calls to unreliable services need circuit breakers.
3. **Find the scaling cliff early** — identify at what load multiplier the design breaks and ensure the production launch is well below that cliff.
4. **Design idempotency into all write operations** — retries and duplicate events are inevitable; write operations must be safe to call twice.
5. **Review failure modes with the incident history** — the most likely failure modes are those that have already occurred in similar services.

## 11. Knowledge check

1. The "non-abstract" in NALSD means:
   a) The design avoids abstract classes and interfaces
   b) Every design decision is backed by a specific number (RPS, ms, MB) — not vague claims like "it's fast" or "it scales"
   c) The design review does not use abstract data types
   d) The framework was developed to replace abstract database design

2. The latency budget for a new dependency is calculated from:
   a) The P99 latency of the dependency's API
   b) The total SLO latency target minus the latency of all existing synchronous operations — the remaining budget is what the new dependency can consume
   c) The dependency's own SLO target
   d) The team's historical average latency

3. Idempotency is required for write operations in a distributed system because:
   a) Databases require unique primary keys
   b) Retries and duplicate messages are inevitable; a non-idempotent write called twice produces incorrect state (double-awards, double-charges, etc.)
   c) NALSD requires all writes to be idempotent
   d) Kubernetes restarts pods unexpectedly, causing duplicate writes

4. The scaling cliff analysis asks:
   a) How many servers are needed to handle the current load
   b) At what traffic multiplier (10×, 100×) does the first resource (CPU, DB, network) become saturated — identifying where a redesign would be needed
   c) How long the service has until the error budget is exhausted
   d) When the service will need a new data centre

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Apply NALSD to design a simple rate-limiting service for Brewbase (to prevent users from placing more than 10 orders per hour). Use all 8 NALSD questions: quantify the load, latency budget, data model, dependencies, failure modes, resource footprint, scaling analysis, and deployment strategy. Identify the idempotency requirement.
2. The loyalty service design from this lesson uses PostgreSQL synchronously for balance queries. At 100× load (250 rps), the PostgreSQL primary becomes a bottleneck. Design the read-replica architecture: (a) how many read replicas are needed? (b) what happens if a replica falls behind? (c) what consistency guarantee is acceptable for balance queries (strong or eventual)? Use Little's Law to validate your replica count.
3. Research Google's NALSD interview format. How does Google use NALSD in its hiring process for SRE and software engineering roles? What is the difference between a NALSD design interview and a traditional system design interview? What reliability-specific questions should a candidate expect in a NALSD interview?

## 13. Lesson summary

NALSD converts the design process from vague claims to quantified decisions. The 8 questions force every assumption to be backed by a number: load in RPS, latency budget in milliseconds, resource footprint in CPU and memory, scaling cliff at a specific multiplier. Failure mode analysis — identifying what can go wrong and what happens when it does — surfaces idempotency requirements, circuit breaker needs, and async vs. sync dependency choices before implementation. A NALSD design review is an hour of an SRE's time that prevents weeks of incident response.

## 14. Further learning

- [Google SRE NALSD](https://sre.google/workbook/non-abstract-design/) — SRE workbook section
- [System design interviews (NALSD style)](https://sre.google/workbook/non-abstract-design/) — Google's approach
- [Designing distributed systems (Brendan Burns)](https://www.oreilly.com/library/view/designing-distributed-systems/9781491983638/) — patterns for reliable distributed systems

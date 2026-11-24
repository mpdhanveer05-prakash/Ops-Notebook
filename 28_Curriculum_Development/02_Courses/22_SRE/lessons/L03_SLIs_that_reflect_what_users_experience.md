---
id: C22-L03
title: "SLIs that reflect what users experience"
course: C22
module: C22-M2
lesson_number: 3
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A service's uptime dashboard shows 99.99%. Users are filing support tickets saying orders fail. Both can be true when the SLI is measuring the wrong thing. This lesson teaches how to identify what users actually experience, translate that into SLI specifications as good-events-over-valid-events ratios, implement them in PromQL, and diagnose the gap between a healthy-looking SLO dashboard and real user pain.

## 2. Prerequisites

- C22-L01: What SRE is and how it implements DevOps
- C25-L04: Writing PromQL queries (Prometheus fundamentals)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Identify critical user journeys and the SLI types that measure each
2. Write SLI specifications as good-events-over-valid-events ratios
3. Implement SLIs in PromQL against Brewbase metrics
4. Diagnose an SLI that reports healthy while users are failing

## 4. Conceptual explanation

### Critical user journeys

A Critical User Journey (CUJ) is a path through the system that is essential for the user to achieve a goal. For Brewbase:

| Journey | Why critical | Failure consequence |
|---|---|---|
| Place an order | Core revenue path | User cannot buy coffee |
| Browse the menu | Prerequisite for ordering | User cannot see what to order |
| Order reaches CONFIRMED state | Core async path | User thinks order was placed; it was not |
| Barista views the board | Staff operation | Staff cannot prepare orders |

### SLI types

| Type | Measures | Example |
|---|---|---|
| **Availability** | Is the service responding to requests? | % of requests that return non-5xx |
| **Latency** | Is the service responding fast enough? | % of requests completing under 500ms |
| **Quality** | Is the service returning correct results? | % of search results with ≥1 relevant item |
| **Freshness** | Is the data up to date? | % of reads returning data newer than 60s |
| **Correctness** | Are calculations accurate? | % of price calculations matching expected |
| **Throughput** | Can the service handle the load? | % of periods with throughput ≥ 100 rps |
| **Durability** | Is stored data retrievable? | % of objects successfully read back after write |

### SLI specification vs SLI implementation

An **SLI specification** is a prose description: what is being measured and what constitutes good/bad.
An **SLI implementation** is the PromQL expression that computes it from available metrics.

Separating specification from implementation allows the team to change the metric source without changing the agreement.

**SLI specification example:**
> The proportion of order placement requests that complete successfully, measured at the orders-api HTTP ingress. A request is "good" if it returns HTTP 2xx within 2000ms. A request is "valid" if it is a POST to `/api/orders` from a client (not a health check or synthetic probe).

**SLI implementation (PromQL):**
```promql
# Good events: 2xx responses under 2000ms
sum(rate(http_requests_total{
  job="orders-api",
  handler="/api/orders",
  method="POST",
  code=~"2.."
}[5m]))

/

# Valid events: all requests (excluding health checks)
sum(rate(http_requests_total{
  job="orders-api",
  handler="/api/orders",
  method="POST"
}[5m]))
```

### What to exclude from valid events

Events that should NOT count toward the SLI:
- **Health check requests** (`GET /health`, `GET /ready`) — not user traffic
- **Synthetic probes** — not real user traffic; they can mask real failures
- **Internal retries** — if the application retries internally, counting each retry would inflate the error rate
- **Known maintenance window traffic** — traffic during a planned downtime should be annotated, not silently excluded

### Measurement points and their blind spots

```
Client device
  → CDN / load balancer
    → Ingress / API gateway
      → Application server (orders-api)
        → Database
```

| Measurement point | What it misses | Best for |
|---|---|---|
| **Client-side (browser/app)** | Server errors, DNS, CDN | True user experience |
| **Load balancer / ingress** | Client-side failures, DNS | Server availability |
| **Application server** | Network/LB failures | Application behaviour |
| **Synthetic probe** | Real user distribution | Availability from specific locations |

For Brewbase on kind, measuring at the orders-api's HTTP instrumentation (Prometheus metrics) is the most practical starting point. Add synthetic probes (Blackbox Exporter) to catch failures that don't reach the application.

### SLIs for asynchronous pipelines

The order placement returns HTTP 202 (accepted), but the order is not CONFIRMED until the worker processes it. The latency SLI for the async path:

```
Good event: order moves from PENDING to CONFIRMED within 30 seconds
Valid event: any order that reaches PENDING state
```

This cannot be measured from the HTTP layer; it requires application-level instrumentation: a Prometheus histogram of time-from-PENDING-to-CONFIRMED.

### The dashboard that lied

A team configured their availability SLI to count all non-5xx responses as "good." The database connection pool was exhausted during the `FAIL_DB_POOL_SIZE` fault. The orders-api returned HTTP 503 for all order placement requests — but a Kubernetes readiness probe (`GET /health`) was still returning HTTP 200, and health check traffic was included in the SLI calculation. The SLO dashboard showed 99.9% availability while users were experiencing 100% error rate on order placement.

**Fix:** exclude health check traffic from the SLI; only count traffic on the order placement endpoint.

## 5. Architecture and working principles

```mermaid
graph LR
    USER[User\nPlaces order]
    LB[Load balancer\nkind ingress]
    API[orders-api\nPromQL source]
    DB[(PostgreSQL)]
    WORKER[worker\nasync]

    USER --> LB --> API --> DB
    API --> WORKER

    SPEC["SLI specification\n(prose agreement)"]
    IMPL["SLI implementation\n(PromQL expression)"]
    DASH["SLO dashboard\n(Grafana)"]

    SPEC --> IMPL --> DASH

    style SPEC fill:#1565c0,color:#fff
    style IMPL fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The 99.99% SLO that ignored timeouts:** An API team measured HTTP status codes for their availability SLI. Requests that timed out (>30 seconds, then dropped by the load balancer) were never recorded in the application metrics — the connection was dropped before the application responded. The SLI showed 99.99% availability; users experienced 15% of requests timing out. Fix: moved the SLI measurement to the load balancer metrics, which recorded all requests including timeout-dropped ones.

**The freshness SLI that caught a stale cache:** A team measured correctness of search results but not freshness. Their cache had a TTL bug that caused results to be served from a cache that was 20 minutes stale. Users saw old inventory. The availability SLI was green. Post-incident: freshness SLI added: `% of cache reads returning data newer than 60 seconds`.

**The async SLI that exposed the worker backlog:** Brewbase's orders moved from PENDING to CONFIRMED by the worker service. During a WORKER_CRASH_RATE incident, the HTTP layer continued returning HTTP 200 to users (the order was accepted). The order never reached CONFIRMED. The async SLI (time-to-CONFIRMED) fired within 2 minutes of the fault injection. The synchronous availability SLI never fired.

## 7. Technical demonstration

```promql
# --- Brewbase SLI implementations ---

# Availability SLI: order placement (excluding health checks)
# Good: POST /api/orders returning 2xx
# Valid: all POST /api/orders requests

# Availability ratio
sum(rate(http_requests_total{
  job="orders-api",
  handler=~"/api/orders.*",
  method="POST",
  code=~"2.."
}[5m]))
/
sum(rate(http_requests_total{
  job="orders-api",
  handler=~"/api/orders.*",
  method="POST"
}[5m]))

# Latency SLI: order placement under 500ms
# Good: requests completing under 500ms
sum(rate(http_request_duration_seconds_bucket{
  job="orders-api",
  handler=~"/api/orders.*",
  method="POST",
  le="0.5"
}[5m]))
/
sum(rate(http_request_duration_seconds_count{
  job="orders-api",
  handler=~"/api/orders.*",
  method="POST"
}[5m]))

# Availability SLI: menu browsing (GET /api/menu returning 2xx)
sum(rate(http_requests_total{
  job="orders-api",
  handler="/api/menu",
  method="GET",
  code=~"2.."
}[5m]))
/
sum(rate(http_requests_total{
  job="orders-api",
  handler="/api/menu",
  method="GET"
}[5m]))

# Async SLI: order confirmation within 30s
# (requires application instrumentation: order_confirmation_duration_seconds histogram)
sum(rate(order_confirmation_duration_seconds_bucket{le="30"}[5m]))
/
sum(rate(order_confirmation_duration_seconds_count[5m]))

# --- The broken SLI diagnosis ---
# This counts health checks as valid events — WRONG
sum(rate(http_requests_total{job="orders-api", code=~"2.."}[5m]))
/
sum(rate(http_requests_total{job="orders-api"}[5m]))
# /health returns 200 → inflates the numerator during a DB outage

# Check: how much traffic is health checks?
sum(rate(http_requests_total{job="orders-api", handler="/health"}[5m]))
/
sum(rate(http_requests_total{job="orders-api"}[5m]))
# If > 10%, health checks are distorting your SLI
```

## 8. Hands-on lab

See [labs/LAB03_sli_diagnosis/README.md](../labs/LAB03_sli_diagnosis/README.md).

**Goal:** Brewbase on kind has an SLO dashboard that shows 99.99% availability during a FAIL_DB_POOL_SIZE fault. Find the flaws in the existing SLI implementation (health checks counted as valid events, timeouts not reaching the server, async failures invisible), write correct SLI specifications and PromQL, and show the real impact.

**Success criteria:**
- Three SLI flaws identified with evidence
- Correct SLI specifications (prose) for order placement and menu browsing
- PromQL implementations deployed as PrometheusRule recording rules
- Dashboard showing real SLI during fault injection vs. the broken SLI

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Including health check traffic in valid events | SLI shows healthy during service outage | Filter `handler!="/health"` from valid events |
| Measuring SLI only on the happy path | Long-tail latency missed | Include all requests; use the latency histogram buckets |
| Using counters without `rate()` | "No data" or negative values after restart | Always wrap counters in `rate()` or `increase()` |

## 10. Best practices

1. **Write the SLI specification before the PromQL** — the specification is the agreement; the PromQL is an implementation detail.
2. **Exclude health checks from valid events** — health check traffic inflates the numerator and masks real user-facing failures.
3. **Instrument async paths explicitly** — HTTP status codes cannot measure async pipeline health; add application-level histograms.
4. **Validate the SLI by injecting a known fault** — if injecting FAIL_DB_POOL_SIZE doesn't change the SLI, the SLI is wrong.
5. **Choose measurement points that capture the full user path** — a server-side SLI misses CDN and network failures.

## 11. Knowledge check

1. An SLI specification differs from an SLI implementation in that:
   a) The specification is written in PromQL; the implementation is a Grafana dashboard
   b) The specification is a prose description of what constitutes good/bad events; the implementation is the PromQL expression that computes it from metrics — allowing the two to evolve independently
   c) The specification is an SLA requirement; the implementation is an SLO target
   d) They are the same thing; "specification" is older terminology

2. Health check requests should be excluded from SLI valid events because:
   a) Health check requests always succeed and would make the SLI too high
   b) Health check requests are not user traffic; counting them as valid events means the SLI stays high even during a user-facing outage, masking real failures
   c) Health check requests come from internal IPs that are excluded by Prometheus scrape rules
   d) The Kubernetes health check endpoint is not instrumented by default

3. For an asynchronous order confirmation pipeline (order placed → worker processes → CONFIRMED), the HTTP 202 response from the API does NOT measure:
   a) Whether the API accepted the order
   b) Whether the user's request reached the server
   c) Whether the worker processed the order and moved it to CONFIRMED state
   d) Whether the HTTP connection was established successfully

4. The latency SLI is most useful when measured as:
   a) The average response time across all requests
   b) The proportion of requests completing within a threshold (e.g., 500ms), expressed as a ratio — not the average, which is misleading for skewed distributions
   c) The 50th percentile (median) response time
   d) The maximum response time observed in the measurement window

**Answers:** 1-b, 2-b, 3-c, 4-b

## 12. Practical assignment

1. Write SLI specifications for three Brewbase user journeys: (a) place an order (HTTP layer), (b) order reaches CONFIRMED (async pipeline), (c) browse the menu. For each, specify: the journey, the SLI type, what constitutes a good event, what constitutes a valid event, and what should be excluded.
2. Implement the SLIs from assignment 1 as PromQL expressions. Deploy them as PrometheusRule recording rules named `brewbase:sli:order_placement:ratio_rate5m`, etc. Test each by injecting the relevant fault and verifying the SLI drops below 1.0.
3. Research synthetic monitoring as a measurement point for SLIs. How does the Prometheus Blackbox Exporter work? Write a Blackbox Exporter probe configuration for the Brewbase order placement endpoint and explain how its SLI would differ from the application server metrics SLI.

## 13. Lesson summary

SLIs measure what users actually experience, not what the internal metrics show. Start with critical user journeys (place order, browse menu, order confirmed). Write SLI specifications as prose (good events/valid events) before writing PromQL. Exclude health checks and synthetic probes from valid events. Instrument async pipelines explicitly with application-level histograms. Validate every SLI by injecting a fault and confirming the SLI drops. A dashboard that stays green during a user-facing outage has a broken SLI.

## 14. Further learning

- [Google SRE workbook Ch. 2: SLOs](https://sre.google/workbook/implementing-slos/) — SLI specification examples
- [SLI and SLO in practice](https://sre.google/workbook/slo-document/) — SLO document template
- [Prometheus histogram best practices](https://prometheus.io/docs/practices/histograms/) — latency SLI implementation

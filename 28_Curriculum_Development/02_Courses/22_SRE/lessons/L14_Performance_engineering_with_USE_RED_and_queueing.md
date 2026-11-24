---
id: C22-L14
title: "Performance engineering with USE, RED and queueing"
course: C22
module: C22-M6
lesson_number: 14
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Performance problems are the most common source of SLO budget consumption after deployments. Diagnosing them requires a structured model: not "what metric do I look at next?" but "which part of the system is the bottleneck?" This lesson teaches two complementary frameworks — USE (for resource-oriented systems) and RED (for request-oriented services) — and queueing theory fundamentals (Little's Law), applied to Brewbase's orders-api and PostgreSQL.

## 2. Prerequisites

- C22-L06: Symptom-based alerting and burn-rate alerts
- C25-L04: Writing PromQL queries (recommended)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply the USE method to identify a resource bottleneck in a Kubernetes pod
2. Apply the RED method to identify a request throughput or latency problem in a service
3. Use Little's Law to calculate the relationship between throughput, latency, and concurrency
4. Diagnose a Brewbase performance incident using both methods

## 4. Conceptual explanation

### The USE method (Brendan Gregg)

USE = **Utilisation**, **Saturation**, **Errors**

Apply to every resource in the system:

| Resource | Utilisation | Saturation | Errors |
|---|---|---|---|
| CPU | % of time busy | Run queue length | CPU throttling events |
| Memory | % of total used | Swap rate / OOM events | OOM kills |
| Network | % of link capacity used | Drops, backlog | Packet errors, retransmits |
| Disk I/O | % of time busy | I/O wait queue length | I/O errors |
| DB connection pool | Active connections / max connections | Queue waiting for a connection | Connection errors |

**USE in PromQL for Brewbase:**
```promql
# CPU utilisation (orders-api pod)
sum(rate(container_cpu_usage_seconds_total{
  pod=~"orders-api-.*",
  container="orders-api"
}[5m])) by (pod)
/ 
sum(kube_pod_container_resource_limits{
  pod=~"orders-api-.*",
  container="orders-api",
  resource="cpu"
}) by (pod)

# Memory saturation (OOM kills indicate saturation)
sum(kube_pod_container_status_last_terminated_reason{
  reason="OOMKilled",
  pod=~"orders-api-.*"
}) by (pod)

# DB connection pool utilisation
pg_stat_database_numbackends{datname="brewbase"}
/ pg_settings_max_connections
```

### The RED method (Tom Wilkie)

RED = **Rate**, **Errors**, **Duration**

Apply to every service (HTTP, gRPC, database):

| Metric | What it measures | PromQL pattern |
|---|---|---|
| **Rate** | Requests per second | `rate(requests_total[5m])` |
| **Errors** | Error rate (absolute or ratio) | `rate(requests_total{code=~"5.."}[5m])` |
| **Duration** | Latency distribution (P50, P95, P99) | `histogram_quantile(0.99, ...)` |

RED is symmetric with the SLI model: errors → availability SLI; duration → latency SLI; rate → throughput SLI.

**RED in PromQL for Brewbase orders-api:**
```promql
# Rate: requests per second
sum(rate(http_requests_total{job="orders-api", handler=~"/api/orders.*"}[5m]))

# Errors: error ratio
sum(rate(http_requests_total{job="orders-api", handler=~"/api/orders.*", code=~"5.."}[5m]))
/ sum(rate(http_requests_total{job="orders-api", handler=~"/api/orders.*"}[5m]))

# Duration: 99th percentile latency
histogram_quantile(0.99, sum by (le) (rate(
  http_request_duration_seconds_bucket{
    job="orders-api",
    handler=~"/api/orders.*"
  }[5m]
)))
```

### USE + RED together

USE finds WHERE the bottleneck is (which resource is the problem). RED finds WHAT the user experiences (the symptom). To diagnose a performance incident:

1. Start with RED: "Order placement P99 latency is 3000ms (SLI failing)"
2. Apply USE to find the bottleneck:
   - CPU utilisation 15% — not the bottleneck
   - Memory utilisation 60% — not the bottleneck
   - DB connection pool: 10 active / 10 max = 100% utilisation — BOTTLENECK

### Little's Law

Little's Law: `L = λ × W`

- **L** = average number of requests in the system (concurrency)
- **λ** = average arrival rate (requests per second)
- **W** = average time each request spends in the system (latency in seconds)

This is a fundamental relationship: for any stable queuing system, concurrency = throughput × latency.

**Brewbase application:**
```
Orders-api: 
  λ = 100 requests/second (peak load)
  W = 0.5 seconds (P99 latency target)
  L = 100 × 0.5 = 50 concurrent requests in-flight at any time

If DB connection pool is sized at 10 connections:
  Max concurrent DB requests = 10
  If each order requires 1 DB connection for 0.1s:
  Max throughput = 10 / 0.1 = 100 requests/second (barely enough)

If latency doubles to W = 1.0 second:
  L = 100 × 1.0 = 100 concurrent requests
  DB pool needed: 100 × 0.1 / 1.0 = 10 connections
  But retries add 2× load: effective λ = 200
  DB connections needed: 200 × 0.1 / 1.0 = 20 connections
  Pool exhaustion: pool size 10 < required 20 → 503s
```

Little's Law explains why the INVENTORY_LATENCY_MS fault causes DB pool exhaustion: doubling latency doubles concurrency, which exhausts the pool.

### The latency histogram

Performance problems are almost always visible in the latency distribution, not the average. The P50 (median) can be fine while the P99 is catastrophic:
- P50: 50ms (most requests are fast)
- P99: 3000ms (1% of requests wait 3 seconds — these are timeout-bound)

Always look at percentiles, not averages:
```promql
# P50, P95, P99 latency for orders-api
histogram_quantile(0.50, sum by (le) (rate(http_request_duration_seconds_bucket{job="orders-api"}[5m])))
histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{job="orders-api"}[5m])))
histogram_quantile(0.99, sum by (le) (rate(http_request_duration_seconds_bucket{job="orders-api"}[5m])))
```

## 5. Architecture and working principles

```mermaid
graph TD
    RED_SYMPTOM["RED: P99 latency > 500ms\n(user-visible symptom)"]
    USE_INVESTIGATE["USE: which resource?\nCPU / Memory / Disk / Pool"]
    POOL_UTIL["DB connection pool\n100% utilised → bottleneck found"]
    LITTLES_LAW["Little's Law:\nL = λ × W\nwhy the pool is exhausted"]
    FIX["Fix: increase pool size\nor reduce latency"]
    VERIFY["RED: P99 latency restored\nSLI passes analysis"]

    RED_SYMPTOM --> USE_INVESTIGATE --> POOL_UTIL --> LITTLES_LAW --> FIX --> VERIFY

    style RED_SYMPTOM fill:#c62828,color:#fff
    style FIX fill:#1565c0,color:#fff
    style VERIFY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The average that lied:** An orders-api average latency was 85ms — well within the 500ms target. The team was not concerned. Users were filing support tickets about "slow" orders. Investigation: P99 latency was 4200ms. The 1% of requests at 4+ seconds were overwhelmingly from mobile users on 4G with longer response timeouts. Average latency had hidden the problem entirely. Post-incident: all latency SLIs changed from average to P99; no averages in dashboards.

**Little's Law diagnosis:** A team was puzzling over DB pool exhaustion that seemed to have no cause — they had not changed the pool size or the traffic level. What had changed: a new feature added a second DB query per order (for the new loyalty-points service). The latency per order went from 150ms to 300ms (W doubled). By Little's Law, the required concurrency doubled. The pool, sized for the old workload, was now exactly half what was needed. Fix: doubled the pool size; the latency returned to 150ms.

**USE-first diagnosis:** An SRE received a Sev-3 alert: order placement latency slightly above target. Standard instinct: check the logs, see what's wrong. USE-first approach: check CPU (45%), memory (70%), network drops (zero), disk I/O (5%), DB pool (9/10 — almost saturated). The DB pool was the bottleneck. No log review needed. Pool size increased. Latency returned to normal in 2 minutes.

## 7. Technical demonstration

```bash
# USE investigation for orders-api

# CPU utilisation
kubectl top pods -n brewbase-production -l app=orders-api

# Memory (and OOM check)
kubectl describe pods -n brewbase-production -l app=orders-api | \
  grep -E "OOMKilled|Limits|Requests|Memory"

# DB connection pool status
kubectl exec -n brewbase-production deployment/orders-api -- \
  wget -qO- http://localhost:3000/metrics | grep -E "pool|connection|db"

# --- RED investigation (Prometheus queries) ---
# Rate
# sum(rate(http_requests_total{job="orders-api"}[5m]))

# Error ratio
# sum(rate(http_requests_total{job="orders-api", code=~"5.."}[5m]))
# / sum(rate(http_requests_total{job="orders-api"}[5m]))

# P99 latency
# histogram_quantile(0.99, sum by (le) (rate(
#   http_request_duration_seconds_bucket{job="orders-api"}[5m]
# )))

# --- Little's Law calculation ---
python3 << 'EOF'
def littles_law(rate_rps, latency_s):
    """Calculate required concurrency."""
    return rate_rps * latency_s

# Normal operation
rate = 100   # requests/second
latency = 0.15  # 150ms per request
concurrency = littles_law(rate, latency)
print(f"Normal: {rate} rps × {latency}s = {concurrency} concurrent requests")

# With INVENTORY_LATENCY_MS=2000 and retries
rate_with_retries = 200  # client retries double the rate
latency_degraded = 2.0   # 2000ms per request
concurrency_degraded = littles_law(rate_with_retries, latency_degraded)
print(f"Degraded: {rate_with_retries} rps × {latency_degraded}s = {concurrency_degraded} concurrent requests")

pool_size = 10
print(f"DB pool size: {pool_size}")
print(f"Pool utilisation (normal): {concurrency * 0.1 / pool_size:.0%}")
print(f"Pool utilisation (degraded): {concurrency_degraded * 0.1 / pool_size:.0%}")
# 0.1 = fraction of time each request uses a DB connection
EOF
```

## 8. Hands-on lab

See [labs/LAB14_performance/README.md](../labs/LAB14_performance/README.md).

**Goal:** Inject INVENTORY_LATENCY_MS=2000 and observe the performance impact. Apply the USE method to identify the DB connection pool as the bottleneck. Apply the RED method to quantify the user-visible impact. Use Little's Law to explain why 2000ms latency causes pool exhaustion. Implement the fix (increase pool size) and verify restoration.

**Success criteria:**
- USE investigation completed with evidence for each resource (CPU/memory/pool)
- RED metrics captured (rate, error ratio, P99 latency) before and after the fault
- Little's Law calculation showing why the pool size was insufficient
- Fix applied and SLI restored to >99%

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using average latency for performance diagnosis | Real performance problems (P99 tail) hidden | Always use P95 or P99 latency; never averages |
| Applying USE to services, not resources | "Service utilisation" is not a USE metric | USE applies to resources (CPU, memory, pool); RED applies to services (request paths) |
| Not accounting for retries in Little's Law | Concurrency underestimated | Add retry multiplier: effective rate = arrival rate × (1 + retry_probability) |

## 10. Best practices

1. **Always look at percentiles, not averages** — P99 is what SLOs care about; averages hide tail latency.
2. **Apply USE first for infrastructure bottlenecks** — resource saturation explains most performance incidents.
3. **Apply RED for service-level diagnosis** — RED metrics directly map to SLI measurements.
4. **Use Little's Law before sizing** — before setting DB pool size, DB thread count, or connection limits, calculate the required concurrency at peak load.
5. **Establish baselines** — USE and RED metrics at normal load provide the comparison point; without baselines, "high" is undefined.

## 11. Knowledge check

1. The USE method is best applied to:
   a) Services (APIs, databases as a whole)
   b) Physical or logical resources (CPU, memory, connection pools, disks) — the building blocks of a system
   c) User journeys (order placement, menu browsing)
   d) Deployment pipelines

2. By Little's Law, if orders-api receives 200 requests/second and each request takes 0.5 seconds, the number of concurrent requests in the system is:
   a) 400
   b) 100
   c) 0.0025
   d) 0.5

3. The RED "Duration" metric is best measured as:
   a) The average response time across all requests
   b) A histogram-based percentile (P50, P95, P99) — revealing the full distribution including tail latency
   c) The minimum and maximum response time
   d) The standard deviation of response time

4. A DB connection pool at 100% utilisation is an example of which USE component?
   a) Errors
   b) Rate
   c) Utilisation — the resource (connection pool) is fully occupied; no capacity remains for new requests
   d) Saturation

**Answers:** 1-b, 2-b (200 × 0.5 = 100), 3-b, 4-c

## 12. Practical assignment

1. Using the RED method, write PromQL queries that would identify a Brewbase performance incident from the following symptoms: (a) order placement rate dropped from 100 to 60 rps, (b) error ratio increased from 0.1% to 15%, (c) P99 latency increased from 300ms to 2800ms. For each query, explain what the metric reveals about the incident.
2. Apply Little's Law to the following scenario: Brewbase adds a new loyalty-points feature that makes two DB queries per order (instead of one). The DB pool is currently sized for 100 concurrent requests. Each query takes 20ms. At 500 requests/second peak load, is the current pool sufficient? Show your calculation and recommend a minimum pool size.
3. Research the concept of "coordinated omission" in latency measurement. Why is a simple latency histogram misleading under high load? How does Gil Tene's HdrHistogram address this? How would coordinated omission affect the Brewbase latency SLI if the measurement is taken at the application server?

## 13. Lesson summary

USE (Utilisation, Saturation, Errors) diagnoses resource bottlenecks; RED (Rate, Errors, Duration) diagnoses service-level performance. Apply them together: RED reveals the user-visible symptom (P99 latency above target), USE finds the bottleneck (DB pool at 100% utilisation). Little's Law (L = λ × W) connects throughput, latency, and concurrency — explaining how doubling upstream latency can double concurrency requirements and exhaust connection pools. Always measure performance at percentiles (P95, P99), not averages. These frameworks turn performance diagnosis from intuition into a systematic, structured investigation.

## 14. Further learning

- [Brendan Gregg: USE Method](https://www.brendangregg.com/usemethod.html) — the original reference
- [Tom Wilkie: RED Method](https://grafana.com/blog/2018/08/02/the-red-method-how-to-instrument-your-services/) — Grafana blog
- [Little's Law in practice](https://brooker.co.za/blog/2018/09/13/littles-law.html) — AWS blog with examples
- [Latency and queueing theory](https://sre.google/sre-book/addressing-cascading-failures/) — SRE book on cascading failures

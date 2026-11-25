---
id: C25-L04
title: "PromQL for operators"
course: C25
module: C25-M2
lesson_number: 4
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

PromQL is the query language for Prometheus. It is a functional language designed around time series operations: selecting, filtering, aggregating, and comparing. This lesson teaches PromQL from first principles to production-useful queries: instant vectors, range vectors, the most important functions (`rate`, `irate`, `increase`, `histogram_quantile`, `predict_linear`), binary operations, aggregation operators, and writing the five most useful queries for every service.

## 2. Prerequisites

- C25-L03: Prometheus architecture and scraping

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write instant vector selectors with label matchers to retrieve specific metrics
2. Apply `rate()` and `increase()` to counters, and explain why bare counter queries are wrong
3. Use `histogram_quantile()` to compute request latency percentiles
4. Aggregate time series with `sum`, `avg`, `count`, `max`, `min` by label dimensions
5. Write the five core PromQL queries for a web service: request rate, error rate, p99 latency, saturation, and availability

## 4. Conceptual explanation

### Data types

PromQL operates on four types:
- **Instant vector:** A set of time series, each with a single sample at the current evaluation time
- **Range vector:** A set of time series, each with a window of samples (e.g., last 5 minutes)
- **Scalar:** A single floating-point number
- **String:** A string constant (rarely used in queries)

### Instant vector selectors

```promql
# All series for a metric
http_requests_total

# Filter by label equality
http_requests_total{job="orders-api"}

# Filter by label regex match
http_requests_total{job=~"orders.*|inventory.*"}

# Filter out a label value
http_requests_total{status!="200"}

# Combine filters
http_requests_total{job="orders-api",status=~"5.."}
```

Label matchers: `=` (equal), `!=` (not equal), `=~` (regex match), `!~` (regex not match).

### Range vector selectors

Append `[duration]` to get a range vector:

```promql
# Last 5 minutes of samples for http_requests_total
http_requests_total[5m]
```

Range vectors are inputs to functions — you cannot plot them directly.

### rate() — the most important function

`rate()` calculates the per-second rate of increase of a counter over the given range, accounting for resets:

```promql
# Requests per second over the last 5 minutes
rate(http_requests_total{job="orders-api"}[5m])
```

**Rule:** Always use `rate()` on counters, never bare counters. `rate()` handles process restarts (counter resets). `irate()` uses only the last two samples — spikier, useful for fast-changing metrics.

```promql
# Error rate per second
rate(http_requests_total{job="orders-api",status=~"5.."}[5m])

# Total requests in the last hour (not per-second)
increase(http_requests_total{job="orders-api"}[1h])
```

### histogram_quantile()

```promql
# p99 request latency over the last 5 minutes
histogram_quantile(
  0.99,
  rate(http_request_duration_seconds_bucket{job="orders-api"}[5m])
)

# p50, p95, p99 on a single chart (via multiple queries or recording rules)
histogram_quantile(0.50, rate(http_request_duration_seconds_bucket[5m]))
histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m]))
histogram_quantile(0.99, rate(http_request_duration_seconds_bucket[5m]))
```

### Aggregation operators

Aggregation collapses multiple time series into fewer series. The `by` and `without` clauses control which labels are preserved:

```promql
# Total request rate across all instances of orders-api
sum(rate(http_requests_total{job="orders-api"}[5m]))

# Total request rate per status code
sum by(status) (rate(http_requests_total{job="orders-api"}[5m]))

# Average CPU usage per job
avg by(job) (rate(node_cpu_seconds_total{mode!="idle"}[5m]))

# Maximum memory per instance
max by(instance) (node_memory_MemUsed_bytes)

# Count of active instances
count(up{job="orders-api"} == 1)
```

### Binary operations

Binary operators (`+`, `-`, `*`, `/`, `%`, `^`) and comparison operators (`==`, `!=`, `>`, `<`, `>=`, `<=`) operate element-wise on vectors with matching label sets.

```promql
# Error ratio (errors / total requests)
rate(http_requests_total{status=~"5.."}[5m])
/
rate(http_requests_total[5m])

# Memory used as a percentage
(node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes)
/ node_memory_MemTotal_bytes * 100

# Alert condition: error rate > 5%
(
  rate(http_requests_total{status=~"5.."}[5m])
  / rate(http_requests_total[5m])
) > 0.05
```

### Useful functions

```promql
# Predict disk full time (seconds until full)
predict_linear(node_filesystem_avail_bytes[1h], 4*3600)

# Smoothed gauge change rate
deriv(queue_depth[5m])

# Top 5 endpoints by request rate
topk(5, rate(http_requests_total[5m]))

# Minimum non-zero value across all instances
min(rate(http_requests_total[5m]) > 0)

# Time since last restart (counter reset)
time() - process_start_time_seconds
```

### The five core service queries

For every service, write and save these five queries:

```promql
# 1. Request rate (RPS)
sum(rate(http_requests_total{job="orders-api"}[5m]))

# 2. Error rate (fraction of 5xx)
sum(rate(http_requests_total{job="orders-api",status=~"5.."}[5m]))
/
sum(rate(http_requests_total{job="orders-api"}[5m]))

# 3. p99 latency (seconds)
histogram_quantile(
  0.99,
  sum by(le) (rate(http_request_duration_seconds_bucket{job="orders-api"}[5m]))
)

# 4. Saturation (CPU usage %)
100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# 5. Availability (% of time service is up)
avg_over_time(up{job="orders-api"}[1h]) * 100
```

## 5. Architecture and working principles

```mermaid
graph LR
    TSDB[("Prometheus TSDB")]
    PROMQL["PromQL engine\n(query evaluation)"]
    API["HTTP API\n/api/v1/query\n/api/v1/query_range"]
    GRAFANA["Grafana\npanels"]
    ALERTS["Alert rules\n(evaluation_interval)"]

    TSDB --> PROMQL
    PROMQL --> API
    API --> GRAFANA
    PROMQL --> ALERTS

    style TSDB fill:#1565c0,color:#fff
    style PROMQL fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The bare counter dashboard:** A team built a Grafana dashboard showing `http_requests_total` as a time series. The dashboard showed a monotonically increasing sawtooth wave that reset to zero every time the service restarted. The team could not tell if the service was healthy. After switching to `rate(http_requests_total[5m])`, the dashboard showed requests per second — immediately interpretable. Alert thresholds became possible.

**The wrong label sum:** An engineer wrote `sum(rate(http_request_duration_seconds_bucket[5m]))` without `by(le)` before `histogram_quantile`. The query summed across the `le` label, destroying the bucket structure. `histogram_quantile` returned NaN. Fix: always `sum by(le)` before histogram_quantile.

**The predict_linear capacity alarm:** A team set up `predict_linear(node_filesystem_avail_bytes[6h], 24*3600) < 0` as an alert. The disk was filling steadily due to a misconfigured log rotation. The alert fired 24 hours before the disk would have filled, giving time to fix log rotation before any service was affected.

## 7. Technical demonstration

```promql
# Open Prometheus at http://localhost:9090 and try these in order:

# 1. Instant vector — all up metrics
up

# 2. Filter to one job
up{job="orders-api"}

# 3. Rate on a counter — requests per second
rate(http_requests_total{job="orders-api"}[5m])

# 4. Sum by status to see breakdown
sum by(status) (rate(http_requests_total{job="orders-api"}[5m]))

# 5. Error fraction
sum(rate(http_requests_total{job="orders-api",status=~"5.."}[5m]))
  / sum(rate(http_requests_total{job="orders-api"}[5m]))

# 6. p99 latency
histogram_quantile(
  0.99,
  sum by(le) (rate(http_request_duration_seconds_bucket{job="orders-api"}[5m]))
)

# 7. Predict disk full in 4 hours (returns seconds to full; negative = already full)
predict_linear(node_filesystem_avail_bytes{mountpoint="/"}[2h], 4*3600)

# 8. Memory used % per node
100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)

# 9. CPU usage % per core (useful for saturation)
100 - (avg by(cpu) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# 10. Top 5 containers by CPU
topk(5, rate(container_cpu_usage_seconds_total{name!=""}[5m]))
```

## 8. Hands-on lab

**Lab C25-LAB04: Write the Brewbase service queries in Prometheus**

1. Write and test the five core service queries (request rate, error rate, p99 latency, saturation, availability) for both orders-api and inventory-api.
2. Write a query that shows the error rate differential between services: `orders-api` error rate minus `inventory-api` error rate.
3. Write a query that counts the number of PostgreSQL active connections using `pg_stat_activity_count{state="active"}`.
4. Write a query that predicts when the Brewbase data directory will fill to 80% (use `node_filesystem_avail_bytes` and `predict_linear`).
5. Use `abs()` and a comparison operator to write a query that fires when any node's memory available drops below 500MB: `node_memory_MemAvailable_bytes < 500 * 1024 * 1024`.

**Success criteria:**
- All five core queries return non-NaN values for both services
- Predict-disk-full query returns a positive number (not NaN)
- Each query is documented with the question it answers

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Querying a counter directly without `rate()` | Sawtooth graph; useless for alerts | Always use `rate()`, `irate()`, or `increase()` on counters |
| `histogram_quantile` without `sum by(le)` | Returns NaN | Always `sum by(le) (rate(...bucket[5m]))` before `histogram_quantile` |
| Using too short a range vector (`[1m]`) | Noisy, unreliable rate | Use `[5m]` as default; shorter ranges are noisier |
| Binary operation label mismatch | Returns empty result silently | Use `on(label)` or `ignoring(label)` to control which labels must match |
| Aggregating away a needed label before alert | Alert fires for all instances at once | Keep the `instance` label in aggregation with `by(instance, ...)` |

## 10. Best practices

1. **`sum by(le)` before `histogram_quantile`** — this aggregates buckets across replicas correctly; forgetting `by(le)` destroys the bucket structure.
2. **Use `[5m]` range vectors as the default** — 5 minutes smooths out individual spikes while remaining responsive to real trends; adjust based on SLO window.
3. **Document every query with the question it answers** — a PromQL query without context is unreadable 6 months later; use Grafana panel titles and descriptions.
4. **Avoid bare counters in dashboards** — a sawtooth counter graph provides no actionable information; always use `rate()` or `increase()`.
5. **Use recording rules for expensive queries** — `histogram_quantile` over all buckets is expensive; pre-compute it in a recording rule (covered in L06).

## 11. Knowledge check

1. Why is `rate(http_requests_total[5m])` better than plotting `http_requests_total` directly?

   a) `rate()` is faster to query
   b) `http_requests_total` is a counter that only increases and resets on process restart; plotting it directly shows a sawtooth graph that is difficult to read and cannot be used for alerting on request rate; `rate()` calculates the per-second rate of increase while handling counter resets gracefully, producing a smooth, interpretable value that can be used in alert conditions and dashboard panels
   c) Prometheus cannot plot raw counters
   d) `rate()` automatically filters out errors

2. The `by(le)` clause in `sum by(le) (rate(metric_bucket[5m]))` is required because:

   a) `le` is a reserved label in Prometheus
   b) Histogram buckets are identified by the `le` label (less-than-or-equal boundary value); `histogram_quantile()` requires the full set of `le` boundaries to compute quantiles; if you `sum` without `by(le)`, the `le` label is dropped and all bucket values are collapsed into one number, destroying the information needed to compute percentiles; the result of `histogram_quantile()` on that collapsed sum is NaN
   c) `sum` without `by` is not valid PromQL
   d) `le` labels contain the measurement unit

3. `predict_linear(metric[1h], 3600)` returns:

   a) The metric value 1 hour ago
   b) A scalar forecast of the metric's value 3600 seconds (1 hour) in the future, extrapolated linearly from the trend observed over the last 1 hour; `predict_linear(node_filesystem_avail_bytes[6h], 4*3600) < 0` is a useful alert condition meaning "if disk free space continues to decrease at its current rate, it will reach zero within 4 hours"
   c) The rate of change per second
   d) The average value over the last 3600 seconds

4. A binary operation `metric_a / metric_b` returns empty results when:

   a) The metrics have different units
   b) When the label sets of the two metrics do not match — PromQL binary operations require the right-hand and left-hand series to have identical label sets (after any `on()` or `ignoring()` clauses) to find pairs to operate on; if orders-api has `{job="orders-api"}` and the denominator metric has `{job="orders_api"}` (underscore vs hyphen), no pairs match and the result is empty; use `on(label1, label2)` to restrict matching to specific labels or `ignoring(label)` to exclude specific labels from matching
   c) The metrics have different scrape intervals
   d) Division by a counter is not supported in PromQL

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using `http_request_duration_seconds_bucket` from Brewbase, write PromQL to compute p50, p95, and p99 latency for orders-api over the last 5, 15, and 60 minutes. How does the p99 change as the range window increases? What does this tell you about tail latency behaviour?
2. Write a PromQL query that alerts when the error rate for any service exceeds 1% and the request rate for that service is above 10 RPS. The query must not fire for services with very low traffic (< 10 RPS). Document why the traffic threshold is important.
3. Using `node_cpu_seconds_total`, write a PromQL expression that shows CPU utilisation per core, then write a second expression that shows the total CPU utilisation across all cores as a percentage. Test both against your lab node-exporter. Document any differences between how single-core and multi-core machines report these metrics.

## 13. Lesson summary

PromQL is a functional query language operating on instant vectors, range vectors, scalars, and strings. The key functions are `rate()` and `irate()` for counters, `histogram_quantile()` for latency percentiles (always with `sum by(le)`), and `predict_linear()` for capacity forecasting. Aggregation operators (`sum`, `avg`, `max`, `count`) with `by` clauses collapse label dimensions. The five core service queries — request rate, error rate, p99 latency, saturation, and availability — form the foundation of every Grafana dashboard and alert rule.

## 14. Further learning

- [Prometheus PromQL documentation](https://prometheus.io/docs/prometheus/latest/querying/basics/)
- [PromQL cheat sheet](https://promlabs.com/promql-cheat-sheet/)
- [Histogram and summary comparison](https://prometheus.io/docs/practices/histograms/)
- [PromQL for Humans (Julius Volz)](https://timber.io/blog/promql-for-humans/)

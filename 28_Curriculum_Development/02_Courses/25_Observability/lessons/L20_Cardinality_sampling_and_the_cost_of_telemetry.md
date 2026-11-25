---
id: C25-L20
title: "Cardinality, sampling and the cost of telemetry"
course: C25
module: C25-M7
lesson_number: 20
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

Telemetry is not free. Every active Prometheus time series consumes approximately 1–3 bytes of TSDB memory per sample. Every log line ingested by Loki has CPU, storage, and I/O costs. Every trace stored by Tempo has serialisation overhead and disk cost. Without deliberate cost management, an observability platform grows to consume 15–20% of total infrastructure spend — which is unsustainable. This lesson teaches how to identify and eliminate high-cardinality metrics, apply intelligent sampling to traces, and design a retention policy that balances cost against operational value.

## 2. Prerequisites

- C25-L04: PromQL
- C25-L09: Log pipelines
- C25-L12: Distributed tracing

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define cardinality and explain why it is the primary cost driver for metrics
2. Use PromQL to identify the highest-cardinality metrics in a Prometheus instance
3. Apply label dropping and metric filtering to reduce cardinality
4. Configure head-based and tail-based sampling for traces
5. Design a retention policy matrix for metrics, logs, and traces

## 4. Conceptual explanation

### Cardinality in Prometheus

**Cardinality** is the number of unique combinations of label values for a metric. It equals the number of active time series.

```
# Low cardinality: 2 methods × 3 status codes × 1 endpoint = 6 series
http_requests_total{method="GET", status="200", endpoint="/orders"}
http_requests_total{method="GET", status="404", endpoint="/orders"}
http_requests_total{method="POST", status="200", endpoint="/orders"}
...

# High cardinality: each user_id creates a new series
http_requests_total{user_id="usr_a3f7b2c"}  ← one new series per user
http_requests_total{user_id="usr_b8d1e4f"}
# 1 million users = 1 million series
```

**The cardinality formula:**
```
active_series = Σ (cardinality of each metric)
             = Σ (Π label values per label dimension)
```

**Memory cost:** Each active Prometheus time series requires approximately 2 bytes per sample in TSDB (compressed). But the in-memory head block (the last 2 hours) requires ~300 bytes per series for indexing. At 10 million active series: 10M × 300 bytes = 3 GB just for indexing.

### Finding high-cardinality metrics

```promql
# Top 20 metrics by series count
topk(20,
  count by (__name__) ({__name__=~".+"})
)

# Which labels cause high cardinality for a specific metric?
count by (user_id) (http_requests_total)  # count unique user_id values
count by (trace_id) (some_metric)          # trace_id = cardinality bomb

# Total active series
prometheus_tsdb_head_series

# Growth rate (indicates a cardinality leak)
rate(prometheus_tsdb_head_series[5m]) > 0
```

### Common cardinality mistakes

| Anti-pattern | Why it's a problem | Fix |
|---|---|---|
| `user_id` as a label | 1M users = 1M series; Prometheus OOMKills | Store user_id in log lines or trace attributes, not labels |
| `trace_id` as a label | Each request gets a unique trace_id; unbounded cardinality | Never put trace_id in Prometheus labels |
| `request_path` with query parameters | `/orders?page=1`, `/orders?page=2` etc. each create a unique series | Normalise paths: strip query parameters in relabelling |
| Kubernetes pod name as label | Pods restart with new names; dead series accumulate | Use `pod` only for debugging; prefer `app` or `deployment` |
| Dynamic error messages as labels | `error="connection refused to 10.0.0.1:5432"` changes with IP | Use error codes or error types as labels |

### Fixing cardinality: label dropping

```yaml
# prometheus.yml — drop high-cardinality labels before storage
scrape_configs:
  - job_name: 'orders-api'
    metric_relabel_configs:
      # Drop the user_id label from all metrics
      - action: labeldrop
        regex: 'user_id'
      # Drop metrics with query parameters in the path label
      - source_labels: [path]
        regex: '/orders\?.*'
        replacement: '/orders'
        target_label: path
      # Drop entire metrics that are not needed
      - source_labels: [__name__]
        regex: 'go_gc_.*'
        action: drop
```

### Cardinality in Loki

Loki's cardinality is in its **stream labels**, not in log line content. Each unique combination of label values is a stream. High-cardinality streams fragment the chunk store and reduce compression.

```
# Good: low-cardinality stream labels
{namespace="brewbase", app="orders-api", level="error"}

# Bad: pod name as stream label (restarts create new streams)
{namespace="brewbase", pod="orders-api-5d4b9c7f6-xkj2p"}

# Very bad: trace_id or request_id as stream label
{namespace="brewbase", trace_id="4bf92f3577b34da6"}  ← each request = new stream
```

The rule: high-cardinality data (trace_id, user_id, request_id) belongs in log line content (parseable with LogQL `| json`), not in stream labels.

### Trace sampling

A production system at 1,000 requests/second generates 86.4 million traces per day. Storing every trace at 10KB each: 864GB/day. This is unmanageable. Sampling solves this.

**Head-based sampling (decided at span creation):**

```python
# OTel SDK — head-based sampling
from opentelemetry.sdk.trace.sampling import TraceIdRatioBased

# Keep 10% of traces (decided at the first span of the trace)
sampler = TraceIdRatioBased(0.1)
```

Limitation: a sampled-out trace may still contain the error you need to investigate.

**Tail-based sampling (decided after the trace is complete):**

Tail-based sampling is done in the OTel Collector. It buffers spans in memory and makes the sampling decision after the full trace arrives.

```yaml
# OTel Collector tail_sampling processor
processors:
  tail_sampling:
    decision_wait: 10s          # wait 10s for all spans to arrive
    num_traces: 100000          # buffer up to 100k traces in memory
    expected_new_traces_per_sec: 1000
    policies:
      # Always keep error traces
      - name: error-traces
        type: status_code
        status_code: {status_codes: [ERROR]}
      # Always keep slow traces (>2s)
      - name: slow-traces
        type: latency
        latency: {threshold_ms: 2000}
      # Keep 5% of remaining traces
      - name: probabilistic
        type: probabilistic
        probabilistic: {sampling_percentage: 5}
```

**Composite policy:** The tail sampler evaluates policies in order. A trace is kept if ANY policy says "keep". The probabilistic policy at the end is the safety net for sampling everything else.

### Retention policy design

Different telemetry data has different operational value over time:

| Signal | Hot (full detail) | Warm (aggregated) | Cold (trend only) |
|---|---|---|---|
| Metrics | 2 weeks (raw 15s) | 3 months (5m Thanos downsampled) | 2 years (1h downsampled) |
| Logs — debug | 24 hours | — | — |
| Logs — info | 7 days | — | — |
| Logs — warn/error | 30 days | — | — |
| Logs — audit | 1 year | 3 years (compressed) | — |
| Traces — all | 3 days | — | — |
| Traces — errors/slow | 30 days | — | — |

Loki retention is configured per-tenant or globally:
```yaml
# loki.yml
limits_config:
  retention_period: 168h    # 7 days global default

# Per-stream overrides via label selector (Loki 3+)
# Requires ruler/compactor
```

## 5. Architecture and working principles

```mermaid
graph TD
    RAW["Raw telemetry\n(metrics/logs/traces)"]
    CARD["Cardinality control\n(label dropping, metric filtering)"]
    SAMPLE["Sampling\n(tail-based in OTel Collector)"]
    RETAIN["Retention policy\n(by signal type and severity)"]
    COST["Cost target\n(≤15% of infra spend)"]

    RAW --> CARD
    RAW --> SAMPLE
    CARD --> RETAIN
    SAMPLE --> RETAIN
    RETAIN --> COST
```

## 6. Real-world engineering examples

**The cardinality explosion from one developer:** A developer added a `request_id` label to a custom metric in the payments service. Each HTTP request got a unique UUID as a label. Within 6 hours, Prometheus had 40 million new active series (1,000 req/s × 6 × 3,600 = 21.6M unique IDs, plus old ones not yet expired). Prometheus OOMKilled. The fix was `labeldrop` in `metric_relabel_configs`. The incident response took 2 hours; the fix took 2 minutes. Lesson: add `prometheus_tsdb_head_series` to the operations dashboard and alert on `rate(prometheus_tsdb_head_series[5m]) > 100000`.

**Tail sampling that cut Tempo costs by 90%:** A fintech company storing 100% of traces spent $12,000/month on Tempo storage. They implemented tail-based sampling: keep all error traces (5% of traffic), keep all traces >500ms (8% of traffic), keep 2% of normal traces. Final sampling rate: ~12% overall. Tempo costs: $1,440/month. The observability team kept all the traces that mattered for incident investigation and eliminated 88% that were successful fast requests providing no additional insight.

## 7. Technical demonstration

```bash
# Find high-cardinality metrics in a running Prometheus
# (not executed — requires a running Prometheus)

# Via Prometheus UI: http://prometheus:9090/api/v1/label/__name__/values
# Returns all metric names

# Via PromQL — find series count by metric name
# topk(20, count by (__name__) ({__name__=~".+"}))

# Via Prometheus TSDB tool (offline analysis)
# prometheus-tsdb analyze --path /prometheus/data

# Thanos tools (if using Thanos)
# thanos tools bucket inspect --objstore.config-file=objstore.yml

# Check series growth (cardinality leak detector)
# rate(prometheus_tsdb_head_series[10m]) * 60 * 60
# "if this is > 10000/hr, something is adding labels dynamically"
```

```yaml
# OTel Collector with both head and tail sampling
# collector.yml excerpt
processors:
  probabilistic_sampler:
    hash_seed: 22
    sampling_percentage: 10.0

  tail_sampling:
    decision_wait: 10s
    policies:
      - name: errors-policy
        type: status_code
        status_code: {status_codes: [ERROR]}
      - name: slow-policy
        type: latency
        latency: {threshold_ms: 1000}
      - name: low-rate-policy
        type: probabilistic
        probabilistic: {sampling_percentage: 5}
```

## 8. Hands-on lab

**Lab C25-LAB20: Cardinality audit and sampling configuration**

1. In the Brewbase Prometheus instance, run the cardinality audit PromQL queries from section 7. Identify the top 5 highest-cardinality metrics. For each, explain WHY it has high cardinality (which label is the culprit).
2. Add a `metric_relabel_configs` stanza to the orders-api scrape config that: (a) drops the highest-cardinality label you identified, (b) drops all `go_gc_*` metrics, (c) drops any metric where `method` contains a full URL path (normalise to the route pattern).
3. Configure the OTel Collector to apply tail-based sampling: keep 100% of error traces, keep 100% of traces >1000ms, keep 5% of all other traces. Verify by sending test traces and checking the sampling ratio in the Collector's own metrics (`otelcol_processor_tail_sampling_sampling_decision_timer_latency`).
4. Write a one-page retention policy document for Brewbase: define the retention period for each signal type and severity, justify each decision based on operational use cases (e.g., "audit logs retained 1 year due to compliance requirement"), and calculate the estimated storage cost per month given the traffic volume.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Putting `request_id` or `trace_id` as a Prometheus label | Cardinality explosion; Prometheus OOMKilled | Use `labeldrop` immediately; store trace_id in log lines or trace attributes only |
| Setting `decision_wait` too low in tail sampling | Traces with slow spans arrive after the decision is made and are split into orphaned spans | Set `decision_wait` to at least 2× the p99 trace duration |
| Sampling only by rate without considering errors | 100% of errors are sampled out; impossible to investigate production errors | Always add an `errors-policy` as the first tail sampling policy |
| Applying head sampling before tail sampling in the pipeline | Tail sampler only sees 10% of traces; cannot reconstruct full traces for sampling decisions | Head sampling and tail sampling are mutually exclusive in most deployments; choose one |
| Setting all log retention to 30 days | 30-day retention for debug logs at 10,000 lines/second costs $200k/year in Loki storage | Tier by severity: debug=1 day, info=7 days, warn/error=30 days |

## 10. Best practices

1. **Alert on cardinality growth** — `rate(prometheus_tsdb_head_series[5m]) > 10000` in a 10-minute window is a cardinality leak; alert before Prometheus OOMKills.
2. **Never use request-scoped identifiers as Prometheus labels** — user_id, request_id, session_id, trace_id are always wrong as Prometheus labels; they belong in log lines or trace attributes.
3. **Implement tail-based sampling, not head-based sampling** — head sampling discards traces before you know if they're interesting; tail sampling keeps error and slow traces at 100% while sampling normal traffic.
4. **Tier log retention by severity** — debug logs at 1 day save 30× on Loki storage compared to 30-day retention; audit logs must be retained for compliance (typically 1–3 years).
5. **Downsampling is free accuracy preservation** — Thanos/Mimir downsampling does not lose trend data, only short-term resolution; always configure downsampling for data older than 2 weeks.

## 11. Knowledge check

1. Why is `user_id` a dangerous Prometheus metric label?

   a) Prometheus cannot store string values; only numbers are valid label values
   b) Each unique user_id value creates a new active time series in Prometheus; a system with 1 million users would create 1 million series for every metric that uses `user_id` as a label; each series requires approximately 300 bytes of head block memory, so 1 million users × 1 metric = 300MB just for that one metric; Prometheus is designed for low-cardinality labels (a few dozen unique values) not identifier-cardinality (millions of values); instead, store user_id in log line JSON fields or trace span attributes where it can be searched without affecting metric cardinality
   c) user_id values change every 24 hours due to Prometheus TSDB compaction
   d) Prometheus labels cannot contain underscores

2. Tail-based sampling in the OTel Collector differs from head-based sampling in the SDK in that:

   a) Tail-based sampling is performed before the first span is created; head-based sampling happens after
   b) Tail-based sampling makes the keep/drop decision after all spans of a trace have arrived at the Collector, allowing it to inspect the complete trace — including whether any span has an error status or exceeded a latency threshold — before deciding whether to keep the trace; head-based sampling (at the SDK) must decide at the moment the root span is created, before any spans have finished, so it cannot know whether the trace will contain errors; tail sampling guarantees 100% error trace capture while head sampling blindly discards a fixed percentage, potentially losing important error traces
   c) Tail-based sampling only works for logs; head-based sampling only works for traces
   d) Tail-based sampling requires a separate database; head-based sampling is in-memory only

3. The PromQL query to find the highest-cardinality metrics in a Prometheus instance is:

   a) `max(prometheus_tsdb_head_series) by (job)`
   b) `topk(20, count by (__name__) ({__name__=~".+"}))` — this counts the number of active time series for each metric name by grouping all series by their `__name__` label and counting them; `topk(20, ...)` returns the 20 metrics with the most series; this is the first step in a cardinality audit because it identifies which metrics are consuming the most memory; from there you can drill into a specific metric to find which label dimension is causing the high cardinality: `count by (label_name) (high_cardinality_metric_name)`
   c) `rate(prometheus_tsdb_head_series[5m])`
   d) `prometheus_tsdb_compaction_chunk_size_bytes`

4. Debug-level logs should have a shorter retention than error-level logs because:

   a) Prometheus cannot ingest debug-level metrics
   b) Debug logs are extremely high volume (can be 100× more lines per second than error logs), contain information useful only for immediate troubleshooting (not historical analysis), and have no compliance requirement; retaining them for 30 days at the same rate as error logs would multiply storage costs by 100× for data that provides no value after the first day or two; the operational use case for debug logs is live troubleshooting, not long-term analysis; error and warn logs have both short-term troubleshooting value and long-term incident pattern analysis value, justifying longer retention
   c) Loki cannot parse debug-level logs; they must be dropped
   d) Debug logs are automatically deduplicated by Loki

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a "cardinality watchdog" Prometheus alert rule set: (a) alert on `prometheus_tsdb_head_series > 50000000` (Prometheus at risk of OOM); (b) alert on `rate(prometheus_tsdb_head_series[10m]) * 3600 > 500000` (new series being added at >500k/hour — likely a cardinality leak); (c) alert on `prometheus_tsdb_head_chunks > prometheus_tsdb_head_series * 10` (chunks per series ratio abnormally high, suggesting a scrape configuration issue). Write these as a PrometheusRule CRD for the kube-prometheus-stack.
2. Design and document a sampling strategy for Brewbase that handles 1,000 requests/second: define the sampling percentages for each policy (errors, slow traces, synthetic/health check traffic, and normal traffic), estimate the final trace volume per day, estimate the Tempo storage cost at $0.023/GB-month, and justify each percentage based on operational needs.
3. Research OpenTelemetry's `spanmetrics` connector. How does it generate RED metrics (request rate, error rate, duration histogram) from traces, and how does this change the tradeoff between sampling traces aggressively and maintaining accurate RED metrics? Can you sample traces at 5% and still have accurate p99 latency metrics from spans?

## 13. Lesson summary

Cardinality is the number of unique label combinations in Prometheus; each combination is one active time series consuming ~300 bytes in the head block. The cardinality killers are request-scoped identifiers (user_id, trace_id, request_id) added as metric labels. Use `topk(20, count by (__name__) ({__name__=~".+"}))` to find the worst offenders, then fix them with `metric_relabel_configs` `labeldrop`. Trace sampling solves the volume problem for traces: tail-based sampling in the OTel Collector always keeps error and slow traces (100%) while sampling normal traffic at 5–10%. Retention tiers (debug=1 day, info=7 days, error=30 days, audit=1 year) reduce log storage costs by 30× compared to uniform retention. Together, these practices keep observability costs under 15% of infrastructure spend.

## 14. Further learning

- [Prometheus cardinality best practices](https://prometheus.io/docs/practices/naming/#labels)
- [OTel Collector tail sampling processor](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/processor/tailsamplingprocessor)
- [Grafana Loki label design guide](https://grafana.com/docs/loki/latest/get-started/labels/)
- [Thanos Compactor downsampling](https://thanos.io/tip/components/compact.md/)

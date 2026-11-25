---
id: C25-L02
title: "Telemetry data models and an instrumentation plan"
course: C25
module: C25-M1
lesson_number: 2
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 90
---

## 1. Lesson introduction

Telemetry is only useful if the data it produces is consistent, well-named, and covers the right questions. This lesson examines the data models for metrics (Prometheus exposition format), logs (structured JSON events), traces (OpenTelemetry spans), and profiles (Pyroscope pprof). It then walks through producing a written instrumentation plan for Brewbase — deciding which metrics, log fields, trace attributes, and profile targets to instrument before writing a single line of client code.

## 2. Prerequisites

- C25-L01: Observability fundamentals and telemetry signals

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the Prometheus text exposition format: metric types, metadata lines, label sets, and sample values
2. Write a structured log schema with the minimum required fields for a web service request
3. Describe the OpenTelemetry span data model: trace ID, span ID, parent span ID, attributes, events, and status
4. Produce an instrumentation plan for a service specifying metrics, log schema, and trace attributes before instrumentation begins

## 4. Conceptual explanation

### Prometheus text exposition format

Prometheus scrapes a `/metrics` HTTP endpoint that returns plain text. Each metric has:

```
# HELP <metric_name> <description>
# TYPE <metric_name> <counter|gauge|histogram|summary>
<metric_name>{<labels>} <value> [<timestamp_ms>]
```

**Counter:** Monotonically increasing value. Only resets on process restart. Use for totals (requests, errors, bytes sent). Never directly query a counter — always use `rate()` or `increase()`.

**Gauge:** Value that can go up and down. Use for current state (memory used, active connections, queue depth).

**Histogram:** Samples observations and counts them in configurable buckets. Exposes `_bucket`, `_sum`, and `_count` series. Use for latencies and sizes. Allows calculation of arbitrary quantiles with `histogram_quantile()`.

**Summary:** Also samples observations but calculates quantiles client-side. Quantiles are pre-computed and cannot be aggregated across instances. Avoid new summaries; use histograms instead.

```
# HELP orders_api_http_request_duration_seconds HTTP request latency
# TYPE orders_api_http_request_duration_seconds histogram
orders_api_http_request_duration_seconds_bucket{method="POST",status="200",endpoint="/orders",le="0.005"} 10
orders_api_http_request_duration_seconds_bucket{method="POST",status="200",endpoint="/orders",le="0.01"} 24
orders_api_http_request_duration_seconds_bucket{method="POST",status="200",endpoint="/orders",le="0.025"} 50
orders_api_http_request_duration_seconds_bucket{method="POST",status="200",endpoint="/orders",le="+Inf"} 54
orders_api_http_request_duration_seconds_sum{method="POST",status="200",endpoint="/orders"} 1.312
orders_api_http_request_duration_seconds_count{method="POST",status="200",endpoint="/orders"} 54
```

**Naming convention:** `<namespace>_<subsystem>_<name>_<unit>_total/created`. All lowercase. Units in the name (`_seconds`, `_bytes`, `_total`). Avoid abbreviations.

### Structured log schema

Logs should be structured JSON emitted to stdout/stderr. Every log line must carry a minimum set of fields to be useful:

| Field | Type | Required | Example |
|---|---|---|---|
| `timestamp` | ISO 8601 | Yes | `2026-11-24T14:32:00.123Z` |
| `level` | string | Yes | `info`, `warn`, `error` |
| `service` | string | Yes | `orders-api` |
| `trace_id` | string | If tracing enabled | `3e1d4c5a...` |
| `span_id` | string | If tracing enabled | `9f2a1b3d...` |
| `message` | string | Yes | `order created` |
| Event-specific fields | varies | Yes | `order_id`, `user_id`, `duration_ms` |

```json
{
  "timestamp": "2026-11-24T14:32:00.123Z",
  "level": "info",
  "service": "orders-api",
  "trace_id": "3e1d4c5a8b7f2c1d4e5a6b7c8d9e0f1a",
  "span_id": "9f2a1b3d4c5e6f70",
  "message": "order created",
  "order_id": "ORD-20261124-0042",
  "user_id": "usr-9981",
  "total_items": 3,
  "duration_ms": 142
}
```

**What not to put in logs:** Passwords, tokens, payment card data, raw SQL with user data. Redact before logging. PII policy should be defined in the instrumentation plan.

### OpenTelemetry span data model

A **trace** is a directed acyclic graph of **spans**. Each span represents a unit of work. The W3C Trace Context standard defines the propagation headers.

| Field | Description |
|---|---|
| `trace_id` | 128-bit random ID; same for all spans in a trace |
| `span_id` | 64-bit random ID; unique per span |
| `parent_span_id` | Span ID of the caller; absent on the root span |
| `name` | Human-readable description: `GET /orders`, `db.query` |
| `kind` | `SERVER`, `CLIENT`, `PRODUCER`, `CONSUMER`, `INTERNAL` |
| `start_time` | Nanosecond-precision timestamp |
| `end_time` | Nanosecond-precision timestamp |
| `status` | `OK`, `ERROR`, `UNSET` |
| `attributes` | Key-value pairs (semantic conventions) |
| `events` | Time-stamped annotations on the span |
| `links` | References to other spans (async workflows) |

OpenTelemetry Semantic Conventions standardise attribute names:
- `http.method`, `http.status_code`, `http.url`
- `db.system`, `db.statement`, `db.name`
- `messaging.system`, `messaging.destination`

### Profile data model (pprof)

Profiling data uses the pprof binary format. Each profile sample captures:
- Call stack (frames)
- Sample value (CPU nanoseconds, allocated bytes, goroutines blocked)
- Labels (service, endpoint, version)

Pyroscope ingests pprof profiles, attaches labels, and stores them in a queryable time series store. For this course, profiles are used in L21 to close investigations started in metrics and traces.

### Writing an instrumentation plan

Before adding any client code, write a document that specifies:

1. **Services in scope** — name, language, framework
2. **Metrics** — name, type, labels, what it measures, the RED/USE question it answers
3. **Log schema** — fields, types, PII handling, log levels for each event
4. **Trace attributes** — span names, semantic convention attributes, sampling rate
5. **Alert candidates** — which metrics will drive alerts (covered in L06)
6. **Cardinality budget** — maximum expected series per metric, total estimated series

## 5. Architecture and working principles

```mermaid
graph LR
    SRC["Service source code\n(instrumentation)"]
    TEXT["Prometheus text format\n(/metrics endpoint)"]
    JSON["Structured JSON logs\n(stdout → Alloy → Loki)"]
    OTLP["OTLP trace data\n(gRPC/HTTP → Collector → Tempo)"]

    SRC -->|"client library\ncalls"| TEXT
    SRC -->|"structured logger"| JSON
    SRC -->|"OTel SDK"| OTLP

    style SRC fill:#1565c0,color:#fff
    style TEXT fill:#e65100,color:#fff
    style JSON fill:#1b5e20,color:#fff
    style OTLP fill:#4a148c,color:#fff
```

## 6. Real-world engineering examples

**The inconsistent label story:** Two teams independently added `http_requests_total` counters to their services. Team A used `{status_code="200"}` while Team B used `{http_status="2xx"}`. Writing a Grafana panel that summed all services' error rates required a custom PromQL expression with `or` and two differently-shaped queries. When a third team joined, they asked which label to use; there was no written standard. Fix: publish an instrumentation plan with a label convention table before the first line of client code is written.

**The trace that correlated to the log:** A slow order trace showed 2.9 seconds in the inventory service. The engineer searched Loki for logs with the same `trace_id`. The structured log entry showed `"message": "cache miss, fetching from supplier API"`, `"duration_ms": 2890`. Without the `trace_id` field in the log, correlating the trace to the specific log line would have required guessing based on timestamp — imprecise on a system with 1,000 requests per second.

## 7. Technical demonstration

```bash
# Read the raw Prometheus text format from orders-api
curl -s http://localhost:8080/metrics

# Count the number of distinct metric families
curl -s http://localhost:8080/metrics | grep "^# TYPE" | wc -l

# Show histogram buckets for the request duration metric
curl -s http://localhost:8080/metrics \
  | grep "orders_api_http_request_duration_seconds_bucket"

# Show a structured log line from orders-api
docker logs brewbase_orders-api_1 --since 1m 2>&1 \
  | head -1 | python3 -m json.tool

# Confirm trace_id field is present in logs
docker logs brewbase_orders-api_1 --since 1m 2>&1 \
  | python3 -c "import sys,json; [print(json.loads(l).get('trace_id','MISSING')) for l in sys.stdin]" \
  | sort -u | head -5

# Show the OpenTelemetry HTTP propagation header on a request
curl -v -H "traceparent: 00-3e1d4c5a8b7f2c1d4e5a6b7c8d9e0f1a-9f2a1b3d4c5e6f70-01" \
  http://localhost:8080/api/orders 2>&1 | grep traceparent
```

## 8. Hands-on lab

**Lab C25-LAB02: Write the Brewbase instrumentation plan**

Write a Markdown instrumentation plan document for Brewbase orders-api covering:
1. Metrics table: name, type, labels, unit, RED/USE mapping (minimum 6 metrics)
2. Log schema: JSON field table with types, required/optional, PII handling note
3. Trace attribute list: span names for HTTP handler, DB call, queue publish; semantic convention attributes for each
4. Cardinality estimate: calculate total expected series from the metrics table (label value counts × number of metrics)

**Success criteria:**
- Metrics table has correct Prometheus naming conventions (`_seconds`, `_bytes`, `_total`, lowercase)
- Cardinality estimate is documented with calculation shown
- PII fields (user_id, email) are noted as requiring hashing or redaction before logging
- Trace attribute list uses OTel semantic convention names (`http.method`, `db.system`, etc.)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using summary instead of histogram | Cannot aggregate quantiles across service instances | Use histogram; delete and redefine as histogram if already deployed (requires metric rename) |
| Putting request IDs in metric labels | Cardinality explosion | Never put unbounded values in labels; put them in log fields or trace attributes |
| Missing `trace_id` in structured logs | Cannot correlate traces to logs | Add `trace_id` and `span_id` injection to the structured logger |
| Inconsistent label names across services (`status` vs `status_code`) | Painful cross-service PromQL | Publish and enforce a label convention table in the instrumentation plan before coding |
| Using unstructured log messages | Cannot filter logs in Loki by field | Use a structured logger (Python `structlog`, Go `zap`, Java `logback-json`) from day one |

## 10. Best practices

1. **Write the instrumentation plan before writing client code** — changing metric label sets after deployment loses historical data and breaks dashboards and alerts.
2. **Use histograms, not summaries** — histograms aggregate across replicas; summaries do not.
3. **Follow Prometheus naming conventions** — `_seconds`, `_bytes`, `_total`, lowercase, underscores; descriptive names like `orders_api_http_request_duration_seconds`, not `latency`.
4. **Inject `trace_id` into every structured log line** — this enables correlation between a slow trace and the specific log event that explains it.
5. **Use OpenTelemetry Semantic Conventions** — standard attribute names (`http.method`, `db.system`) work out-of-the-box with Grafana dashboards and Jaeger.

## 11. Knowledge check

1. A Prometheus histogram exposes which set of series?

   a) `_p50`, `_p95`, `_p99`
   b) `_bucket`, `_sum`, and `_count` — `_bucket` series each have an `le` (less-than-or-equal) label representing the upper bound of that bucket; `_sum` is the total of all observed values; `_count` is the total number of observations; together these allow `histogram_quantile(0.99, rate(metric_bucket[5m]))` to calculate any quantile from the raw data, and they can be summed across replicas before quantile calculation
   c) `_min`, `_max`, `_avg`
   d) `_total` and `_rate`

2. Why should a Prometheus metric label never contain a user ID?

   a) Prometheus does not support string label values
   b) User IDs are potentially unbounded — a system with one million users would create one million label value combinations; each unique label combination creates a separate time series stored in memory in Prometheus; a large enough set of unique label values causes Prometheus to exhaust memory and crash; this is a cardinality bomb; user IDs belong in structured log fields or trace attributes where they add context without driving storage cost
   c) User IDs are PII and cannot appear in any telemetry
   d) Label values are limited to 64 characters

3. The W3C `traceparent` header format `00-TRACEID-SPANID-FLAGS` is used to:

   a) Authenticate the HTTP request to the downstream service
   b) Propagate trace context between services — when orders-api calls inventory-api over HTTP, it injects the `traceparent` header carrying the current `trace_id` and `span_id`; inventory-api reads the header, creates a new child span with `parent_span_id` set to the upstream `span_id`, and all spans from the full call chain share the same `trace_id`; this is what makes a distributed trace a single graph across services rather than isolated per-service spans
   c) Set the sampling rate for downstream services
   d) Identify the service name in the trace backend

4. What distinguishes a structured log from an unstructured log?

   a) Structured logs are written to a file; unstructured logs are written to stdout
   b) A structured log emits a machine-parseable record (typically JSON) for each event, with consistent, queryable fields such as `level`, `service`, `trace_id`, `message`, and event-specific fields; Loki can filter and aggregate structured logs using LogQL field filters (`| json | duration_ms > 500`); an unstructured log is a plain text string that requires regex parsing; regex parsing is brittle and expensive; structured logging from day one avoids retrofitting when log volume grows
   c) Structured logs are more expensive to store than unstructured logs
   d) Structured logs are only available in Go and Java

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the Prometheus naming conventions, write metric definitions for a PostgreSQL connection pool exporter: pool size (gauge), active connections (gauge), idle connections (gauge), total queries (counter), total query duration in seconds (histogram), total query errors (counter). Name each metric correctly with `postgres_pool_` namespace, appropriate units, and label sets.
2. Take any application you have access to (Brewbase, a personal project, or a public open-source service with a `/metrics` endpoint). Fetch its `/metrics` endpoint, pick one histogram metric, and calculate the p99 latency for the last 5 minutes using the histogram formula: `histogram_quantile(0.99, rate(metric_bucket[5m]))`. Document which bucket boundaries you would choose if designing this metric from scratch.
3. Read the OpenTelemetry Semantic Conventions for HTTP (trace/semantic-conventions). List five required and five recommended attributes for an HTTP server span. For each attribute, write an example value as it would appear from Brewbase's orders-api handling `POST /api/orders`.

## 13. Lesson summary

The Prometheus text format defines four metric types: counter (monotonically increasing), gauge (current state), histogram (distributional observations with configurable buckets), and summary (pre-computed quantiles — avoid). Structured JSON logs with consistent fields (`timestamp`, `level`, `service`, `trace_id`, `span_id`) enable correlation and filtering. OpenTelemetry spans carry trace ID, span ID, parent span ID, attributes, events, and status. The instrumentation plan — written before any client code — specifies metrics, log schema, trace attributes, cardinality estimates, and PII handling, making later changes much less costly.

## 14. Further learning

- [Prometheus exposition formats](https://prometheus.io/docs/instrumenting/exposition_formats/)
- [OpenTelemetry Semantic Conventions — HTTP](https://opentelemetry.io/docs/specs/semconv/http/http-spans/)
- [W3C Trace Context specification](https://www.w3.org/TR/trace-context/)
- [Google pprof format](https://github.com/google/pprof/blob/main/proto/profile.proto)

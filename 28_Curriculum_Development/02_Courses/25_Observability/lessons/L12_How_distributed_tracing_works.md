---
id: C25-L12
title: "How distributed tracing works"
course: C25
module: C25-M5
lesson_number: 12
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

A distributed trace follows a single request across every service, database call, queue message, and external API it touches. This lesson explains the data model — traces, spans, context propagation — from first principles, works through a Brewbase order trace manually to show what information a trace provides, and introduces sampling strategies and the cost trade-offs that drive them.

## 2. Prerequisites

- C25-L02: Telemetry data models
- C15-L01: Containers and microservices basics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define trace, span, trace context, and trace propagation, and explain how they relate
2. Describe the W3C Trace Context standard (traceparent header format and its four fields)
3. Explain head-based, tail-based, and probabilistic sampling and their trade-offs
4. Trace a Brewbase order request manually through three services and identify which span is slow
5. Describe the difference between automatic (auto-instrumentation) and manual instrumentation

## 4. Conceptual explanation

### From a single request to a distributed trace

A user places an order. The browser sends `POST /api/orders` to the gateway. The gateway calls orders-api. Orders-api queries PostgreSQL for inventory, publishes a message to the queue, and calls inventory-api to reserve items. The queue worker processes the message.

Without tracing, to find the slow component, an operator must:
1. Check logs on gateway (what was the response time?)
2. Check logs on orders-api (what was the response time for each sub-call?)
3. Check logs on inventory-api
4. Check PostgreSQL slow query log
5. Check queue metrics
6. Correlate all of these by timestamp on a system handling 1,000 req/s

With tracing:
1. Find the slow trace (p99 outlier) by trace ID
2. Open the flame graph — 2.9 of 3.0 seconds is in a single PostgreSQL query span on orders-api
3. Done in 2 minutes

### The trace data model

**Trace:** A tree of spans representing the full call chain for one request. Identified by a 128-bit `trace_id`.

**Span:** A unit of work. Has:
- `trace_id` (128-bit, shared across all spans in the trace)
- `span_id` (64-bit, unique per span)
- `parent_span_id` (64-bit, absent on the root span)
- `name` (human-readable: `GET /api/orders`, `db.query`, `publish message`)
- `kind` (SERVER, CLIENT, PRODUCER, CONSUMER, INTERNAL)
- `start_time` (nanosecond precision)
- `end_time` (nanosecond precision)
- `status` (OK, ERROR, UNSET)
- `attributes` (key-value pairs, semantic conventions)
- `events` (time-stamped annotations: "cache miss", "retry attempt 2")
- `links` (references to other traces — for async workflows)

**Span duration** = `end_time - start_time`

**Critical path** = the sequence of spans that determines the total trace duration (the longest chain of spans from root to leaf).

### W3C Trace Context — the traceparent header

The W3C Trace Context standard (RFC 7230 compliant) defines the `traceparent` HTTP header:

```
traceparent: 00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01
              ^^ ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ ^^^^^^^^^^^^^^^^ ^^
              v  trace_id (32 hex = 128 bits)     span_id (16 hex) flags
              version (always 00)                                   01=sampled
```

When orders-api calls inventory-api, it injects the `traceparent` header carrying the current trace ID and its own span ID (which becomes the parent of inventory-api's child span). inventory-api creates a new child span with `parent_span_id` set to orders-api's span ID.

The `tracestate` header carries vendor-specific context (e.g., `tracestate: b3=...` for Zipkin compatibility).

### Span relationships

```
Root span: gateway — GET /orders [0ms → 3000ms]
  └─ Child span: orders-api — POST /api/orders [5ms → 2995ms]
       ├─ Child span: db.query SELECT inventory [10ms → 2890ms]  ← SLOW
       ├─ Child span: inventory-api — POST /reserve [2900ms → 2940ms]
       └─ Child span: queue.publish [2950ms → 2960ms]
```

The flame graph makes the slow PostgreSQL query immediately visible.

### Sampling

A production system handling 1,000 req/s cannot store a full trace for every request — that would be ~1,000 × (5 spans × 500 bytes) = 2.5 MB/s of trace data. Sampling reduces the volume.

**Head-based probabilistic sampling:** The root service decides to sample or not sample at the start of the request. A 1% sample rate means 10 req/s produce traces. Fast; predictable cost. Problem: you will not capture a 1-in-10,000 P99 outlier.

**Tail-based sampling:** Collect all spans to a collector, hold them in memory, and decide to keep only spans from traces that meet criteria (e.g., error=true, duration > 2s). More expensive (requires buffering); ensures error traces are always captured.

**Always-on sampling (rate 100%):** Sample everything. Only practical at low traffic or for specific services. Useful for debugging.

**Adaptive sampling:** Automatically adjust sample rate based on traffic volume to keep storage cost below a budget. Used in production observability platforms.

### Auto-instrumentation vs manual instrumentation

**Auto-instrumentation (agent-based):** A Java agent, Python import hook, or eBPF probe instruments all HTTP calls, database queries, and framework operations automatically — without changing application code. Covers common frameworks and libraries. Fast to deploy; covers the most common spans.

**Manual instrumentation (SDK):** The developer adds SDK calls to create custom spans with custom attributes. More work but enables business-level spans: "process order", "validate payment", "check inventory quota".

The recommended approach: use auto-instrumentation for infrastructure spans (HTTP, DB, queue) and add manual spans for business-critical operations.

### Span semantic conventions

OpenTelemetry defines standard attribute names:

| Category | Attribute | Example |
|---|---|---|
| HTTP server | `http.method` | `POST` |
| HTTP server | `http.status_code` | `200` |
| HTTP server | `http.route` | `/api/orders/{order_id}` |
| DB | `db.system` | `postgresql` |
| DB | `db.statement` | `SELECT * FROM inventory WHERE ...` |
| Messaging | `messaging.system` | `rabbitmq` |
| Messaging | `messaging.destination` | `orders.created` |

Using standard attribute names means OpenSearch/Tempo queries work without custom configuration.

## 5. Architecture and working principles

```mermaid
graph TD
    BROWSER["Browser\n(root trace context)"]
    GW["gateway\nspan: GET /orders\ntraceparent propagated"]
    ORDERS["orders-api\nspan: POST /api/orders\nchild of gateway span"]
    DB["PostgreSQL\nspan: db.query SELECT\nchild of orders-api span"]
    INV["inventory-api\nspan: POST /reserve\nchild of orders-api span"]
    QUEUE["queue\nspan: publish message\nchild of orders-api span"]

    BROWSER --> GW
    GW --> ORDERS
    ORDERS --> DB
    ORDERS --> INV
    ORDERS --> QUEUE

    style BROWSER fill:#1565c0,color:#fff
    style DB fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The payment that was slow for 5% of users:** A payment service had p99 latency of 8 seconds but p50 of 200ms. Logs showed errors but not which users were affected. Traces with tail-based sampling configured to always capture traces with duration > 1s revealed that slow traces always had a child span `fraud_check` with duration > 7s. The fraud check API was rate-limiting 5% of requests. Without the slow-trace sampling strategy, the team would have needed to reproduce the slowness — difficult since it only affected 5% of users.

**The async trace across services:** A worker processed orders from a queue. The queue message was published by orders-api 10 seconds before the worker picked it up. Without a trace context in the queue message payload (the `traceparent` as a message header), the trace was split in two: one trace for the HTTP request (orders-api to queue publish) and one trace for the queue consumer (worker). By adding `traceparent` as a message header when publishing and reading it when consuming, both sides became child spans of the same trace — showing the full end-to-end order processing time including the queue wait time.

## 7. Technical demonstration

```bash
# Without tracing: manual investigation of a slow order
time curl -s -o /dev/null http://localhost:8080/api/orders   # gateway
# → 3.012s

# Check orders-api log for that request (guessing by timestamp)
docker logs brewbase_orders-api_1 --since 10s 2>&1 \
  | grep "POST /api/orders" | tail -1

# Check inventory-api log
docker logs brewbase_inventory-api_1 --since 10s 2>&1 \
  | grep "GET /api/inventory" | tail -1

# No trace_id correlation — which inventory call matches which order request?
# On a system with 1000 req/s: impossible to correlate by timestamp alone

# With tracing: inject a trace context manually to test
curl -v \
  -H "traceparent: 00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01" \
  http://localhost:8080/api/orders 2>&1 | grep -E "traceparent|< HTTP"

# The gateway propagates traceparent downstream
# If orders-api is instrumented, it will log the trace_id:
docker logs brewbase_orders-api_1 --since 5s 2>&1 \
  | python3 -c "import sys,json; [print(l.get('trace_id','?'), l.get('message','')) \
    for l in [json.loads(x) for x in sys.stdin if x.strip()]]" 2>/dev/null

# Manually construct the span data model for a Brewbase order
# This shows what an instrumented order trace looks like
python3 - << 'EOF'
import json, time
trace_id = "4bf92f3577b34da6a3ce929d0e0e4736"
spans = [
    {"trace_id": trace_id, "span_id": "00f067aa0ba902b7", "parent_span_id": None,
     "name": "GET /api/orders", "kind": "SERVER",
     "start_time_ms": 0, "end_time_ms": 3010, "status": "OK",
     "service": "gateway"},
    {"trace_id": trace_id, "span_id": "a3ce929d0e0e4736", "parent_span_id": "00f067aa0ba902b7",
     "name": "POST /api/orders", "kind": "SERVER",
     "start_time_ms": 5, "end_time_ms": 3005, "status": "OK",
     "service": "orders-api"},
    {"trace_id": trace_id, "span_id": "b34da6a3ce929d0e", "parent_span_id": "a3ce929d0e0e4736",
     "name": "db.query", "kind": "CLIENT",
     "start_time_ms": 10, "end_time_ms": 2890, "status": "OK",
     "service": "orders-api", "db.statement": "SELECT * FROM inventory WHERE ..."},
    {"trace_id": trace_id, "span_id": "c929d0e0e4736a3c", "parent_span_id": "a3ce929d0e0e4736",
     "name": "POST /api/reserve", "kind": "CLIENT",
     "start_time_ms": 2900, "end_time_ms": 2940, "status": "OK",
     "service": "orders-api"},
    {"trace_id": trace_id, "span_id": "d0e0e4736a3ce929", "parent_span_id": "a3ce929d0e0e4736",
     "name": "queue.publish", "kind": "PRODUCER",
     "start_time_ms": 2950, "end_time_ms": 2960, "status": "OK",
     "service": "orders-api"},
]
for span in spans:
    duration = span["end_time_ms"] - span["start_time_ms"]
    indent = "  " if span["parent_span_id"] else ""
    print(f"{indent}[{span['service']}] {span['name']}: {duration}ms")
EOF
```

## 8. Hands-on lab

**Lab C25-LAB12: Reconstruct a trace manually from logs**

1. Send 10 requests to the Brewbase gateway and collect the structured JSON logs from all services (orders-api, inventory-api, worker) for those requests.
2. Identify a slow request (> 1s total) from the gateway logs. Find its `trace_id`.
3. Using only log data (not a trace backend), reconstruct the span tree for that request: which service handled it, which sub-calls were made, and which was slowest. Use `trace_id` to correlate log lines across services.
4. Draw the span tree as an ASCII diagram, labelling each span with service name, operation, start offset, and duration.
5. Identify two questions about the slow request that the logs alone cannot answer, and explain which telemetry signal (trace, metric, or profile) would answer each.

**Success criteria:**
- Span tree diagram is correctly drawn with correct parent-child relationships
- Slowest span is correctly identified
- Two unanswerable-from-logs questions are specific and accurate

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Sampling at 0.1% (too low) | Never captures outlier traces (slow, error) | Use tail-based sampling that always captures errors and traces > 2s; probabilistic only for normal traffic |
| Not propagating trace context in queue messages | Async traces split into two disconnected traces | Add `traceparent` as a message header when publishing; read it when consuming |
| Not using semantic convention attribute names | Custom attributes not recognised by Tempo/Jaeger; dashboard panels break | Always use `http.method`, `db.system`, etc. from the OTel semantic conventions spec |
| Sampling 100% in production without a budget plan | Trace storage fills; costs explode | Calculate trace storage at current traffic before enabling; use adaptive sampling |
| Auto-instrumentation only, no manual spans | Business operations (validate order, reserve inventory) are not visible | Add manual spans for critical business operations after auto-instrumentation is in place |

## 10. Best practices

1. **Start with auto-instrumentation** — the OpenTelemetry Java agent, Python `opentelemetry-auto-instrumentation`, or zero-code instrumentation covers HTTP, DB, and messaging in one flag; add manual spans after.
2. **Use tail-based sampling for errors** — always capture traces where any span has `status=ERROR` or total duration > threshold; probabilistic sampling misses rare-but-important failures.
3. **Include `traceparent` in queue message headers** — async workflows must carry trace context in message metadata to build end-to-end traces across queue boundaries.
4. **Follow semantic convention attribute names** — standard attribute names work with Tempo's service graph, Jaeger's search, and auto-generated dashboards.
5. **Set a trace storage budget** — with 1,000 req/s and 1% sample rate, 10 traces/s × 5 spans × 500 bytes = 25 KB/s = ~2 GB/day; plan retention accordingly.

## 11. Knowledge check

1. The `traceparent: 00-TRACEID-SPANID-01` header carries:

   a) The service name and deployment environment
   b) The W3C Trace Context propagation header with four fields — a version byte (always `00`), the 128-bit trace ID (all spans in a trace share this), the 64-bit parent span ID (the calling service's current span), and flags (bit 0 set means this trace is sampled); when orders-api calls inventory-api, it injects the `traceparent` with its own span ID; inventory-api creates a child span with `parent_span_id` set to orders-api's span ID; this is what causes both spans to appear as a connected graph in the trace flame graph
   c) Authentication credentials for the downstream service
   d) The sampling rate configuration for all downstream services

2. Tail-based sampling is preferred over head-based sampling for capturing errors because:

   a) Tail-based sampling is cheaper to implement
   b) Head-based sampling makes the sample/don't-sample decision at the start of the request before any spans are created, based solely on a probability (e.g., 1%); if an error occurs in this request, it has only a 1% chance of being captured; tail-based sampling collects all spans to a buffer, holds them until the trace is complete, and then decides: keep traces with errors, slow traces (duration > 2s), or others; this ensures that all error traces and all slow traces are captured regardless of the sampling rate for normal traffic
   c) Tail-based sampling does not require trace context propagation
   d) Head-based sampling requires sampling decisions at every service independently

3. A span with `kind=CLIENT` represents:

   a) A span created by the client browser
   b) The calling side of a synchronous RPC or HTTP call — when orders-api calls inventory-api, orders-api creates a `CLIENT` span covering the duration of the outbound call (from the moment the HTTP request leaves orders-api until the response arrives); inventory-api creates a `SERVER` span covering the time it takes to process the request; together, the CLIENT span duration includes the SERVER span duration plus network latency; the difference between CLIENT and SERVER duration is the network round-trip time
   c) A span that calls a client-side caching layer
   d) A span created by the monitoring system, not the application

4. Auto-instrumentation covers:

   a) All spans including business logic and custom application operations
   b) Infrastructure-level spans: outbound HTTP calls, database queries (with SQL statement), queue produce/consume operations, and gRPC calls — these are instrumented by the OTel SDK agent by patching the HTTP client, JDBC driver, messaging library, etc., without code changes; business-level spans ("validate payment", "check inventory", "process order") require manual instrumentation using the OTel SDK's `tracer.startSpan()` and `span.end()` calls; both levels are complementary
   c) Only HTTP server spans; database spans require manual instrumentation
   d) Only services written in Java and Python

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the Brewbase trace you reconstructed in the lab, calculate: (a) the fraction of total trace duration spent in each span, (b) the queue wait time (time between queue.publish span end and worker span start), and (c) the fraction of total latency attributable to database operations. If you were given 1 week to reduce p99 latency by 50%, which span would you optimise first and why?
2. Research the OpenTelemetry specification for span events. When should a developer add a span event versus creating a child span? Write three examples of span events that would be appropriate for Brewbase: one for a cache miss during an order lookup, one for a retry attempt on a failing inventory call, and one for a DLQ (dead letter queue) message write.
3. Explain the trade-off between sampling rate and trace storage cost for three different traffic levels: 10 req/s, 1,000 req/s, and 10,000 req/s. Assuming each trace contains 5 spans at 500 bytes each, calculate the daily storage cost (GB/day) for sampling rates of 100%, 10%, 1%, and 0.1% at each traffic level. At what traffic level does 100% sampling become impractical (assume a 100 GB/day storage budget)?

## 13. Lesson summary

A distributed trace is a tree of spans, each representing a unit of work identified by a shared `trace_id` and linked by `parent_span_id`. The W3C `traceparent` header propagates trace context between services over HTTP; queue messages need `traceparent` as a message header for async trace continuity. Head-based sampling decides at the start of a request; tail-based sampling decides at the end and can preferentially capture errors and slow traces. Auto-instrumentation covers HTTP, DB, and messaging; manual spans add business-level context. Semantic convention attribute names enable interoperability between trace backends.

## 14. Further learning

- [W3C Trace Context specification](https://www.w3.org/TR/trace-context/)
- [OpenTelemetry specification — Traces](https://opentelemetry.io/docs/specs/otel/trace/)
- [OpenTelemetry Semantic Conventions](https://opentelemetry.io/docs/specs/semconv/)
- [Google Dapper paper (original distributed tracing paper)](https://research.google/pubs/pub36356/)

---
id: C25-L15
title: "Trace backends: Jaeger v2 and Grafana Tempo"
course: C25
module: C25-M5
lesson_number: 15
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 110
---

## 1. Lesson introduction

Trace backends store spans and provide a query interface for finding and visualising traces. This lesson deploys both Jaeger v2 and Grafana Tempo (filesystem storage), compares their query models and storage approaches, and demonstrates searching for traces, navigating the flame graph, and finding root causes in a Brewbase incident scenario.

## 2. Prerequisites

- C25-L14: OTel Collector
- C25-L07: Grafana dashboards

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy Jaeger v2 (all-in-one) and Grafana Tempo (single binary, filesystem storage) as trace backends
2. Configure the OTel Collector to export traces to both backends simultaneously
3. Search for traces by service, operation, duration, and attributes in both Jaeger and Tempo
4. Navigate a Grafana Tempo flame graph to identify the critical path and slow spans
5. Use Tempo's service graph to understand the dependency topology of Brewbase

## 4. Conceptual explanation

### Jaeger v2

Jaeger is a CNCF graduated distributed tracing system originally built by Uber. Jaeger v2 (2024) is a major rewrite with native OTLP support, replacing the Jaeger v1 agent-based model.

**All-in-one binary:** Runs all components (receiver, ingester, storage, query, UI) in one process. Suitable for development and small deployments.

**Storage backends:** Memory (dev), Elasticsearch/OpenSearch, Cassandra, Badger (embedded key-value).

**Query interface:** Jaeger UI at port 16686. Search by service, operation, tags, minimum/maximum duration, and time range.

**v2 configuration (YAML):**
```yaml
# jaeger/jaeger.yml
service:
  extensions: [jaeger_storage, jaeger_query, remote_sampling]
  pipelines:
    traces:
      receivers: [otlp]
      processors: [batch]
      exporters: [jaeger_storage_exporter]

extensions:
  jaeger_storage:
    backends:
      memory:
        memory:
          max_traces: 100000

  jaeger_query:
    storage:
      traces: memory
    http:
      endpoint: 0.0.0.0:16686
    grpc:
      endpoint: 0.0.0.0:16685

  remote_sampling:
    http:
      endpoint: 0.0.0.0:5778

receivers:
  otlp:
    protocols:
      grpc:
        endpoint: 0.0.0.0:4317
      http:
        endpoint: 0.0.0.0:4318

processors:
  batch: {}

exporters:
  jaeger_storage_exporter:
    trace_storage: memory
```

### Grafana Tempo

Tempo is Grafana Labs' trace backend, designed for high-volume, low-cost storage. Key differences from Jaeger:

| Feature | Jaeger | Tempo |
|---|---|---|
| Search model | Tag-based full search on all spans | TraceQL query language |
| Storage | Elasticsearch or Cassandra for index | Object storage or filesystem; no separate index |
| Grafana integration | External panel | Native Grafana data source |
| Service graph | Manual plugin | Built-in `metrics-generator` |
| Cost at scale | Higher (Elasticsearch index cost) | Lower (no index; chunk scan) |

**Tempo storage:** Tempo does not build an inverted index. Finding traces requires either: (a) knowing the trace ID directly (from logs via `trace_id` correlation), or (b) using TraceQL search with the `spanset` pipeline (Tempo scans block metadata for matching spans). For this course, filesystem storage is used (no object storage).

```yaml
# tempo/tempo.yml
server:
  http_listen_port: 3200

distributor:
  receivers:
    otlp:
      protocols:
        grpc:
          endpoint: 0.0.0.0:4317
        http:
          endpoint: 0.0.0.0:4318

ingester:
  trace_idle_period: 10s
  max_block_duration: 5m

compactor:
  compaction:
    block_retention: 48h

storage:
  trace:
    backend: local
    local:
      path: /var/tempo/traces
    wal:
      path: /var/tempo/wal

metrics_generator:
  registry:
    external_labels:
      source: tempo
  storage:
    path: /var/tempo/generator/wal
    remote_write:
      - url: http://prometheus:9090/api/v1/write
        send_exemplars: true
  processor:
    service_graphs:
      dimensions: [service.namespace, service.version]
    span_metrics: {}

overrides:
  defaults:
    metrics_generator:
      processors: [service-graphs, span-metrics]
      generate_native_histograms: both
```

### TraceQL — Tempo's query language

TraceQL is a pipeline-based query language for traces:

```traceql
# All traces with an error span
{status=error}

# All traces with a slow database span
{span.db.system = "postgresql" && duration > 500ms}

# All traces from orders-api taking over 2 seconds
{resource.service.name = "orders-api"} | duration > 2s

# Traces with a specific order_id attribute
{span.order.id = "ORD-20261124-0042"}

# Traces with more than 3 database spans
{span.db.system = "postgresql"} | count() > 3
```

### Service graph

Tempo's `metrics_generator` with `service-graphs` processor creates a service graph from span relationships. It generates Prometheus metrics:

```promql
# Service call rate between services
rate(traces_service_graph_request_total[5m])

# Error rate between services
rate(traces_service_graph_request_failed_total[5m])

# P99 latency between services
histogram_quantile(0.99, traces_service_graph_request_duration_seconds_bucket)
```

Grafana renders these as a node graph showing each service as a node and each call relationship as an edge, with request rate and error rate on each edge.

### Flame graph anatomy

A flame graph shows spans as horizontal bars:
- X-axis: timeline (not alphabetical)
- Y-axis: call depth (child spans below parent spans)
- Bar width: span duration
- Bar colour: span status (green=OK, red=ERROR)
- Critical path: the sequence of spans that sum to the total trace duration

Reading a flame graph:
1. Find the root span (top of the chart)
2. Identify the widest bar — that is the slowest span
3. If the widest bar is a database span, the bottleneck is the database
4. Check if parallel spans are hiding total duration (async calls)

## 5. Architecture and working principles

```mermaid
graph TD
    COLLECTOR["OTel Collector\n(fan out to both backends)"]
    JAEGER["Jaeger v2\n(tag search, UI :16686)"]
    TEMPO["Grafana Tempo\n(TraceQL, :3200)"]
    GRAFANA["Grafana\n(Tempo native data source)"]
    PROM["Prometheus\n(service graph metrics)"]

    COLLECTOR -->|"OTLP traces"| JAEGER
    COLLECTOR -->|"OTLP traces"| TEMPO
    TEMPO -->|"remote write\nservice graph metrics"| PROM
    GRAFANA -->|"TraceQL"| TEMPO
    GRAFANA -->|"PromQL service\ngraph"| PROM

    style COLLECTOR fill:#e65100,color:#fff
    style TEMPO fill:#1565c0,color:#fff
    style GRAFANA fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The trace that caught the circular call:** Brewbase's gateway called orders-api, which called inventory-api for each item in the order. For an order with 10 items, inventory-api was called 10 times sequentially instead of once with a list. The flame graph showed 10 `POST /api/check` CLIENT spans in sequence, each taking 50ms. Total latency from these calls: 500ms. After refactoring to batch the inventory check into a single call, latency dropped to 55ms. Without the flame graph, the team could not have seen the sequential structure — the logs only showed "inventory checked" 10 times without the call relationship.

**Tempo service graph revealing the unexpected dependency:** A team built the Brewbase service graph using Tempo's `metrics_generator`. The graph showed an unexpected edge from the worker service to the notification-api — the team had forgotten that the worker sent a push notification on every order. The notification-api had a high error rate (40%) that was not visible in any existing dashboard because no alert had been configured for it. The service graph surfaced the dependency and the error rate simultaneously.

## 7. Technical demonstration

```yaml
# docker-compose.tracing.yml
version: "3.9"
services:
  jaeger:
    image: jaegertracing/jaeger:2.1.0
    volumes:
      - ./jaeger/jaeger.yml:/etc/jaeger/config.yml:ro
    command: --config=/etc/jaeger/config.yml
    ports:
      - "16686:16686"   # Jaeger UI
      - "16685:16685"   # Jaeger gRPC query

  tempo:
    image: grafana/tempo:2.4.0
    volumes:
      - ./tempo/tempo.yml:/etc/tempo.yml:ro
      - tempo_data:/var/tempo
    command: -config.file=/etc/tempo.yml
    ports:
      - "3200:3200"     # Tempo HTTP query API
      - "4317:4317"     # OTLP gRPC (also used by Collector target)

volumes:
  tempo_data:
```

```bash
# Start tracing backends
docker compose -f docker-compose.tracing.yml up -d

# Check Jaeger UI
curl -s http://localhost:16686/

# Search for traces from orders-api via Jaeger API
curl -sG http://localhost:16686/api/traces \
  --data-urlencode 'service=orders-api' \
  --data-urlencode 'limit=5' \
  | python3 -m json.tool | head -40

# Check Tempo readiness
curl -s http://localhost:3200/ready

# Search Tempo for all error traces (TraceQL)
curl -sG http://localhost:3200/api/search \
  --data-urlencode 'q={status=error}' \
  --data-urlencode 'limit=5' \
  | python3 -m json.tool | head -40

# Get a specific trace by ID from Tempo
TRACE_ID="4bf92f3577b34da6a3ce929d0e0e4736"
curl -s "http://localhost:3200/api/traces/$TRACE_ID" | python3 -m json.tool | head -40

# Check service graph metrics in Prometheus
curl -s 'http://localhost:9090/api/v1/query?query=rate(traces_service_graph_request_total[5m])' \
  | python3 -m json.tool
```

## 8. Hands-on lab

**Lab C25-LAB15: Deploy Jaeger v2 and Tempo; find root cause in a trace**

1. Deploy Jaeger v2 (all-in-one, in-memory) and Grafana Tempo (filesystem storage) using the Docker Compose stack above.
2. Configure the OTel Collector to export traces to both backends simultaneously (two `otlp` exporters in the traces pipeline).
3. Add both Jaeger and Tempo as Grafana data sources.
4. Enable Tempo's `metrics_generator` with `service-graphs` and `span_metrics` processors; configure remote write to Prometheus.
5. Generate Brewbase load with `INVENTORY_LATENCY_MS=2000` to create slow traces. Find a slow trace (> 2s) in both Jaeger UI and Grafana Tempo.
6. In Tempo, write a TraceQL query that finds all traces where the `db.system=postgresql` span duration exceeded 1500ms.
7. Navigate the Grafana node graph showing the Brewbase service graph. Identify which service has the highest error rate on its outbound calls.

**Success criteria:**
- Traces appear in both Jaeger UI and Grafana Tempo
- TraceQL query returns traces matching the duration filter
- Service graph visible in Grafana with correct service topology
- Root cause span (inventory-api or DB) identified from flame graph

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Tempo `block_retention` shorter than trace investigation window | Traces disappear before investigation completes | Set `block_retention` to at least 48h for dev; 7–30 days for production |
| Jaeger v2 configuration is not valid OTEL Collector YAML | Jaeger fails to start | Jaeger v2 uses the OTel Collector configuration format; validate with `jaeger --config=... validate` |
| No `trace_id` in log lines | Cannot use Grafana's log-to-trace link | Ensure OTel SDK injects `trace_id` into structured logs (L13) |
| Tempo `metrics_generator` not remote writing to Prometheus | Service graph panels empty in Grafana | Check Tempo logs for remote write errors; verify Prometheus accepts remote writes (`--web.enable-remote-write-receiver`) |
| Searching Tempo with Jaeger's tag syntax | No results | Tempo uses TraceQL (`{span.tag="value"}`); Jaeger uses its own tag syntax |

## 10. Best practices

1. **Configure Tempo with Grafana natively** — Tempo's Grafana data source includes automatic Loki log correlation and exemplar linking; set `lokiSearch.datasourceUid` and `serviceMap.datasourceUid` in the Tempo data source configuration.
2. **Enable exemplars in Prometheus remote write** — Tempo's `metrics_generator` sends exemplars (trace IDs embedded in metric samples); Grafana renders them as clickable trace links from metric panels.
3. **Use TraceQL for investigation, trace ID for correlation** — search by TraceQL for unknown traces; use direct trace ID lookup (from `trace_id` in logs) for known traces.
4. **Set resource attribute `service.name` on every span** — without it, all spans appear as "unknown_service" and service graph is useless.
5. **Plan Tempo storage before go-live** — 1,000 req/s × 1% sample rate × 5 spans × 500 bytes × 86,400 s/day = ~2 GB/day; plan block retention and storage capacity accordingly.

## 11. Knowledge check

1. Tempo finds traces without an inverted full-text index by:

   a) Indexing every span attribute in a Lucene index
   b) Maintaining only block metadata (service name, root trace name, start/end time, root span attributes) for coarse filtering, then scanning the relevant block files for matching spans using TraceQL; direct trace ID lookup is O(1) via a bloom filter index; the lack of a full inverted index means Tempo is significantly cheaper to operate than Elasticsearch-backed Jaeger for the same volume, but full-attribute search is slower than Jaeger's tag-indexed search
   c) Requiring all trace lookups to use a known trace ID from logs
   d) Using Prometheus metrics generated from spans as the search index

2. The Tempo `metrics_generator` with `service-graphs` processor creates:

   a) A visualisation directly in Grafana without Prometheus
   b) Prometheus metrics from span relationships — `traces_service_graph_request_total` counts calls between services, `traces_service_graph_request_failed_total` counts failed calls, and `traces_service_graph_request_duration_seconds_bucket` measures call duration; Grafana renders these metrics as a node graph (Grafana's node graph panel type) showing each service as a node and each calling relationship as an edge with request rate, error rate, and latency; this requires no additional instrumentation beyond what already emits OTLP spans
   c) Automatic alert rules for service dependencies
   d) A topology diagram stored in Grafana's dashboards

3. The TraceQL query `{span.db.system = "postgresql"} | count() > 3` returns:

   a) The count of PostgreSQL spans in the last 5 minutes
   b) All traces that contain more than 3 spans with the attribute `db.system=postgresql` — the first part `{span.db.system = "postgresql"}` selects spansets (groups of spans within a trace) where any span has that attribute; the pipeline filter `| count() > 3` then filters to only traces where the count of matching spans exceeds 3; this finds traces with an N+1 query pattern (more than 3 database calls on a request that should need at most 1–2)
   c) All spans that call PostgreSQL 3 or more times sequentially
   d) Traces where the PostgreSQL span duration exceeds 3 seconds

4. Tempo exemplars in Prometheus allow:

   a) Embedding Prometheus metric values inside trace spans
   b) Embedding a trace ID as metadata on a Prometheus metric sample — when Tempo's `metrics_generator` remote writes to Prometheus with `send_exemplars: true`, each metric sample can carry a `trace_id` label; Grafana renders these as a diamond icon on time series panels; clicking the icon opens the trace in Tempo; this provides a direct navigation path from a Prometheus p99 latency spike on a dashboard panel to the specific trace that caused the spike, without needing to search Tempo by time range
   c) Using Prometheus to store trace span data
   d) Adding trace_id to Loki log lines automatically

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using TraceQL in Grafana Explore (with Tempo as the data source), write five queries: (a) all error traces from orders-api, (b) all traces with any span slower than 2 seconds, (c) all traces where orders-api called inventory-api (look for the CLIENT span to inventory-api), (d) traces with an `order.id` attribute matching a specific order, (e) the 10 slowest traces from the last hour sorted by duration descending. For each query, document the TraceQL syntax and what information the result provides.
2. Research Jaeger's adaptive sampling API (the remote sampling service on port 5778). How does it differ from the OTel Collector's tail-based sampling? Under what circumstances would you use Jaeger's adaptive sampling instead of Collector tail sampling? Write the JSON configuration for a sampling strategy that samples 100% of error requests and 0.5% of successful requests for the orders-api service.
3. Tempo can be deployed in a microservices mode for production scale (distributor, ingester, querier, compactor, etc. as separate processes/pods). Research Tempo's microservices mode. How does it differ from the single-binary mode used in this course? What is the minimum recommended configuration for a production Tempo cluster handling 10,000 traces per second? What object storage backend would you choose (S3, GCS, Azure Blob) and why?

## 13. Lesson summary

Jaeger v2 and Grafana Tempo are the two primary open-source trace backends. Jaeger v2 uses the OTel Collector's configuration format and supports in-memory, Elasticsearch, and Cassandra storage; it provides tag-based search and a flame graph UI on port 16686. Tempo stores traces as block files (filesystem or object storage) without a full inverted index, using TraceQL for query and direct trace ID lookup; its `metrics_generator` creates service graph metrics for Grafana. Both receive OTLP from the OTel Collector. For production: plan storage retention, enable Tempo exemplars, and use `trace_id` injection in logs for log-to-trace correlation in Grafana.

## 14. Further learning

- [Jaeger v2 documentation](https://www.jaegertracing.io/docs/2.0/)
- [Grafana Tempo documentation](https://grafana.com/docs/tempo/latest/)
- [TraceQL reference](https://grafana.com/docs/tempo/latest/traceql/)
- [Tempo metrics-generator](https://grafana.com/docs/tempo/latest/metrics-generator/)

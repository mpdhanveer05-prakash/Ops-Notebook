---
id: C25-L14
title: "The OpenTelemetry Collector as the telemetry pipeline"
course: C25
module: C25-M5
lesson_number: 14
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 110
---

## 1. Lesson introduction

The OpenTelemetry Collector is a vendor-agnostic agent that receives, processes, and exports telemetry. It decouples applications from the choice of backend: an application sends OTLP; the Collector routes to Jaeger, Tempo, Prometheus, Loki, or any supported backend. This lesson deploys the Collector contrib distribution, configures receivers (OTLP, Prometheus scrape), processors (batch, memory_limiter, attribute manipulation), and exporters (OTLP to Tempo, Prometheus remote write, Loki), and covers the pipeline concept and tail-based sampling.

## 2. Prerequisites

- C25-L13: OTel SDK instrumentation
- C25-L03: Prometheus architecture

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the OTel Collector's pipeline model: receivers → processors → exporters
2. Deploy the Collector contrib distribution and configure OTLP receiver on gRPC and HTTP
3. Configure the batch processor, memory_limiter processor, and attributes processor
4. Route traces to Tempo, metrics to Prometheus, and logs to Loki from one Collector
5. Configure tail-based sampling with the `tail_sampling` processor

## 4. Conceptual explanation

### The pipeline model

The Collector's configuration is a set of named pipelines. Each pipeline has:
- **Receivers:** Accept telemetry data (OTLP, Prometheus scrape, Jaeger, Zipkin, file log, etc.)
- **Processors:** Transform or filter data (batch, memory_limiter, attributes, tail_sampling, filter)
- **Exporters:** Send data to backends (OTLP, Prometheus remote write, Loki, Jaeger, Tempo, logging)

```
receivers → [processor 1] → [processor 2] → exporters
```

Multiple pipelines can share receivers and exporters. A single OTLP receiver can feed both a traces pipeline and a metrics pipeline.

### Why use the Collector?

**Without a Collector:** Each service sends traces to Jaeger, metrics to Prometheus, logs to Loki directly. If you switch from Jaeger to Tempo, you must redeploy all services.

**With a Collector:** Services send OTLP to the Collector. The Collector routes to any backend. Switching from Jaeger to Tempo is a one-line Collector configuration change, with no application changes.

Additional capabilities the Collector provides:
- Tail-based sampling (services cannot do this themselves)
- Attribute enrichment (add K8s pod/namespace labels from the Kubernetes API)
- PII scrubbing (remove sensitive attributes before they reach the backend)
- Protocol translation (convert Zipkin spans to OTLP)
- Buffering and retry on exporter failures

### Collector configuration structure

```yaml
# otel-collector/collector.yml

receivers:
  otlp:
    protocols:
      grpc:
        endpoint: 0.0.0.0:4317
      http:
        endpoint: 0.0.0.0:4318

  # Prometheus scrape receiver — Collector also acts as a Prometheus scraper
  prometheus:
    config:
      scrape_configs:
        - job_name: 'otel-collector'
          scrape_interval: 15s
          static_configs:
            - targets: ['localhost:8888']

processors:
  # Batch before exporting — reduces the number of export calls
  batch:
    timeout: 1s
    send_batch_size: 1024
    send_batch_max_size: 2048

  # Memory limit — prevent OOM on traffic spikes
  memory_limiter:
    limit_mib: 512
    spike_limit_mib: 128
    check_interval: 1s

  # Add attributes to all telemetry
  attributes:
    actions:
      - key: environment
        value: dev
        action: insert
      - key: cluster
        value: brewbase-local
        action: insert

  # Resource detection — detect K8s pod/node info automatically
  resource:
    attributes:
      - key: service.environment
        value: dev
        action: insert

exporters:
  # OTLP to Grafana Tempo (traces)
  otlp/tempo:
    endpoint: http://tempo:4317
    tls:
      insecure: true

  # Prometheus remote write (metrics)
  prometheusremotewrite:
    endpoint: http://prometheus:9090/api/v1/write
    tls:
      insecure: true

  # Loki HTTP push (logs)
  loki:
    endpoint: http://loki:3100/loki/api/v1/push
    tls:
      insecure: true

  # Debug logging exporter — prints spans/metrics/logs to stdout (dev only)
  debug:
    verbosity: detailed

service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [memory_limiter, batch, attributes]
      exporters: [otlp/tempo, debug]

    metrics:
      receivers: [otlp, prometheus]
      processors: [memory_limiter, batch]
      exporters: [prometheusremotewrite]

    logs:
      receivers: [otlp]
      processors: [memory_limiter, batch, attributes]
      exporters: [loki]

  telemetry:
    metrics:
      address: 0.0.0.0:8888    # Collector's own Prometheus metrics endpoint
    logs:
      level: warn
```

### Tail-based sampling processor

Tail-based sampling holds trace spans in memory and decides whether to keep or drop the trace after the trace is complete (or after a timeout).

```yaml
processors:
  tail_sampling:
    decision_wait: 10s          # wait this long for a complete trace
    num_traces: 100000          # max traces held in memory at once
    expected_new_traces_per_sec: 100
    policies:
      # Always sample error traces
      - name: errors-policy
        type: status_code
        status_code:
          status_codes: [ERROR]

      # Always sample slow traces (> 2 seconds)
      - name: slow-traces-policy
        type: latency
        latency:
          threshold_ms: 2000

      # Sample 1% of everything else
      - name: probabilistic-policy
        type: probabilistic
        probabilistic:
          sampling_percentage: 1

      # Composite: errors OR slow OR 1% random
      - name: composite-policy
        type: composite
        composite:
          max_total_spans_per_second: 1000
          policy_order: [errors-policy, slow-traces-policy, probabilistic-policy]
          rate_allocation:
            - policy: errors-policy
              percent: 50
            - policy: slow-traces-policy
              percent: 25
            - policy: probabilistic-policy
              percent: 25
```

### Collector deployment modes

**Agent mode:** One Collector per host/node. Receives OTLP from local services, forwards to a Collector gateway.

**Gateway mode:** A central Collector cluster. Receives from agents; applies expensive processing (tail-based sampling, attribute enrichment from K8s API).

For this course, single-instance Collector covers both roles.

## 5. Architecture and working principles

```mermaid
graph TD
    ORDERS["orders-api\n(OTLP gRPC → :4317)"]
    INVENTORY["inventory-api\n(OTLP gRPC → :4317)"]
    COLLECTOR["OTel Collector\n(receivers → processors → exporters)"]
    TEMPO["Grafana Tempo\n(traces)"]
    PROM["Prometheus\n(metrics)"]
    LOKI["Loki\n(logs)"]

    ORDERS -->|"traces + metrics + logs"| COLLECTOR
    INVENTORY -->|"traces + metrics + logs"| COLLECTOR
    COLLECTOR -->|"OTLP traces"| TEMPO
    COLLECTOR -->|"remote write metrics"| PROM
    COLLECTOR -->|"log push"| LOKI

    style COLLECTOR fill:#e65100,color:#fff
    style TEMPO fill:#1565c0,color:#fff
    style PROM fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The Collector that survived a backend outage:** A team's Tempo instance went down for 30 minutes during a deployment. Without a Collector, the OTel SDK's `BatchSpanProcessor` would queue spans in memory, fill the buffer, and start dropping. With the Collector's retry and queue configuration (`retry_on_failure`, `sending_queue`), spans were buffered in the Collector for up to 30 minutes and flushed when Tempo came back. The team lost no traces during the outage.

**The PII scrubbing processor:** A GDPR audit found that some traces contained `user.email` as a span attribute. Users' email addresses were flowing into the trace backend where they were visible to any engineer with Jaeger access. The Collector's `attributes` processor with `action: delete` on the `user.email` attribute was added to the pipeline. Email addresses were removed from all traces at the Collector, before reaching the backend, with no changes to any service.

## 7. Technical demonstration

```yaml
# docker-compose.collector.yml
version: "3.9"
services:
  otel-collector:
    image: otel/opentelemetry-collector-contrib:0.100.0
    volumes:
      - ./otel-collector/collector.yml:/etc/otel-collector/config.yml:ro
    command: --config=/etc/otel-collector/config.yml
    ports:
      - "4317:4317"   # OTLP gRPC
      - "4318:4318"   # OTLP HTTP
      - "8888:8888"   # Collector's own Prometheus metrics
    depends_on:
      - tempo
      - loki
      - prometheus
```

```bash
# Start the Collector
docker compose -f docker-compose.collector.yml up -d

# Check Collector is ready
curl -s http://localhost:13133/   # health check endpoint

# Check Collector's own metrics (scrape its /metrics)
curl -s http://localhost:8888/metrics | grep "otelcol_processor_batch"

# Send a test trace via OTLP HTTP
curl -s -X POST http://localhost:4318/v1/traces \
  -H "Content-Type: application/json" \
  -d '{
    "resourceSpans": [{
      "resource": {"attributes": [{"key": "service.name", "value": {"stringValue": "test-service"}}]},
      "scopeSpans": [{
        "spans": [{
          "traceId": "4bf92f3577b34da6a3ce929d0e0e4736",
          "spanId": "00f067aa0ba902b7",
          "name": "test-span",
          "kind": 1,
          "startTimeUnixNano": "'"$(date +%s)000000000"'",
          "endTimeUnixNano": "'"$(date +%s)000000100"'",
          "status": {"code": 1}
        }]
      }]
    }]
  }' -o /dev/null -w "%{http_code}\n"

# Verify the span was exported to Tempo
curl -sG http://localhost:3200/api/traces \
  --data-urlencode 'q={span.name="test-span"}' | python3 -m json.tool | head -20
```

## 8. Hands-on lab

**Lab C25-LAB14: Deploy the OTel Collector and wire all signals to their backends**

1. Deploy the OTel Collector contrib image with the pipeline configuration above.
2. Configure orders-api and inventory-api to export OTLP to the Collector's gRPC endpoint (port 4317).
3. Configure three pipelines: traces → Tempo (OTLP), metrics → Prometheus (remote write), logs → Loki (HTTP push).
4. Add the `attributes` processor to inject `environment=dev` and `cluster=brewbase-local` on all telemetry.
5. Add the `memory_limiter` and `batch` processors.
6. Configure tail-based sampling with two policies: (a) always sample errors, (b) sample 1% of everything else.
7. Verify: (a) traces appear in Tempo, (b) Collector metrics appear in Prometheus at `otelcol_processor_batch_*`, (c) logs appear in Loki from the logs pipeline.

**Success criteria:**
- Collector health check returns 200
- Three pipelines active (`otelcol_exporter_sent_spans_total > 0`, `otelcol_exporter_sent_metric_points_total > 0`)
- Error traces appear in Tempo (inject a 500 error and verify it is sampled despite low rate)
- `environment=dev` label visible on traces in Tempo

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using `otel/opentelemetry-collector` (core) instead of `otel/opentelemetry-collector-contrib` | Missing the Loki, Tempo, Prometheus remote write, and tail_sampling components | Always use the `-contrib` image for production pipelines |
| `memory_limiter` placed after `batch` | Memory limit not enforced early enough; spike causes OOM | Always put `memory_limiter` FIRST in the processor chain |
| `tail_sampling` Collector cannot receive from multiple agent Collectors | Traces from one agent do not appear in Tempo | Tail sampling requires all spans from a trace to reach the same Collector instance; use sticky load balancing or a load-balancing exporter |
| No `retry_on_failure` on exporters | A brief backend outage drops spans permanently | Configure `retry_on_failure: enabled: true` and `sending_queue: enabled: true` on each exporter |
| `debug` exporter left in production | Stdout flooded with span JSON; affects Collector performance | Remove `debug` exporter from production configurations |

## 10. Best practices

1. **`memory_limiter` first, then `batch`** — memory limits must be enforced before the batch processor holds data in memory.
2. **Use contrib image** — the core image lacks most useful processors and exporters; always use the contrib distribution.
3. **Monitor the Collector itself** — `otelcol_processor_batch_timeout_trigger_send_total`, `otelcol_exporter_enqueue_failed_spans_total`, and `otelcol_process_memory_rss` are the key metrics; alert on enqueue failures.
4. **Use `sending_queue` and `retry_on_failure` on all exporters** — prevents span loss during brief backend outages.
5. **Scrub PII in the Collector, not in the application** — the `attributes` processor with `action: delete` removes sensitive attributes centrally before they reach any backend; more reliable than trusting every developer to never add PII attributes.

## 11. Knowledge check

1. The order of processors in an OTel Collector pipeline matters because:

   a) Processors are run in parallel, not sequentially
   b) Processors execute in the order listed and each processor receives the output of the previous one; `memory_limiter` must be first because it checks available memory before data enters the pipeline — if `batch` runs first and accumulates 1,000 spans in memory, then `memory_limiter` runs and finds memory is at the limit, it drops the entire batch rather than preventing accumulation; the correct order for most pipelines is: `memory_limiter → resource_detection → batch` (or `memory_limiter → tail_sampling → batch`)
   c) The last processor in the list determines the data format sent to exporters
   d) Processors only apply to their named pipeline type (traces or metrics)

2. Tail-based sampling with `decision_wait: 10s` and `num_traces: 100000` means:

   a) Traces are sampled with a 10% probability and held for 100,000 seconds
   b) The Collector holds up to 100,000 incomplete traces in memory, waiting up to 10 seconds for all spans of each trace to arrive before making the keep/drop decision; during the 10-second window, the sampling policy (errors, slow traces, probabilistic) is evaluated; if the trace is not complete after 10 seconds (a tail span was not received), the decision is made on whatever spans are available; `num_traces` limits the memory footprint of the in-flight trace buffer
   c) The Collector exports batches of 100,000 traces every 10 seconds
   d) Each trace has a 10-second time-to-live before being automatically dropped

3. The Collector's `attributes` processor with `action: delete` on `user.email` removes the attribute:

   a) From the application code that sets the attribute
   b) From all spans after they are received by the Collector but before they are exported to the backend — the attribute is never stored in Tempo, Jaeger, or any other backend; the application code still sets `user.email`; it is stripped at the Collector; this is a defence-in-depth approach: developers may add PII attributes by mistake, but the Collector's pipeline prevents them from reaching storage systems where they would be accessible to engineers and auditors
   c) From all future spans by patching the application code
   d) Only from metric attributes, not from trace span attributes

4. Using the OTel Collector as an intermediary between services and backends allows:

   a) Services to avoid instrumentation entirely
   b) Switching observability backends without changing application code — if the team switches from Jaeger to Tempo, the change is one line in the Collector configuration (`otlp/jaeger` exporter to `otlp/tempo` exporter); services continue to send OTLP to the Collector unchanged; additionally, the Collector enables capabilities that services cannot implement themselves: tail-based sampling (requires seeing the full trace), K8s pod/namespace attribute injection (requires access to the K8s API), and cross-service data aggregation
   c) Services to run without the OTel SDK
   d) The Collector to generate synthetic traces for load testing

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. The OTel Collector's `filter` processor can drop spans by attribute or service name. Write a `filter` processor configuration that drops all spans from services whose `service.name` matches `healthcheck-sidecar` or `kube-proxy`. Document why this is useful (hint: these generate many spans but provide no business value).
2. The Collector's `transform` processor (using OTTL — OTel Transformation Language) can modify span attributes. Write a `transform` processor that: (a) truncates `db.statement` to 500 characters if it is longer (to prevent storing full SQL queries), (b) hashes `user.email` attributes using SHA-256, (c) renames `http.method` to `http.request.method` to conform to OTel semconv 1.21+. Document the OTTL syntax for each operation.
3. Research the OTel Collector's `loadbalancingexporter`. Tail-based sampling requires all spans from a trace to reach the same Collector instance. How does the load-balancing exporter solve this in a Collector cluster? Draw an architecture diagram showing: application services → agent Collectors → load balancing Collector layer → tail-sampling Collector layer → backends. What is the trade-off in latency and cost compared to a single Collector?

## 13. Lesson summary

The OTel Collector's pipeline model — receivers → processors → exporters — decouples applications from observability backends. The contrib distribution includes receivers for OTLP, Prometheus scrape, and file log; exporters for Tempo, Prometheus remote write, and Loki; and processors for batching, memory limiting, attribute enrichment, PII scrubbing, and tail-based sampling. `memory_limiter` must be first in the processor chain. Tail-based sampling holds traces in memory and applies policies (always capture errors, capture slow traces, 1% random) before the keep/drop decision. All exporters should use `sending_queue` and `retry_on_failure` to handle brief backend outages without dropping data.

## 14. Further learning

- [OTel Collector documentation](https://opentelemetry.io/docs/collector/)
- [OTel Collector contrib components](https://github.com/open-telemetry/opentelemetry-collector-contrib)
- [Tail sampling processor configuration](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/processor/tailsamplingprocessor)
- [OTTL (OTel Transformation Language)](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/pkg/ottl)

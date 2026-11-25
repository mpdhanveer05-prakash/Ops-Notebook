---
id: C25-L13
title: "Instrumenting services with OpenTelemetry SDKs"
course: C25
module: C25-M5
lesson_number: 13
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

OpenTelemetry (OTel) is the CNCF standard for telemetry instrumentation. The OTel SDK provides APIs and implementations for traces, metrics, and logs in every major language. This lesson instruments a Python Flask service (Brewbase orders-api) with auto-instrumentation for HTTP and database spans, then adds manual spans for business operations, and exports via OTLP to the OTel Collector. It also covers the instrumentation pattern for a Node.js service.

## 2. Prerequisites

- C25-L12: Distributed tracing concepts
- C05-L01: Python basics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install and configure the OpenTelemetry Python SDK with auto-instrumentation
2. Create manual spans for business operations using the OTel tracer API
3. Add span events, attributes, and status code to spans
4. Correlate traces with logs by injecting `trace_id` from the span context
5. Export traces via OTLP gRPC to the OTel Collector

## 4. Conceptual explanation

### OTel SDK components

The OTel SDK has three parts:

1. **API (interface):** The `tracer.start_span()`, `span.set_attribute()`, etc. methods. Applications code against the API.
2. **SDK (implementation):** Implements the API: sampling, context propagation, span processing.
3. **Exporter:** Ships spans to a backend (OTLP to Collector, Jaeger, Zipkin, console).

**Pipeline:** Application API calls → SDK → Span Processor (batch) → Exporter → OTLP → Collector → Backend

### Python auto-instrumentation

The `opentelemetry-instrumentation` package provides zero-code instrumentation via import hooks:

```bash
pip install \
  opentelemetry-sdk \
  opentelemetry-exporter-otlp-proto-grpc \
  opentelemetry-instrumentation-flask \
  opentelemetry-instrumentation-requests \
  opentelemetry-instrumentation-sqlalchemy \
  opentelemetry-instrumentation-logging
```

Auto-instrumentation covers:
- Flask routes → `SERVER` span per request with `http.method`, `http.route`, `http.status_code`
- Outbound `requests` calls → `CLIENT` span with `http.url`
- SQLAlchemy queries → `CLIENT` span with `db.statement`

### SDK bootstrap (Python)

```python
# telemetry.py
from opentelemetry import trace
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from opentelemetry.exporter.otlp.proto.grpc.trace_exporter import OTLPSpanExporter
from opentelemetry.sdk.resources import Resource, SERVICE_NAME

def configure_tracing(service_name: str, otlp_endpoint: str = "http://otel-collector:4317"):
    resource = Resource.create({SERVICE_NAME: service_name})

    tracer_provider = TracerProvider(resource=resource)

    otlp_exporter = OTLPSpanExporter(endpoint=otlp_endpoint, insecure=True)
    tracer_provider.add_span_processor(BatchSpanProcessor(otlp_exporter))

    trace.set_tracer_provider(tracer_provider)
    return trace.get_tracer(service_name)
```

### Auto-instrumenting Flask

```python
# app.py
from flask import Flask, request, jsonify
from opentelemetry.instrumentation.flask import FlaskInstrumentor
from opentelemetry.instrumentation.requests import RequestsInstrumentor
from opentelemetry.instrumentation.sqlalchemy import SQLAlchemyInstrumentor
from telemetry import configure_tracing
import structlog
import os

app = Flask(__name__)
tracer = configure_tracing("orders-api", os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT", "http://otel-collector:4317"))

# Auto-instrument Flask, requests, SQLAlchemy
FlaskInstrumentor().instrument_app(app)
RequestsInstrumentor().instrument()
SQLAlchemyInstrumentor().instrument(engine=db.engine)
```

### Manual spans for business operations

```python
from opentelemetry import trace
from opentelemetry.trace import Status, StatusCode

tracer = trace.get_tracer("orders-api")

@app.route("/api/orders", methods=["POST"])
def create_order():
    order_data = request.json

    # Auto-instrumentation creates the SERVER span for this Flask route.
    # Add manual child spans for business logic.

    with tracer.start_as_current_span("validate-order") as span:
        span.set_attribute("order.item_count", len(order_data.get("items", [])))
        span.set_attribute("order.total_value", order_data.get("total", 0))

        if not order_data.get("items"):
            span.set_status(Status(StatusCode.ERROR, "No items in order"))
            span.add_event("validation-failed", {"reason": "empty items"})
            return jsonify({"error": "No items"}), 400

        span.add_event("validation-passed")

    with tracer.start_as_current_span("check-inventory") as span:
        span.set_attribute("inventory.items_checked", len(order_data["items"]))
        # This call goes to inventory-api; auto-instrumentation creates the CLIENT span
        response = requests.post(f"http://inventory-api:8081/api/check",
                                  json={"items": order_data["items"]})
        span.set_attribute("http.status_code", response.status_code)

        if response.status_code != 200:
            span.set_status(Status(StatusCode.ERROR, "Inventory check failed"))
            return jsonify({"error": "Inventory unavailable"}), 503

    with tracer.start_as_current_span("persist-order") as span:
        order_id = save_order_to_db(order_data)   # SQLAlchemy auto-instrumented
        span.set_attribute("order.id", order_id)

    return jsonify({"order_id": order_id}), 201
```

### Correlating traces with structured logs

Inject the current trace ID into every log line:

```python
import logging
import structlog
from opentelemetry import trace

def add_trace_context(logger, method, event_dict):
    """structlog processor: inject trace_id and span_id from current span context."""
    current_span = trace.get_current_span()
    ctx = current_span.get_span_context()
    if ctx and ctx.is_valid:
        event_dict["trace_id"] = format(ctx.trace_id, "032x")
        event_dict["span_id"] = format(ctx.span_id, "016x")
    return event_dict

structlog.configure(
    processors=[
        add_trace_context,
        structlog.processors.TimeStamper(fmt="iso"),
        structlog.stdlib.add_log_level,
        structlog.processors.JSONRenderer(),
    ]
)
log = structlog.get_logger()

# Now every log call automatically includes trace_id and span_id:
# log.info("order created", order_id="ORD-001")
# → {"timestamp": "...", "level": "info", "trace_id": "4bf92f...", "span_id": "00f067...", "message": "order created", "order_id": "ORD-001"}
```

### Node.js instrumentation

```javascript
// telemetry.js — load before any other require()
const { NodeSDK } = require('@opentelemetry/sdk-node');
const { OTLPTraceExporter } = require('@opentelemetry/exporter-trace-otlp-grpc');
const { getNodeAutoInstrumentations } = require('@opentelemetry/auto-instrumentations-node');
const { Resource } = require('@opentelemetry/resources');
const { ATTR_SERVICE_NAME } = require('@opentelemetry/semantic-conventions');

const sdk = new NodeSDK({
  resource: new Resource({ [ATTR_SERVICE_NAME]: 'inventory-api' }),
  traceExporter: new OTLPTraceExporter({
    url: process.env.OTEL_EXPORTER_OTLP_ENDPOINT || 'http://otel-collector:4317',
  }),
  instrumentations: [getNodeAutoInstrumentations()],
});

sdk.start();
```

```javascript
// server.js — start: require('./telemetry') before anything else
require('./telemetry');
const express = require('express');
const { trace, context } = require('@opentelemetry/api');

const tracer = trace.getTracer('inventory-api');
const app = express();

app.post('/api/check', (req, res) => {
  const span = tracer.startSpan('check-inventory-availability', {
    attributes: {
      'inventory.items_requested': req.body.items.length,
    },
  });

  context.with(trace.setSpan(context.active(), span), async () => {
    try {
      // ... check inventory logic
      span.setStatus({ code: SpanStatusCode.OK });
      res.json({ available: true });
    } catch (err) {
      span.recordException(err);
      span.setStatus({ code: SpanStatusCode.ERROR, message: err.message });
      res.status(500).json({ error: err.message });
    } finally {
      span.end();
    }
  });
});
```

## 5. Architecture and working principles

```mermaid
graph LR
    APP["orders-api\n(Python Flask + OTel SDK)"]
    INVAPI["inventory-api\n(Node.js + OTel SDK)"]
    COLLECTOR["OTel Collector\n(OTLP receiver)"]
    TEMPO["Grafana Tempo\n(trace storage)"]
    GRAFANA["Grafana\n(trace UI)"]

    APP -->|"OTLP gRPC\n:4317"| COLLECTOR
    INVAPI -->|"OTLP gRPC\n:4317"| COLLECTOR
    COLLECTOR -->|"OTLP HTTP"| TEMPO
    TEMPO --> GRAFANA

    style APP fill:#1565c0,color:#fff
    style COLLECTOR fill:#e65100,color:#fff
    style TEMPO fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The span that caught the N+1 query:** A developer added auto-instrumentation to a Flask API. The Jaeger UI showed a trace with 50 consecutive `SELECT` spans, each taking 10ms. Total trace: 500ms, almost entirely in database calls. Without tracing, the endpoint appeared fine (p99 latency 500ms, well within SLO). The trace revealed the N+1 query pattern: for a list of 50 orders, the code queried the database once per order instead of using a JOIN. After adding `eager_load('items')` to the SQLAlchemy query, the 50 database spans collapsed to 2, and p99 dropped to 15ms.

**The trace_id that linked log to trace:** An order failed with no visible error in Grafana. The engineer searched Loki for `{service="orders-api", level="error"}` and found the error log. The log contained `"trace_id": "4bf92f3577b34da6a3c"`. Clicking the trace_id link in Grafana Explore opened the matching Tempo trace. The trace showed the error originated in the inventory-api `POST /reserve` span with `http.status_code=409 Conflict`. The fix was to handle 409 responses in orders-api gracefully.

## 7. Technical demonstration

```bash
# Install OpenTelemetry packages for Brewbase orders-api
pip install \
  opentelemetry-sdk==1.25.0 \
  opentelemetry-exporter-otlp-proto-grpc==1.25.0 \
  opentelemetry-instrumentation-flask==0.46b0 \
  opentelemetry-instrumentation-requests==0.46b0 \
  opentelemetry-instrumentation-sqlalchemy==0.46b0 \
  structlog==24.4.0

# Alternatively, use the opentelemetry-instrument CLI for zero-code Flask:
opentelemetry-instrument \
  --traces_exporter otlp \
  --exporter_otlp_endpoint http://otel-collector:4317 \
  --service_name orders-api \
  python app.py

# Check that spans are reaching the collector
# (requires OTel Collector and Tempo running — see L14)
curl -s http://localhost:4318/v1/traces   # HTTP receiver readiness check
```

## 8. Hands-on lab

**Lab C25-LAB13: Instrument Brewbase orders-api with OpenTelemetry**

1. Add the OpenTelemetry Python SDK to Brewbase orders-api (or implement the equivalent in a stub service if orders-api is not available). Use the packages listed above.
2. Configure the SDK to export traces via OTLP gRPC to `http://otel-collector:4317`.
3. Apply auto-instrumentation for Flask routes, outbound requests calls, and SQLAlchemy.
4. Add manual spans for `validate-order`, `check-inventory`, and `persist-order` operations.
5. Inject `trace_id` and `span_id` into all structlog log lines using the processor function above.
6. Send a test request and verify: (a) a trace appears in the OTel Collector logs, (b) the same `trace_id` appears in the structlog output, (c) the `validate-order` span appears as a child of the Flask SERVER span.

**Success criteria:**
- OTel Collector receives spans from orders-api
- Three manual spans appear in the trace waterfall
- Log line contains the same `trace_id` as the Flask span
- `db.statement` attribute appears on SQLAlchemy spans

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| SDK imported after Flask app creation | Auto-instrumentation does not patch Flask routes | Import and configure the OTel SDK and call `FlaskInstrumentor().instrument_app(app)` before defining any routes |
| OTLP endpoint uses HTTP but SDK is configured for gRPC (or vice versa) | Connection refused | OTLP gRPC → port 4317; OTLP HTTP → port 4318; check exporter class and endpoint |
| `insecure=True` missing for local dev | TLS handshake failure when connecting to plain HTTP collector | Add `insecure=True` to `OTLPSpanExporter` for non-TLS endpoints |
| span.end() not called | Span remains open; never exported | Use context manager (`with tracer.start_as_current_span(...)`) or put `span.end()` in a `finally` block |
| trace_id not injected into logs | Cannot correlate log to trace | Add structlog processor that reads `trace.get_current_span().get_span_context()` |

## 10. Best practices

1. **Configure the SDK before any framework code** — the OTel SDK patches libraries by wrapping them at import time; if Flask or SQLAlchemy are imported before the SDK is configured, auto-instrumentation does not apply.
2. **Use context managers for manual spans** — `with tracer.start_as_current_span("name") as span:` automatically ends the span even if an exception is raised.
3. **Record exceptions on error spans** — `span.record_exception(exc)` adds the exception type, message, and stack trace as a span event; `span.set_status(Status(StatusCode.ERROR))` marks the span red in Jaeger/Tempo.
4. **Set `SERVICE_NAME` resource attribute** — without it, all spans appear as "unknown_service" in the trace backend.
5. **Use `BatchSpanProcessor`** — the synchronous `SimpleSpanProcessor` blocks the request thread on each export; always use `BatchSpanProcessor` in production.

## 11. Knowledge check

1. The OTel `BatchSpanProcessor` is preferred over `SimpleSpanProcessor` because:

   a) `BatchSpanProcessor` applies sampling; `SimpleSpanProcessor` does not
   b) `SimpleSpanProcessor` exports each span synchronously in the calling thread — if the exporter is slow (high latency to the OTel Collector), every request thread blocks waiting for the export; `BatchSpanProcessor` buffers spans in memory and exports them asynchronously in a background thread, adding no latency to request paths; in production, always use `BatchSpanProcessor`; `SimpleSpanProcessor` is only useful for debugging or when inspecting spans in a synchronous test
   c) `BatchSpanProcessor` retries failed exports; `SimpleSpanProcessor` does not
   d) `SimpleSpanProcessor` does not support OTLP; only `BatchSpanProcessor` does

2. `tracer.start_as_current_span("validate-order")` creates a span that is:

   a) The root span of a new trace
   b) A child span of the currently active span in the Python context — if there is a Flask SERVER span active (created by `FlaskInstrumentor` for the incoming request), the `validate-order` span is created as a child of that SERVER span with `parent_span_id` set to the SERVER span's `span_id`; if no span is currently active, a new root span is created; using `start_as_current_span` also sets the new span as the "current span" in the context, so any further auto-instrumented calls (SQLAlchemy, requests) within the `with` block will be children of `validate-order`
   c) A sibling span of the Flask SERVER span
   d) A span in a new trace that is linked to the current trace via span links

3. Injecting `trace_id` from `trace.get_current_span().get_span_context()` into log lines enables:

   a) Automatic forwarding of logs to the trace backend
   b) Log-to-trace correlation — given a log line's `trace_id`, an operator can jump directly to the matching trace in Tempo/Jaeger by looking up that trace ID; Grafana's "Derived fields" feature detects `trace_id` in Loki log lines and renders it as a clickable link to Tempo; without `trace_id` in log lines, correlating a specific error log to a specific trace on a system handling 1,000 req/s requires guessing by timestamp
   c) Automatic sampling of traces that have associated log lines
   d) Log aggregation across all services that share the same trace

4. Auto-instrumentation covers which operations automatically without code changes?

   a) All business logic and custom application operations
   b) Framework-level operations: HTTP server spans (Flask, Django, FastAPI routes), outbound HTTP calls (requests, httpx, urllib), database queries (SQLAlchemy, psycopg2, redis-py), and messaging (Kafka, RabbitMQ clients) — the instrumentation works by wrapping library calls at import time using Python's import hook mechanism; business-specific spans ("validate order", "calculate discount", "check fraud score") still require manual `tracer.start_span()` calls because auto-instrumentation has no knowledge of application business logic
   c) Only the HTTP server entry point; all other spans require manual instrumentation
   d) Only instrumentation for the current service; downstream services require separate configuration

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the OpenTelemetry Python SDK, write a minimal Flask application (10–20 lines) with auto-instrumentation for Flask routes. Add a manual span for a "simulated database query" (a `time.sleep(0.1)` call). Export to the OTLP console exporter (which prints spans to stdout as JSON). Run the application, make a request, and analyse the JSON output: identify the trace ID, span IDs, parent-child relationships, duration, and attributes.
2. Research the OpenTelemetry Python SDK's context propagation. How does the SDK automatically propagate trace context between services when using the `requests` library? Write a minimal example of two Python services (service A calls service B via HTTP) where both are instrumented. Show that the trace ID is the same in both services' spans and that service B's span has service A's span ID as its `parent_span_id`.
3. The OpenTelemetry Python SDK supports creating metrics alongside traces. Using `opentelemetry.metrics`, create a counter for order creation attempts, a histogram for order processing latency, and an up-down counter for active order processing workers. Configure the metrics SDK to export via OTLP to the OTel Collector (which will forward to Prometheus remote write). How does OTel-based metric instrumentation compare to using the `prometheus_client` library directly?

## 13. Lesson summary

The OpenTelemetry SDK provides API, implementation, and exporters for traces, metrics, and logs. Auto-instrumentation patches frameworks (Flask, Express) and libraries (requests, SQLAlchemy) at import time — no code changes required. Manual spans add business-level context using `tracer.start_as_current_span()` as a context manager. Span attributes, events, and status enrich spans for debugging. Injecting `trace_id` from the current span context into every structured log line enables log-to-trace correlation. OTLP gRPC exports to the OTel Collector on port 4317; always use `BatchSpanProcessor` in production.

## 14. Further learning

- [OpenTelemetry Python documentation](https://opentelemetry.io/docs/languages/python/)
- [OpenTelemetry Node.js documentation](https://opentelemetry.io/docs/languages/js/)
- [OpenTelemetry auto-instrumentation for Python](https://opentelemetry.io/docs/zero-code/python/)
- [OpenTelemetry SDK resource attributes](https://opentelemetry.io/docs/languages/python/resources/)

---
id: C25-L21
title: "Continuous profiling and multi-signal investigation"
course: C25
module: C25-M7
lesson_number: 21
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

Metrics tell you a service is slow. Traces tell you which function is slow. Profiling tells you which line of code is consuming CPU or memory. Continuous profiling — collecting profiling data 24/7 in production without significant overhead — closes the final gap between "the trace shows a slow db.query span" and "line 142 of orders/repository.py allocates a new connection on every call instead of using the pool." This lesson introduces Grafana Pyroscope, the fourth telemetry signal (profiles), and the multi-signal investigation workflow that connects metrics, logs, traces, and profiles together.

## 2. Prerequisites

- C25-L04: PromQL
- C25-L13: OTel SDK instrumentation
- C25-L15: Trace backends (Tempo flame graphs)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain what a CPU flame graph shows and how to read it
2. Configure Grafana Alloy to continuously pull profiles from a Python service using Pyroscope
3. Connect a Tempo trace to a Pyroscope profile using trace-to-profile linking
4. Demonstrate the four-signal investigation workflow: metrics → logs → traces → profiles
5. Identify the difference between CPU profiling, memory profiling, and goroutine/thread profiling

## 4. Conceptual explanation

### The four telemetry signals

| Signal | What it measures | Granularity | Use case |
|---|---|---|---|
| Metrics | Aggregate statistics (rate, count, avg) | Service-level | "Is the service slow? How often?" |
| Logs | Discrete events with context | Request-level | "What happened at 14:03:22?" |
| Traces | Causal chain of spans across services | Request-level | "Which function took 2 seconds?" |
| Profiles | Code execution inside a single process | Line-level | "Which line of code uses 80% of CPU?" |

Profiles are the fourth signal. Without them, a trace can tell you that `db.query` took 1.8 seconds, but cannot tell you whether the slowness is in the SQL itself, in connection acquisition, in result serialisation, or in the Python ORM. Profiling answers that.

### Flame graphs

A flame graph visualises a stack trace sampled over time. The x-axis is time (or percentage of samples). The y-axis is the call stack depth. Each box is a function. The width of a box is proportional to how much time was spent in it (including time in its callees).

```
Reading a flame graph:
─────────────────────────────────────────────────────────
│           process_order (100%)                         │  ← root
├─────────────────────────────────┬──────────────────────┤
│    validate_order (35%)         │  get_inventory (60%) │
├────────────┬────────────────────┤                      │
│ parse_json │  check_fraud (28%) │  db.execute (58%)    │
│    (7%)    │                    │                      │
─────────────────────────────────────────────────────────

Finding hotspots: look for WIDE boxes in the MIDDLE of the graph.
db.execute is 58% of the total time — this is the hotspot.
```

### Grafana Pyroscope

Pyroscope is a continuous profiling backend compatible with the OTel profiling standard. Profiles are stored as time series of flame graph data and can be queried with ProfileQL.

**Pyroscope architecture:**
1. A profiling agent (or the application itself via Pyroscope SDK) samples the call stack at ~100 samples/second
2. Profiles are pushed to Pyroscope server
3. Grafana queries Pyroscope using the Grafana Pyroscope data source
4. The Grafana Traces to Profiles integration links Tempo trace spans to the corresponding Pyroscope profile by time and service name

### Alloy profiling configuration

Grafana Alloy can scrape pprof endpoints from Go, Python (using `py-spy` or `austin`), and Java applications.

```river
// alloy-profiling.river

// Python profiling via Pyroscope SDK push
// (Applications push profiles using the Pyroscope SDK)

// Go pprof pull via Alloy
pyroscope.scrape "orders_api_pprof" {
  targets = [{
    __address__ = "orders-api:6060",
    service_name = "orders-api",
  }]
  forward_to = [pyroscope.write.pyroscope_server.receiver]

  profiling_config {
    profile.memory { enabled = true }
    profile.block   { enabled = true }
    profile.goroutine { enabled = true }
    profile.mutex   { enabled = true }
    profile.process_cpu {
      enabled = true
      delta   = true
    }
  }
}

pyroscope.write "pyroscope_server" {
  endpoint {
    url = "http://pyroscope:4040"
  }
}
```

### Python profiling with the Pyroscope SDK

```python
# requirements.txt: pyroscope-io

import pyroscope

pyroscope.configure(
    application_name = "orders-api",
    server_address   = "http://pyroscope:4040",
    tags             = {
        "region": os.environ.get("REGION", "unknown"),
        "version": os.environ.get("APP_VERSION", "unknown"),
    }
)

# The Pyroscope SDK samples the call stack in a background thread.
# No code changes are needed beyond the configure() call.
# CPU usage overhead: approximately 1-2% at 100 samples/second.
```

### Trace-to-profile linking (Tempo + Pyroscope)

Grafana Tempo can embed a link from a trace span to the corresponding Pyroscope profile. When you click a slow span in the Tempo flame graph, Grafana opens the Pyroscope CPU flame graph for that service at the same point in time.

```yaml
# Tempo configuration for trace-to-profile
# tempo.yml
query_frontend:
  search:
    duration_slo: 5s
    throughput_bytes_slo: 1073741824

storage:
  trace:
    backend: local
    local:
      path: /tmp/tempo/blocks

# Grafana data source: Pyroscope must be configured separately
# In Grafana UI: Administration → Data Sources → Add Pyroscope
# Then in Tempo data source: Trace to profiles → Pyroscope data source
```

### The four-signal investigation workflow

```
Step 1 — METRICS: orders-api p99 latency = 3.2s (PromQL alert fired)
Step 2 — LOGS: LogQL finds error "db pool exhausted" at 14:03:22
Step 3 — TRACES: Tempo shows db.acquire_connection span = 2.9s within process_order trace
Step 4 — PROFILES: Pyroscope flame graph at 14:03:22 shows:
  - 92% of CPU in threading.Event.wait()  ← Python threads blocked waiting for a connection
  - Root cause: SQLAlchemy pool size=5, but 20 concurrent requests arrive simultaneously
  - Fix: increase pool_size to 25 or add connection pooling with PgBouncer
```

Without profiling, the investigation stops at step 3: "the db connection acquisition is slow." You'd guess at the fix. With profiling, you see exactly which function is blocked and why.

## 5. Architecture and working principles

```mermaid
graph TD
    APP["Orders-API\n(Python + Pyroscope SDK)"]
    PYR["Grafana Pyroscope\n(:4040)"]
    TEMPO["Grafana Tempo\n(traces)"]
    GF["Grafana\n(unified exploration)"]

    APP -->|"profile push\n(CPU flame graph)"| PYR
    APP -->|"trace spans\n(OTLP)"| TEMPO
    PYR --> GF
    TEMPO --> GF
    GF -->|"Traces to Profiles\nlinking"| PYR

    style PYR fill:#f4511e,color:#fff
```

## 6. Real-world engineering examples

**The connection pool mystery:** A team's trace showed their Python Flask service spending 2.8 seconds in `SQLAlchemy execute`. They added more database indexes, rewrote queries, and reduced result set sizes — no improvement. The profiling flame graph showed 94% of CPU time in `threading.Event.wait()` inside `sqlalchemy.pool.QueuePool.connect()`. The threads were not waiting for the query; they were waiting to acquire a connection from the pool. The pool had `pool_size=5` and `max_overflow=0`, but the Flask service handled 50 concurrent requests. 45 requests were queued waiting for one of 5 connections. Fix: `pool_size=20, max_overflow=10`. Latency immediately dropped from 2.8s to 40ms. The index investigation wasted 2 days.

**GC pauses visible in profiles:** A Java microservice had intermittent 500ms latency spikes every 30 minutes. Traces showed no slow spans — the latency spike appeared as a gap between spans. The Pyroscope profile showed 100% of threads in `java.lang.Thread.sleep` during the spike — which is a symptom of a Stop-The-World GC pause. The heap was sized at 512MB but the service was allocating 490MB regularly, triggering full GC. Fix: increase heap to 2GB (`-Xmx2g`). Spikes disappeared.

## 7. Technical demonstration

```bash
# Run Pyroscope server
# docker run -d -p 4040:4040 grafana/pyroscope:latest

# Python application with Pyroscope SDK
# pip install pyroscope-io

# Python code (see section 4 for full configure() call)

# Verify: open http://localhost:4040
# Should show profile data for "orders-api" after 30 seconds

# Query profiles via Pyroscope HTTP API
# curl 'http://localhost:4040/pyroscope/render?query=process_cpu:cpu:nanoseconds:cpu:nanoseconds{service_name="orders-api"}&from=now-5m&until=now&format=json'

# Grafana Pyroscope data source
# Type: Grafana Pyroscope
# URL: http://pyroscope:4040
```

## 8. Hands-on lab

**Lab C25-LAB21: Connect the four signals in Brewbase**

1. Add the Pyroscope SDK to the Brewbase orders-api Python service. Configure it to push profiles to a local Pyroscope instance.
2. Configure Grafana Alloy to also pull pprof profiles from any Go services in Brewbase (or add a simple Go pprof endpoint and scrape it).
3. Add the Pyroscope data source to Grafana. Navigate to Explore → Pyroscope and view the CPU flame graph for orders-api.
4. Inject an artificial bottleneck in the orders-api code (e.g., add `import time; time.sleep(0.1)` in the database query function). Generate load. Observe the flame graph and identify where the artificial sleep appears.
5. Configure trace-to-profile linking in the Tempo data source. Find a slow trace in Tempo, click through to the corresponding Pyroscope profile, and confirm the flame graph highlights the sleeping function.
6. Remove the artificial bottleneck and verify via the flame graph that the hotspot disappears.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Adding Pyroscope SDK but no labels/tags | All profiles are grouped together; cannot filter by version, environment, or region | Always add `tags={"version": ..., "region": ...}` to `pyroscope.configure()` |
| Enabling profiling in production with 1,000 samples/second | 1–5% CPU overhead, noticeable latency increase | Use 100 samples/second (the default); this provides sufficient flame graph resolution at <1% overhead |
| Expecting profiling to show the SQL query text | Profiling shows code execution, not database query content | Use traces (db.statement span attribute) for query text; profiles for the code path that called the query |
| pprof endpoint exposed on the public port | Security risk — exposes heap dumps and stack traces | Always expose pprof on a separate internal port or via localhost only |
| Flame graph looks flat (all one function) | The profiler is sampling the wrong thread | For Python, use `py-spy` or the Pyroscope Python SDK; standard `cProfile` does not sample from background threads |

## 10. Best practices

1. **Enable profiling on 10% of pods in production first** — if profiling causes unexpected overhead, the impact is bounded; scale to 100% once verified.
2. **Tag profiles with application version** — `version` as a tag allows before/after comparison when a new deployment changes the CPU profile.
3. **Keep pprof endpoints internal** — Go's default `net/http/pprof` registers on the default mux at `/debug/pprof`; if your service exposes port 8080 externally, make sure the pprof endpoint is on a separate internal port (e.g., 6060).
4. **Use continuous profiling for regression detection, not just incident response** — compare the CPU flame graph between the current and previous deployment to detect performance regressions before they appear in latency metrics.
5. **Connect profiles to deploys** — add a Grafana annotation when a new version deploys; if the flame graph changes shape at the same time as the annotation, you've found the regression.

## 11. Knowledge check

1. What does the width of a function box in a CPU flame graph represent?

   a) The number of lines of code in the function
   b) The percentage of CPU samples in which that function appeared on the call stack — wider boxes are hotter code paths; a function that appears in 60% of all CPU samples takes 60% of CPU time (including time spent in functions it calls); finding the widest box in the middle of the graph (not the root or leaf level) identifies the hotspot; the x-axis has no time ordering — functions at the same horizontal position are not related; only width (frequency) matters
   c) The number of times the function was called per second
   d) The memory allocated by the function

2. The Pyroscope SDK's continuous profiling differs from standard profiling tools like `cProfile` in that:

   a) `cProfile` runs only in production; Pyroscope SDK runs only in development
   b) Pyroscope SDK uses statistical sampling (100 stack samples/second) with very low overhead (~1%), runs continuously in a background thread without instrumenting every function call, and pushes profiles to a central server for historical storage and querying; `cProfile` instruments every function call, adds 10–30% overhead, and writes results to a local file; `cProfile` is suitable for development profiling but cannot run continuously in production without significant impact
   c) `cProfile` is for CPU profiling; Pyroscope SDK is for memory profiling only
   d) Pyroscope SDK requires recompiling the Python interpreter with profiling hooks

3. Trace-to-profile linking in Grafana works by:

   a) Embedding the full profile data inside the trace span attributes
   b) Using the service name and timestamp as a join key: when you click a slow span in Tempo, Grafana queries Pyroscope for the CPU flame graph of that service during the time window of the trace; both Tempo and Pyroscope must have data for the same service name and time range; the flame graph shows what the CPU was doing during the trace's execution, allowing you to identify which code path was responsible for the latency seen in the trace
   c) Using the trace_id to look up a profile that was specifically captured for that request
   d) Requiring the OTel Collector to forward all traces to Pyroscope

4. Why is a Stop-The-World GC pause not visible in distributed traces as a slow span?

   a) GC pauses happen only during application startup, before any traces are created
   b) During a Stop-The-World GC, all application threads are paused simultaneously — no code runs; the OTel SDK cannot create a span for a GC pause because the thread is frozen; from the trace's perspective, the gap between span A ending and span B starting appears as the instrumented code executing normally, with the wall-clock time between spans appearing longer than expected; the trace shows "span A ended at T, span B started at T+500ms" with no span in between; profiling captures this as 100% of threads in a sleep/wait state; looking at the CPU flame graph during the gap reveals the GC root
   c) GC pauses are traced automatically by the JVM; they appear as a GC span type
   d) GC pauses are too short to be captured by the OTel SDK's minimum span duration

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Implement a continuous profiling pipeline for Brewbase: add the Pyroscope Python SDK to orders-api, configure Alloy to scrape pprof from any Go services, deploy Pyroscope, configure the Grafana data source, and demonstrate a working trace-to-profile link. Document the overhead measurement: compare p99 latency with and without profiling enabled.
2. Write a "profiling runbook" for Brewbase: when to look at a profile during an incident (after which step in the investigation workflow), how to interpret the flame graph (what to look for when the trace shows a slow DB span vs. a slow in-process span), and how to generate a point-in-time profile on demand using the Pyroscope HTTP API or Alloy.
3. Research eBPF-based profiling (e.g., Grafana Beyla, Parca, Cilium). How does eBPF profiling differ from SDK-based profiling? What are the advantages (no code changes, kernel-level visibility) and limitations (complex setup, kernel version requirements)? For Brewbase's Python + Go polyglot environment, which approach would you recommend and why?

## 13. Lesson summary

Profiling is the fourth telemetry signal, complementing metrics (what is slow), logs (what happened), and traces (which function is slow) with line-level code execution data. CPU flame graphs show which code path consumes CPU — wider boxes are hotter. Grafana Pyroscope stores continuous profile data as time series, queryable by service name, version, and time range. The Pyroscope Python SDK adds <1% CPU overhead at 100 samples/second. Trace-to-profile linking in Grafana connects a Tempo slow span to the Pyroscope flame graph at that timestamp, closing the investigation loop from "which span is slow" to "which line of code is slow." Connection pool exhaustion, GC pauses, and lock contention are classes of problems visible only in profiles, not in traces.

## 14. Further learning

- [Grafana Pyroscope documentation](https://grafana.com/docs/pyroscope/latest/)
- [Brendan Gregg — Flame Graphs](https://www.brendangregg.com/flamegraphs.html)
- [Grafana Beyla eBPF profiling](https://grafana.com/docs/beyla/latest/)
- [OpenTelemetry profiling signal](https://opentelemetry.io/docs/specs/otel/profiling/)

---
id: C25-L01
title: "The questions production asks, and the signals that answer them"
course: C25
module: C25-M1
lesson_number: 1
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 100
---

## 1. Lesson introduction

Before reaching for Prometheus or Grafana, an engineer must understand what questions they are trying to answer about a running system. This lesson starts with the five operational questions — is it up? is it slow? is it correct? what changed? who is affected? — and works backwards to the four telemetry signals (metrics, logs, traces, profiles) that answer them. It introduces the four golden signals and the RED and USE methods as structured frameworks for choosing what to measure.

## 2. Prerequisites

- C12-L13: HTTP observability basics
- C02-L12: Container logs and docker logs

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Distinguish monitoring (known failure modes) from observability (asking new questions of a running system)
2. Compare metrics, logs, traces, and profiles by cost, cardinality, retention, and the questions each answers
3. Apply the four golden signals, RED, and USE methods to decide what to measure for a service and a resource
4. Diagnose a simple Brewbase slowdown using only raw tools, and list what telemetry would have shortened the search

## 4. Conceptual explanation

### Monitoring versus observability

**Monitoring** answers questions you thought of in advance: "Is the CPU over 90%?" "Is the HTTP error rate above 5%?" You define the alert threshold, and the monitoring system tells you when it is exceeded. Monitoring works well for known failure modes.

**Observability** means you can ask arbitrary new questions about a running system using the data it emits — without deploying new code. If a new, unexpected failure mode appears, an observable system gives you the data to investigate it. The term comes from control theory: a system is observable if its internal state can be inferred from its outputs.

In practice: monitoring catches what you predicted; observability catches what you did not predict.

### The five operational questions

| Question | Signal that answers it best |
|---|---|
| Is it up? | Synthetic probe (blackbox), `up` metric |
| Is it slow? | Latency histogram (metrics), trace |
| Is it correct? | Error rate (metrics), structured logs |
| What changed? | Deployment annotations, audit log, event |
| Who is affected? | Trace with user/tenant context, structured log with user ID |

### The four telemetry signals

**Metrics:** Numerical measurements sampled over time. Each sample is a timestamp + value + label set. Low storage cost per sample; aggregated (you lose individual event detail). Great for dashboards, alerts, and trend analysis.

**Logs:** Time-stamped text or structured records of discrete events. High cardinality: every request, every error, every query can produce a log line. Rich detail but expensive to store and query at scale.

**Traces:** A trace follows a single request (or workflow) across multiple services. Composed of spans (units of work). Traces are sampled (usually 1-10% of requests). Answers "which service, which query, which hop made this request slow?"

**Profiles:** Snapshots of which code is running and how much CPU/memory it uses. Continuous profiling captures profiles automatically at low cost. Answers "which function in which service is burning CPU?"

| Signal | Storage cost | Cardinality | Best for |
|---|---|---|---|
| Metrics | Low (aggregated) | Label-bounded | Dashboards, alerts, SLOs |
| Logs | High | Unlimited | Debugging, audit, detail |
| Traces | Medium (sampled) | Per-request | Latency root cause |
| Profiles | Medium | Per code path | Performance tuning |

### The four golden signals

Coined by the Google SRE book, the four golden signals apply to any user-facing service:

1. **Latency:** How long requests take (distinguish successful from failed — slow failures are harder to debug)
2. **Traffic:** How many requests (requests per second, messages per second)
3. **Errors:** Rate of failed requests (HTTP 5xx, exception rate, business-level failures)
4. **Saturation:** How full the service is (CPU %, queue depth, connection pool usage)

If you can only measure four things, measure these.

### RED method (request-driven services)

For every microservice, track three metrics:
- **Rate:** Requests per second
- **Errors:** Failed requests per second
- **Duration:** Latency distribution (histogram)

RED applies to any service that processes requests: HTTP APIs, gRPC services, message consumers.

### USE method (resources)

For every resource (CPU, disk, network, memory), track:
- **Utilisation:** % of time the resource is busy
- **Saturation:** How much extra work is queued (runqueue length, disk I/O queue)
- **Errors:** Error events on the resource (disk I/O errors, dropped packets)

USE applies to infrastructure resources: hosts, disks, CPUs, network interfaces.

### White-box versus black-box monitoring

**White-box:** Instrumentation from inside the application (Prometheus client library, OpenTelemetry SDK). Rich, application-aware. Requires code changes (or agent injection).

**Black-box (synthetic):** Probe from outside (HTTP check, TCP check). Checks what a user experiences. Simpler; works without application changes. Limited detail.

Both are complementary: black-box detects "it's down from the outside"; white-box shows "why it's down".

### Telemetry pipeline stages

```
Application → Instrument → Collect → Process → Store → Query → Alert/Dashboard
```

Each stage has failure modes that this course addresses.

### First look at cardinality

**Cardinality** is the number of unique time series (metric name + label combination). A metric `http_requests_total{method, status, endpoint}` with 3 methods × 10 status codes × 100 endpoints = 3,000 series. Adding a `user_id` label with 1 million users → 3 billion series. Prometheus runs out of memory. Cardinality is the primary cost driver for metrics.

## 5. Architecture and working principles

```mermaid
graph TD
    APP["Brewbase application\n(orders-api, inventory-api, worker)"]
    METRICS["Metrics\n(Prometheus scrape\n/metrics endpoint)"]
    LOGS["Logs\n(stdout → Alloy → Loki)"]
    TRACES["Traces\n(OTel SDK → Collector → Jaeger/Tempo)"]
    PROFILES["Profiles\n(Pyroscope agent)"]
    DASHBOARD["Grafana\ndashboards + alerts"]

    APP --> METRICS
    APP --> LOGS
    APP --> TRACES
    APP --> PROFILES
    METRICS --> DASHBOARD
    LOGS --> DASHBOARD
    TRACES --> DASHBOARD
    PROFILES --> DASHBOARD

    style APP fill:#1565c0,color:#fff
    style DASHBOARD fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The monitoring that did not catch the new failure:** A team monitored CPU, memory, and HTTP error rate. A new failure mode appeared: orders were accepted (HTTP 200) but never processed (the queue consumer had stopped). The monitoring showed green. No CPU spike; no errors; no alert. An observable system with a "queue consumer lag" metric and a "oldest unprocessed order" metric would have caught it. Fix: measure business outcomes (orders processed per minute) not just technical signals.

**The trace that found the 3-second hidden query:** A site's p99 latency spiked to 3 seconds. Metrics showed the spike but not the cause. A trace of the slow request showed 2.9 seconds in a single PostgreSQL query that lacked an index on a foreign key added in the last deployment. Without tracing, the investigation took 4 hours; with tracing, the query was visible in the flame graph in 20 minutes.

**The cardinality bomb from a URL path label:** A developer added a Prometheus label `{path="/orders/ORDER_ID_12345"}` where the path included the order ID. One label value per unique order ID: millions of series. Prometheus crashed with OOM 6 hours after the deployment. Fix: normalise paths in the instrumentation (`/orders/{id}`) or at the Prometheus scrape relabelling stage.

## 7. Technical demonstration

```bash
# Flying blind: investigate Brewbase without telemetry

# Check if orders-api is responding
curl -s -o /dev/null -w "%{http_code} in %{time_total}s\n" http://localhost:8080/health

# Check resource use
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}"

# See raw metrics text format
curl -s http://localhost:8080/metrics | grep -E "^(# HELP|# TYPE|http_requests)" | head -20

# Check application logs
docker logs brewbase_orders-api_1 --since 5m 2>&1 | tail -20

# Try to find which endpoint is slow
time curl -s -o /dev/null http://localhost:8080/api/orders
time curl -s -o /dev/null http://localhost:8081/api/inventory

# What could telemetry tell us faster?
# 1. A latency histogram per endpoint would show the slow endpoint immediately
# 2. A trace would show which internal call (DB, queue, external service) is slow
# 3. A log with structured fields (endpoint, latency_ms) would narrow it to a request
```

## 8. Hands-on lab

**Lab C25-LAB01: Flying blind — investigate Brewbase with curl, docker stats and raw logs**

Start Brewbase on Compose with `INVENTORY_LATENCY_MS=500` set, reproduce a slow order with `curl` timing, and try to find the slow component using only `docker stats`, `docker logs` and the raw `/metrics` text. 

**Success criteria:**
- Written diagnosis naming the slow component (inventory-api) and approximate latency
- A list of five specific telemetry signals that would have found the same answer faster (e.g., "a latency histogram per service with a p99 panel in Grafana")
- Evidence of `time curl` output showing the slow endpoint

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Treating monitoring and observability as synonyms | Build alert-only systems; unknown-unknowns go undetected | Design for both: define known alert conditions AND preserve raw signal data for ad hoc queries |
| Measuring only technical metrics | Miss business failures (order never processed, payment silently rejected) | Add at least one business outcome metric per service (orders placed, orders failed) |
| Adding high-cardinality labels | Cardinality explosion → OOM → loss of monitoring | Never use user IDs, order IDs, raw URL paths as label values; normalise or aggregate instead |
| Using only black-box monitoring | Misses internal failures (slow queries, connection pool exhaustion) that look fine externally | Combine black-box (synthetic probes) with white-box (application instrumentation) |

## 10. Best practices

1. **Start with questions, not tools** — before installing Prometheus, write down the five questions you need to answer about your system; the answers determine what metrics, logs, and traces you need.
2. **Measure RED for every service, USE for every resource** — these two methods together cover the most common failure modes with the least instrumentation.
3. **Keep cardinality in mind from day one** — a metric defined with a user ID label is not fixable without changing the client code and losing historical data; design label sets before instrumenting.
4. **Instrument business outcomes, not just technical signals** — a service that returns HTTP 200 for rejected orders looks healthy to technical monitoring but is failing users.
5. **The telemetry pipeline is itself a system that can fail** — a broken Prometheus scrape or a full Loki disk means you are flying blind; monitor your monitoring (meta-monitoring).

## 11. Knowledge check

1. Observability differs from monitoring in that:
   a) Observability is more expensive to implement
   b) Observability means the system emits enough data that you can answer new, unexpected questions about its internal state without deploying new instrumentation code; monitoring means you have defined specific known failure conditions and are alerted when they are exceeded; a well-monitored system catches predicted failures; an observable system also supports investigation of unpredicted failures using raw telemetry data
   c) Observability only applies to microservices; monitoring is for monoliths
   d) Observability eliminates the need for alerting

2. The RED method (Rate, Errors, Duration) applies to:
   a) Infrastructure resources only (CPUs, disks, memory)
   b) Request-driven services (HTTP APIs, gRPC services, message queue consumers) — for each such service, track requests per second (Rate), failed requests per second (Errors), and latency distribution (Duration, typically as a histogram); RED maps directly to the user experience: a user cares how fast their request was, whether it succeeded, and whether the service is overloaded
   c) Database monitoring only
   d) Kubernetes pods only

3. A counter metric with labels `{service, endpoint, user_id}` is problematic because:
   a) Counters cannot have multiple labels
   b) The `user_id` label has cardinality proportional to the number of unique users (potentially millions); each unique combination of service + endpoint + user_id creates a separate time series; Prometheus stores each series in memory; a large enough user base causes Prometheus to run out of memory and crash; this is a cardinality bomb
   c) Counters should not be labelled by endpoint
   d) The metric name must include the label values

4. The difference between white-box and black-box monitoring is:
   a) White-box is more expensive than black-box
   b) White-box monitoring instruments the application from inside (using a Prometheus client library or OpenTelemetry SDK) to expose internal state (queue depth, cache hit rate, database connection count); black-box monitoring probes the system from outside, as a user would (HTTP status check, TCP port check), without knowledge of internal state; both are necessary: black-box catches "users cannot reach the service"; white-box shows "why they cannot"
   c) Black-box requires application code changes; white-box does not
   d) White-box monitoring is only available for open-source applications

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. For each of the four Brewbase services (orders-api, inventory-api, worker, gateway), define a minimum instrumentation plan using the RED and USE methods: list the specific metric names you would create (following the Prometheus naming convention `service_operation_unit_total`), the labels for each metric, and which operational question each metric answers.
2. Research Google's Site Reliability Engineering book (Chapter 6: Monitoring Distributed Systems). What are the four golden signals? How do they differ from the USE method? In what situations would you apply USE instead of or in addition to RED? Write a 2-paragraph comparison.
3. Choose any publicly observable web service (a public API, a website with a status page, your own application). Using only `curl`, `time`, and `jq`: (a) measure response time for 10 requests, (b) calculate the min, max, and mean latency, (c) identify any errors. What could a Prometheus histogram + Grafana dashboard tell you that this manual approach cannot?

## 13. Lesson summary

Monitoring answers known questions; observability supports unknown-unknowns investigation. The four telemetry signals — metrics, logs, traces, and profiles — differ in cost, cardinality, and the questions they answer best. The four golden signals (latency, traffic, errors, saturation) and the RED/USE methods provide a systematic framework for deciding what to measure. Cardinality is the primary cost driver for metrics: label values must be bounded, never user IDs or raw request paths. Black-box and white-box monitoring are complementary. The telemetry pipeline itself can fail and must be monitored.

## 14. Further learning

- [Google SRE Book — Chapter 6: Monitoring Distributed Systems](https://sre.google/sre-book/monitoring-distributed-systems/)
- [Brendan Gregg — USE Method](https://www.brendangregg.com/usemethod.html)
- [Tom Wilkie — RED Method](https://grafana.com/blog/2018/08/02/the-red-method-how-to-instrument-your-services/)
- [OpenTelemetry concepts](https://opentelemetry.io/docs/concepts/)

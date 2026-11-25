---
id: C25-L09
title: "Log pipelines: collect, parse, enrich, route and retain"
course: C25
module: C25-M4
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

Logs are the highest-cardinality telemetry signal. Getting them from application stdout through a pipeline into a queryable store requires decisions at every stage: how to collect, how to parse, what to enrich, where to route, and how long to retain. This lesson covers each stage of a log pipeline systematically, with Grafana Alloy and Loki as the primary stack but OpenSearch covered as an alternative (L11).

## 2. Prerequisites

- C25-L02: Telemetry data models
- C02-L12: Container logs and docker logs

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the five stages of a log pipeline and the failure modes at each stage
2. Choose a collection strategy (sidecar, daemonset, or Alloy agent) for different environments
3. Write a parsing pipeline that extracts structured fields from JSON and nginx access logs
4. Apply log enrichment (Kubernetes metadata, host labels, severity normalisation)
5. Design a retention policy that balances query needs with storage cost

## 4. Conceptual explanation

### The five pipeline stages

```
Application → [1] Collect → [2] Parse → [3] Enrich → [4] Route → [5] Store/Retain
```

**Stage 1: Collect** — Where do logs originate?

- **Container stdout/stderr:** Docker/containerd write container logs to files in `/var/log/containers/` (Kubernetes) or JSON files managed by the Docker daemon. A collector (Alloy, Fluent Bit) tails these files.
- **Systemd journal:** Linux services managed by systemd write to the journal. Alloy/Fluent Bit can read the journal directly.
- **Syslog:** Network devices, legacy applications, and many Linux daemons emit syslog (UDP/TCP 514 or 601).
- **Windows Event Log:** Windows Server logs via the Windows Event Log API (windows_exporter textfile or Alloy Windows component).
- **Files:** Log files written to disk by applications that do not log to stdout.

**Stage 2: Parse** — Extract structured fields

Raw log lines are usually either:
- **Already structured (JSON):** Extract fields directly from the JSON object
- **Unstructured text:** Apply regex or grok patterns to extract fields

For nginx access log format (`$remote_addr - $remote_user [$time_local] "$request" $status $body_bytes_sent`):
```
Regex pattern:
^(?P<remote_addr>\S+) - (?P<remote_user>\S+) \[(?P<time_local>[^\]]+)\] "(?P<request>[^"]+)" (?P<status>\d+) (?P<body_bytes_sent>\d+)
```

For JSON logs, the parser simply unmarshals the JSON object — no regex needed.

**Stage 3: Enrich** — Add context

Add labels or fields that the application does not emit itself:
- Kubernetes pod name, namespace, container name (from Kubernetes API or Alloy's `discovery.kubernetes`)
- Hostname and datacenter from the host's configuration
- Severity normalisation (some apps emit `WARNING`, others `WARN`, others `warn` — standardise to lowercase levels)
- GeoIP lookup for client IP (optional, expensive)

**Stage 4: Route** — Send to the right destination

Different log types often go to different destinations:
- Application logs → Loki (for correlation with metrics and traces)
- Audit logs → an immutable store (OpenSearch with index immutability, or S3 Object Lock)
- Security events → SIEM (Splunk, OpenSearch Security Analytics)
- Short-retention debug logs → Loki with a short-retention policy

**Stage 5: Store and retain** — How long to keep logs

| Log type | Typical retention | Rationale |
|---|---|---|
| Application debug | 7 days | High volume; rarely needed after the incident closes |
| Application info | 30 days | Needed for incident retrospectives |
| Audit / access | 1–3 years | Compliance (GDPR, SOC 2, PCI DSS) |
| Security events | 1–7 years | SIEM requirements, breach investigation |
| Infrastructure | 30–90 days | Operational investigations |

### Collection patterns

**Sidecar:** One log collector container per application pod. Full isolation; high overhead for large clusters.

**DaemonSet:** One log collector pod per Kubernetes node. Shares cost across all pods on the node; standard pattern for Kubernetes.

**Alloy agent:** A single Grafana Alloy agent per host. Collects metrics AND logs AND traces from the same agent. Reduces agent sprawl.

**Push from application:** The application sends logs directly to Loki via the Loki HTTP push API. Simple; no agent needed. Tight coupling to Loki.

### Cardinality in logs

Unlike metrics, logs do not have cardinality in the same sense. However, Loki indexes **labels**, not log line content. Labels in Loki are used to select which log streams to query — analogous to metric labels in Prometheus. High-cardinality Loki labels (pod name with many pods, user ID) make the label index large and slow queries.

Loki best practice: use low-cardinality labels (`job`, `namespace`, `container`, `level`). High-cardinality data (order ID, user ID, trace ID) goes inside the log line, not in a Loki label.

### Log levels and when to use them

| Level | Use for |
|---|---|
| `trace` | Extremely verbose; function entry/exit (disabled in production) |
| `debug` | Developer diagnostics (disabled in production unless actively debugging) |
| `info` | Normal business events (order created, user logged in) |
| `warn` | Unexpected but recoverable state (cache miss, slow query, retry) |
| `error` | Failed operation that affects a user request |
| `fatal` / `critical` | Service is unable to continue; about to crash |

## 5. Architecture and working principles

```mermaid
graph TD
    APP["Application\n(structured JSON stdout)"]
    FILE["Container log files\n(/var/log/containers/)"]
    ALLOY["Grafana Alloy agent\n(collect + parse + enrich)"]
    LOKI["Loki 3\n(log store)"]
    OPENSEARCH["OpenSearch 2.x\n(audit / security)"]
    GRAFANA["Grafana\n(LogQL queries)"]

    APP --> FILE
    FILE -->|"file tail"| ALLOY
    ALLOY -->|"JSON parse + k8s labels"| LOKI
    ALLOY -->|"audit log route"| OPENSEARCH
    LOKI --> GRAFANA

    style ALLOY fill:#1565c0,color:#fff
    style LOKI fill:#e65100,color:#fff
    style GRAFANA fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The JSON parse failure that went unnoticed:** An application switched from plain text to JSON logging but the logger had a bug: on error, it emitted a plain text panic trace instead of JSON. The log pipeline's JSON parser failed silently for those lines, dropping them. The error messages never appeared in Loki. The team discovered the issue only when debugging a production incident and finding the panic missing from logs. Fix: always check the pipeline's parse error rate metric (Alloy/Fluent Bit expose this); alert when it rises above zero.

**The audit log that proved innocent:** A GDPR audit required proof that a specific user's data was not accessed during a 6-month window. The team had audit logs in OpenSearch going back 2 years with immutable index settings. The query found no access events for that user in the window. Without the long-retention audit log, the team could not have provided the evidence and would have faced a compliance finding.

**The cardinality bomb in Loki:** A team added `pod_name` as a Loki label. With 1,500 pods in the cluster, Loki's label index held 1,500 entries for `pod_name` alone. Each log stream needed its own index entry. Loki's memory use spiked and queries slowed. Fix: remove `pod_name` from labels; include it as a parsed log field instead (available via `| json | pod_name="xyz"` in LogQL).

## 7. Technical demonstration

```bash
# Examine raw container log file format
sudo cat /var/log/containers/brewbase_orders-api*.log | head -3

# A Docker JSON container log line looks like:
# {"log":"{\"timestamp\":\"2026-11-24T10:00:00Z\",\"level\":\"info\",...}\n","stream":"stdout","time":"..."}

# Two layers of JSON: outer Docker log format, inner application JSON

# Simulate what Alloy does: extract both layers
echo '{"log":"{\"level\":\"info\",\"message\":\"order created\",\"order_id\":\"ORD-001\"}","stream":"stdout","time":"2026-11-24T10:00:00Z"}' \
  | python3 -c "
import sys,json
for line in sys.stdin:
    outer = json.loads(line)
    inner = json.loads(outer['log'])
    print(json.dumps({'stream': outer['stream'], **inner}, indent=2))
"

# Check how much disk space logs are using
du -sh /var/log/containers/

# Count log lines per container (last 24h)
# (In a real system, this query runs in Loki LogQL)
# count_over_time({job="brewbase"}[24h])
```

## 8. Hands-on lab

**Lab C25-LAB09: Design and document the Brewbase log pipeline**

1. Write a log pipeline design document for Brewbase covering all five stages.
2. For the parse stage: write the regex pattern to extract fields from an nginx access log line, and describe the JSON parse rules for Brewbase's structured JSON log format.
3. For the enrich stage: list 5 labels you would add (not in the application logs themselves) and their source (hostname from `/etc/hostname`, container name from Docker label, etc.).
4. For the route stage: define two destinations (Loki for application logs, a second destination for audit logs) and the routing condition.
5. For the retention stage: define retention policies for three log types (debug, info, audit) with business justification.
6. Identify two pipeline failure modes and describe the monitoring you would add to detect each (e.g., parse error rate, pipeline backpressure).

**Success criteria:**
- Design document covers all five stages
- Regex pattern correctly extracts at least 5 fields from an nginx access log line
- Retention policies are justified by compliance or operational requirements
- Two monitoring conditions are specific (what metric to alert on, what threshold)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using high-cardinality labels in Loki | Large label index; slow queries; excessive memory | Use low-cardinality labels; put high-cardinality data inside log lines |
| Silent parse failures | Error logs disappear from Loki | Monitor the collector's parse error metric; alert when it rises above 0 for more than 5 minutes |
| No retention policy | Storage fills indefinitely | Define retention at the Loki stream level and enforce it |
| Collecting all logs at debug level in production | 100× log volume; enormous storage cost | Set `info` as the default production log level; enable `debug` only for specific services when actively debugging |
| Not including `trace_id` in log lines | Cannot correlate logs with traces | Inject `trace_id` and `span_id` from the OTel SDK context into every structured log line |

## 10. Best practices

1. **Log structured JSON from day one** — retrofitting JSON logging onto an application with millions of plain text log lines in production is expensive; the parse rule set for unstructured logs is brittle and breaks on format changes.
2. **Keep Loki labels low-cardinality** — `job`, `namespace`, `container`, `level`, `env`; never pod ID, order ID, user ID, or trace ID as labels.
3. **Monitor your log pipeline** — the pipeline has its own metrics (throughput, parse error rate, backpressure, write latency); alert on any pipeline component that is dropping or erroring on log lines.
4. **Separate retention policies by log type** — debug logs at 7 days; audit logs at 2+ years; use Loki's per-stream retention configuration or separate Loki instances.
5. **Include `trace_id` in every request log line** — this single field enables jumping from a Grafana Explore log query directly to the matching trace in Tempo.

## 11. Knowledge check

1. High-cardinality Loki labels (such as `pod_name` with 1,500 unique values) are problematic because:

   a) Loki cannot store more than 1,000 unique label values
   b) Loki indexes labels to enable fast stream selection; each unique label combination creates a separate log stream with its own index entry and chunk; a high-cardinality label like `pod_name` with 1,500 values creates 1,500 separate streams, consuming significant memory in Loki's indexer and slowing label queries; the correct approach is to keep pod-level identification inside the log line body (available via LogQL `| json | pod_name="xyz"`) where it does not inflate the index
   c) High-cardinality labels prevent retention policies from applying
   d) Loki does not support label values longer than 64 characters

2. The "enrich" stage of a log pipeline typically adds:

   a) Authentication tokens for secure log delivery
   b) Context that the application does not emit itself — for Kubernetes workloads, this includes namespace, pod name, container name, and node name from the Kubernetes API; for all systems, it may include hostname, datacenter label, environment tag, and severity normalisation (converting `WARNING` to `warn` to match other services); enrichment happens in the collector (Alloy, Fluent Bit) before the logs reach the store; without enrichment, logs from different services cannot be filtered by namespace or environment in Loki
   c) Timestamps from the collection agent's clock
   d) Encryption for PII fields

3. A log retention policy of 7 days for debug-level logs versus 2 years for audit logs reflects:

   a) A technical limitation of Loki's storage
   b) The different operational and compliance purposes of each log type — debug logs are high-volume (potentially 100× more than info logs) and are valuable only during active debugging, rarely needed more than a week after an issue is resolved; keeping them longer wastes storage without benefit; audit logs document user data access, administrative actions, and system changes; compliance frameworks (GDPR, SOC 2, PCI DSS) typically require audit log retention of 1–3 years; the cost of a compliance audit failure far exceeds the cost of extended audit log storage
   c) Debug logs are compressed and therefore take less space long-term
   d) Loki automatically deletes debug logs after 7 days

4. Injecting `trace_id` as a field in every structured log line enables:

   a) Automatic trace sampling based on log volume
   b) Correlation between a log entry and its corresponding distributed trace — an operator investigating a slow order can find the log line for that order (`| json | order_id="ORD-001"`), read the `trace_id` field, and jump directly to the matching trace in Tempo/Jaeger to see the full call chain, database query times, and queue latency; without `trace_id` in logs, correlating a specific log event to a specific trace requires guessing based on timestamp, which is imprecise on high-traffic systems
   c) Log aggregation across multiple Loki instances
   d) Automatic alert creation when errors appear in logs

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a grok pattern (or regex) for the Apache Combined Log Format: `%h %l %u %t "%r" %>s %b "%{Referer}i" "%{User-agent}i"`. Test it against three sample log lines (one successful, one 404, one 500). List the extracted fields.
2. For the Brewbase worker service (which processes background jobs), define the structured log schema: list all required and optional fields, the log level for each type of event (job started, job completed, job failed, retry, deadletter), and any PII fields that require redaction. Explain the trade-off between log verbosity and storage cost for a worker that processes 100,000 jobs per day.
3. Research Loki's per-stream retention configuration (`retention_period` in `limits_config`). How do you set different retention periods for logs from different streams (e.g., 7 days for `{level="debug"}` and 90 days for `{level="info"}`). Write the Loki `limits_config` YAML that implements the retention policies you designed in the lab.

## 13. Lesson summary

Log pipelines have five stages: collect (tail files, read journal, receive syslog), parse (JSON or regex), enrich (Kubernetes labels, host metadata, severity normalisation), route (application logs to Loki, audit logs to OpenSearch), and store with retention policies. Loki labels must be low-cardinality; high-cardinality data belongs in the log line body. Injecting `trace_id` into every log line enables log-to-trace correlation in Grafana. Debug-level logs need short retention (7 days); audit logs need long retention (1–3 years). The log pipeline itself needs monitoring for parse errors, backpressure, and write latency.

## 14. Further learning

- [Loki labels best practices](https://grafana.com/docs/loki/latest/best-practices/)
- [Grafana Alloy — log components](https://grafana.com/docs/alloy/latest/reference/components/loki/)
- [Fluent Bit documentation](https://docs.fluentbit.io/manual/)
- [Structured Logging (Google Cloud)](https://cloud.google.com/logging/docs/structured-logging)

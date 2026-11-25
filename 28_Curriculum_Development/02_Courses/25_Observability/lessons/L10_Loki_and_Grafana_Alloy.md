---
id: C25-L10
title: "Loki and Grafana Alloy"
course: C25
module: C25-M4
lesson_number: 10
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Loki is a horizontally scalable log aggregation system designed for Grafana. It indexes labels (not log content) to keep costs low and uses object storage for log chunks. Grafana Alloy is the OpenTelemetry-native collector that replaces Promtail. This lesson deploys a single-node Loki 3 with filesystem storage, configures Alloy to tail Docker container logs, parse structured JSON, and ship to Loki, then introduces LogQL — the Loki query language.

## 2. Prerequisites

- C25-L09: Log pipeline concepts
- C25-L07: Grafana dashboards

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy Loki 3 with filesystem storage using the single-binary mode
2. Configure Grafana Alloy to collect Docker container logs, parse JSON, and ship to Loki
3. Write LogQL queries: stream selectors, filter expressions, format parsers, metric queries
4. Build a Grafana Logs panel that shows Brewbase application logs filtered by level and service
5. Correlate a log line to a Prometheus metric using the same timestamp

## 4. Conceptual explanation

### Loki architecture (single-binary mode)

In single-binary mode, all Loki components run in one process. For production at scale, components split into separate services. For this course, single-binary with filesystem storage is used (MinIO community edition is deprecated per DEP-55 — do not use it; use the filesystem).

**Components (all in one binary for local/dev):**
- **Distributor:** Receives log pushes; validates and distributes to ingesters
- **Ingester:** Writes log chunks to object store; holds the recent streams in memory
- **Querier:** Queries the store for log data; merges results
- **Query frontend:** Splits queries; queues; caches results
- **Index gateway:** Stores the stream label index
- **Compactor:** Merges small chunks; enforces retention

**Storage:**
- **Chunks:** Raw compressed log data (stored in object storage or filesystem)
- **Index:** Label-to-chunk mapping (stored in `tsdb` format on filesystem in Loki 3)

### Loki 3 single-binary configuration

```yaml
# loki/loki.yml
auth_enabled: false

server:
  http_listen_port: 3100
  grpc_listen_port: 9096
  log_level: warn

common:
  instance_addr: 127.0.0.1
  path_prefix: /loki
  storage:
    filesystem:
      chunks_directory: /loki/chunks
      rules_directory: /loki/rules
  replication_factor: 1
  ring:
    kvstore:
      store: inmemory

schema_config:
  configs:
    - from: 2024-01-01
      store: tsdb
      object_store: filesystem
      schema: v13
      index:
        prefix: index_
        period: 24h

limits_config:
  allow_structured_metadata: true
  volume_enabled: true
  retention_period: 744h   # 31 days

compactor:
  working_directory: /loki/compactor
  compaction_interval: 10m
  retention_enabled: true
  retention_delete_delay: 2h
  retention_delete_worker_count: 150
  delete_request_store: filesystem
```

### Grafana Alloy configuration

Alloy uses a River configuration language (similar to HCL). The pipeline components:

1. `discovery.docker` — Discovers running containers
2. `loki.source.docker` — Tails Docker container log files
3. `loki.process` — Applies parsing and enrichment stages
4. `loki.write` — Ships logs to Loki

```alloy
// alloy/config.alloy

// Discover Docker containers
discovery.docker "containers" {
  host = "unix:///var/run/docker.sock"
}

// Relabel Docker metadata to Loki labels
discovery.relabel "docker_labels" {
  targets = discovery.docker.containers.targets

  rule {
    source_labels = ["__meta_docker_container_name"]
    regex         = "/(.*)"
    target_label  = "container"
  }

  rule {
    source_labels = ["__meta_docker_compose_service"]
    target_label  = "service"
  }

  rule {
    source_labels = ["__meta_docker_compose_project"]
    target_label  = "project"
  }
}

// Collect logs from discovered containers
loki.source.docker "containers" {
  host       = "unix:///var/run/docker.sock"
  targets    = discovery.relabel.docker_labels.output
  forward_to = [loki.process.parse.receiver]
}

// Parse and enrich the log pipeline
loki.process "parse" {
  forward_to = [loki.write.loki.receiver]

  // Parse the outer Docker JSON wrapper
  stage.docker {}

  // Try to parse the inner log line as JSON
  stage.json {
    expressions = {
      level     = "level",
      message   = "message",
      trace_id  = "trace_id",
      span_id   = "span_id",
      order_id  = "order_id",
    }
  }

  // If 'level' was extracted, promote it to a Loki label
  stage.labels {
    values = {
      level = "",
    }
  }

  // Normalise log level values
  stage.replace {
    expression = "(WARNING)"
    replace    = "warn"
  }

  // Drop debug and trace logs in production
  stage.match {
    selector = "{level=~\"debug|trace\"}"
    action   = "drop"
  }

  // Add static labels
  stage.static_labels {
    values = {
      env = "dev",
    }
  }
}

// Write to Loki
loki.write "loki" {
  endpoint {
    url = "http://loki:3100/loki/api/v1/push"
  }
}

// Scrape Alloy's own metrics for Prometheus
prometheus.exporter.self "alloy" {}

prometheus.scrape "alloy_self" {
  targets    = prometheus.exporter.self.alloy.targets
  forward_to = [prometheus.remote_write.prometheus.receiver]
}

prometheus.remote_write "prometheus" {
  endpoint {
    url = "http://prometheus:9090/api/v1/write"
  }
}
```

### LogQL — Loki's query language

LogQL has two query types:

**Log queries:** Return log lines matching stream selectors and filters.

```logql
# All logs from orders-api
{service="orders-api"}

# Error logs only
{service="orders-api", level="error"}

# Filter by content (substring)
{service="orders-api"} |= "order created"

# Filter by content (regex)
{service="orders-api"} |~ "order_id=ORD-[0-9]+"

# Parse JSON fields and filter
{service="orders-api"} | json | duration_ms > 500

# Filter by trace_id
{project="brewbase"} | json | trace_id = "3e1d4c5a8b7f2c1d"

# Exclude health check noise
{service="orders-api"} != "/health"
```

**Metric queries:** Compute metrics from log data.

```logql
# Error rate per service (errors per minute)
sum by(service) (
  rate({project="brewbase", level="error"}[5m])
)

# Latency from log field (requires duration_ms field)
quantile_over_time(0.99,
  {service="orders-api"} | json | unwrap duration_ms [5m]
) by(service)

# Count of orders created per minute
sum(
  rate({service="orders-api"} |= "order created" [1m])
)
```

## 5. Architecture and working principles

```mermaid
graph LR
    DOCKER["Docker containers\n(stdout/stderr log files)"]
    ALLOY["Grafana Alloy\n(collect + parse + enrich + route)"]
    LOKI["Loki 3\n(single-binary, filesystem storage)"]
    GRAFANA["Grafana\n(LogQL + Explore)"]

    DOCKER -->|"file tail via\nDocker socket"| ALLOY
    ALLOY -->|"HTTP push\n/loki/api/v1/push"| LOKI
    LOKI --> GRAFANA

    style ALLOY fill:#1565c0,color:#fff
    style LOKI fill:#e65100,color:#fff
    style GRAFANA fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The Alloy pipeline that stopped silent parse failures:** A team had logs disappearing from Loki intermittently. Alloy's `loki.process` stage produced metrics: `loki_process_pipeline_duration_seconds_count` and `loki_process_dropped_lines_total`. The latter was non-zero. A `stage.match` with a misconfigured `action = "drop"` was dropping all log lines that matched a regex instead of only the ones intended. After monitoring `loki_process_dropped_lines_total` with an alert (`> 0` for 5 minutes), the team caught the misconfiguration within 10 minutes of the next config deploy.

**The LogQL query that found the order processing bug:** An order was reported stuck. The engineer searched Loki: `{service="worker"} | json | order_id = "ORD-20261124-0042"`. All log lines for that order appeared: "job started", "fetching inventory", then nothing. No "job completed" or "job failed". The last log showed the worker had tried to look up inventory for an item ID that did not exist. The inventory-api returned 404; the worker swallowed the error without logging it. Without the `order_id` as a searchable field in the structured log, the engineer would have had to grep all worker logs for the order ID manually.

## 7. Technical demonstration

```yaml
# docker-compose.loki.yml
version: "3.9"
services:
  loki:
    image: grafana/loki:3.0.0
    ports:
      - "3100:3100"
    volumes:
      - ./loki/loki.yml:/etc/loki/loki.yml:ro
      - loki_data:/loki
    command: -config.file=/etc/loki/loki.yml

  alloy:
    image: grafana/alloy:v1.3.0
    ports:
      - "12345:12345"   # Alloy UI
    volumes:
      - ./alloy/config.alloy:/etc/alloy/config.alloy:ro
      - /var/run/docker.sock:/var/run/docker.sock
    command: run --server.http.listen-addr=0.0.0.0:12345 /etc/alloy/config.alloy
    depends_on:
      - loki

volumes:
  loki_data:
```

```bash
# Start the stack
docker compose -f docker-compose.loki.yml up -d

# Check Loki is ready
curl -s http://localhost:3100/ready

# Check Loki ring (single-binary shows all components)
curl -s http://localhost:3100/ring | python3 -m json.tool

# Push a test log line to Loki manually
curl -s -X POST http://localhost:3100/loki/api/v1/push \
  -H "Content-Type: application/json" \
  -d '{
    "streams": [{
      "stream": {"service": "test", "level": "info"},
      "values": [
        ["'"$(date +%s)000000000"'", "{\"message\":\"test log line\",\"level\":\"info\"}"]
      ]
    }]
  }'

# Query Loki via API
curl -sG http://localhost:3100/loki/api/v1/query_range \
  --data-urlencode 'query={service="orders-api"}' \
  --data-urlencode "start=$(date -d '5 minutes ago' +%s)000000000" \
  --data-urlencode "end=$(date +%s)000000000" \
  | python3 -m json.tool | head -50

# Check Alloy status
curl -s http://localhost:12345/-/ready

# Check log ingestion metrics in Alloy
curl -s http://localhost:12345/metrics | grep loki_process_dropped
```

## 8. Hands-on lab

**Lab C25-LAB10: Deploy Loki + Alloy and query Brewbase logs**

1. Deploy Loki 3 (single-binary, filesystem storage) and Grafana Alloy using the Docker Compose stack above.
2. Configure Alloy to discover Brewbase containers via the Docker socket, parse their JSON logs, promote `level` to a Loki label, and drop debug/trace logs.
3. Verify logs are flowing into Loki by querying `{project="brewbase"}` in Grafana Explore.
4. Write three LogQL queries: (a) all error logs from orders-api in the last 15 minutes, (b) log lines where `duration_ms > 1000`, (c) rate of error log lines per service per minute.
5. Add a Logs panel to the Brewbase Grafana dashboard showing error logs from all services, filtered by the `$job` variable.
6. Add the Loki data source to Grafana with the "Derived fields" feature configured to extract `trace_id` from log lines and link to Tempo (placeholder URL for now).

**Success criteria:**
- Loki UI shows active ingesters
- Grafana Explore returns log lines from Brewbase containers
- Three LogQL queries return results
- Logs panel added to dashboard

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Alloy container does not have Docker socket mounted | Cannot discover containers; no logs collected | Mount `/var/run/docker.sock:/var/run/docker.sock` and ensure the alloy user has permission |
| Loki `schema_config` from date in the past | Schema mismatch on existing data | Set `from: 2024-01-01` or earlier; changing the schema date on existing data requires migration |
| `auth_enabled: true` without credentials configured | Alloy push returns 401 | For local/dev, set `auth_enabled: false`; for production, configure tenants and pass `X-Scope-OrgID` header |
| Pushing logs with timestamps in the past beyond ingestion window | Loki rejects the push | Loki's default `reject_old_samples_max_age` is 1 week; logs older than this are rejected |
| `stage.json` extracting a field that does not exist | No error; field is absent; label not set | Test parsing rules against real log samples in Alloy's UI (`http://localhost:12345`) |

## 10. Best practices

1. **Use filesystem storage for development; use object storage for production** — filesystem is simpler and appropriate for single-node development; production needs object storage (S3, GCS) for durability and scale.
2. **Deploy Alloy, not Promtail** — Promtail is deprecated; Alloy is the current collector and also handles metrics and traces.
3. **Keep Loki labels to 5–10 maximum** — `job`, `service`, `container`, `namespace`, `level`, `env`; avoid adding more without measuring the index growth.
4. **Enable structured metadata in Loki 3** — `allow_structured_metadata: true` allows storing high-cardinality data (like `trace_id`) as metadata attached to log entries rather than as index labels; query it with `{...} | metadata trace_id="xyz"`.
5. **Monitor Alloy's pipeline metrics** — `loki_process_dropped_lines_total`, `loki_write_sent_bytes_total`, and `loki_write_failed_entries_total` tell you if logs are being dropped or delivery is failing.

## 11. Knowledge check

1. Loki's index stores:

   a) The full content of all log lines for fast full-text search
   b) The mapping from log stream labels to the storage location of the corresponding log chunks — Loki's index is intentionally small because it only indexes labels, not log content; full-text search is performed by the querier, which decompresses and scans log chunks at query time; this design makes Loki cheaper than Elasticsearch/OpenSearch for log storage at the cost of slower unindexed full-text search
   c) Metric time series derived from log counts
   d) User authentication tokens for multi-tenant isolation

2. The Alloy `stage.docker {}` pipeline stage does:

   a) Discovers Docker containers to collect logs from
   b) Parses the outer Docker JSON log format — Docker wraps application stdout in a JSON envelope: `{"log": "...application log...", "stream": "stdout", "time": "...timestamp..."}` — the `stage.docker` stage unwraps this envelope, using the `time` field as the log timestamp and the `log` field as the log line to pass to the next stage; without this stage, the full Docker JSON envelope including the outer wrapper would be stored as the log line in Loki
   c) Sends logs to Docker's log driver
   d) Authenticates Alloy to the Docker daemon

3. The LogQL query `{service="orders-api"} | json | duration_ms > 500` returns:

   a) All log lines from orders-api regardless of content
   b) Log lines from the `service="orders-api"` stream where the JSON-parsed `duration_ms` field has a numeric value greater than 500 — `{service="orders-api"}` selects the stream, `| json` parses each log line as JSON extracting all fields, `| duration_ms > 500` filters to only lines where the extracted `duration_ms` value exceeds 500; this is a label filter applied to a parsed field, not to a Loki index label; it requires scanning log content but enables rich field-level filtering without creating high-cardinality Loki labels
   c) All log lines where the response time exceeded 500 seconds
   d) The count of requests slower than 500ms per minute

4. Loki structured metadata (`allow_structured_metadata: true`) allows:

   a) Storing metadata only for Kubernetes workloads
   b) Attaching high-cardinality key-value pairs to individual log entries without creating index labels — `trace_id` is the canonical example: it is unique per request (extremely high cardinality, impractical as an index label) but very useful for filtering when you are investigating a specific request; with structured metadata, you can query `{service="orders-api"} | metadata trace_id="abc123"` without paying the index cost of treating `trace_id` as a label; Loki 3 introduced structured metadata as a first-class feature
   c) Storing metric time series alongside log data in Loki
   d) Enabling full-text search indexing in Loki

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using LogQL metric queries, write an expression that computes the error rate per service (errors per minute) from log data alone, without using Prometheus metrics. How does this compare to computing the error rate from Prometheus `http_requests_total{status=~"5.."}[5m]`? When is each approach more reliable?
2. Alloy supports pipeline branching: logs can be forwarded to multiple receivers simultaneously using multiple `forward_to` entries. Write an Alloy pipeline that sends all logs to Loki AND sends only logs where `level="error"` to a second destination (use another `loki.write` component with a different tenant ID as a proxy for a separate system). How would you route security audit logs to a separate Loki tenant?
3. Loki's `limits_config` supports `retention_period` per tenant and per stream. Research Loki 3's retention configuration. Write a `limits_config` section that sets a global 30-day retention, overrides to 7 days for logs with `level=~"debug|trace"`, and overrides to 365 days for logs with `service="audit"`. What are the deployment requirements to enable per-stream retention in Loki?

## 13. Lesson summary

Loki 3 indexes only labels (not log content) for low-cost storage; chunks are stored compressed on the filesystem (dev) or object storage (production). Grafana Alloy replaces Promtail and handles collection, parsing (JSON and regex), enrichment, and routing. The Alloy pipeline stages — `stage.docker`, `stage.json`, `stage.labels`, `stage.match` — transform log lines before delivery. LogQL queries use stream selectors to choose streams and filter expressions to narrow log lines; metric queries compute rates and quantiles from log data. Structured metadata enables high-cardinality fields like `trace_id` without inflating the label index.

## 14. Further learning

- [Loki 3 documentation](https://grafana.com/docs/loki/latest/)
- [Grafana Alloy documentation](https://grafana.com/docs/alloy/latest/)
- [LogQL reference](https://grafana.com/docs/loki/latest/query/)
- [Loki best practices](https://grafana.com/docs/loki/latest/best-practices/)

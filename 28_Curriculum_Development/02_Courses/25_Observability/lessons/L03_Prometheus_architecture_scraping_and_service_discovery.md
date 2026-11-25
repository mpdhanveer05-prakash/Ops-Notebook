---
id: C25-L03
title: "Prometheus architecture, scraping and service discovery"
course: C25
module: C25-M2
lesson_number: 3
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 110
---

## 1. Lesson introduction

Prometheus 3 is the core metrics backend for this course. This lesson covers how Prometheus works from first principles: its pull model, the TSDB storage engine, the scrape loop, static and dynamic service discovery, the target lifecycle, and the two layers of relabelling. By the end you will have a working single-node Prometheus scraping Brewbase and three infrastructure exporters.

## 2. Prerequisites

- C25-L02: Telemetry data models
- C15-L01: Containers and Docker Compose basics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the Prometheus pull model and why it differs from push-based systems
2. Configure static scrape targets and file-based service discovery
3. Configure Docker Compose and Kubernetes (HTTP SD) service discovery
4. Apply `relabel_configs` to drop, replace, and add labels at scrape time
5. Use the Prometheus web UI to inspect target health and query raw metrics

## 4. Conceptual explanation

### Pull versus push

Prometheus **pulls** metrics from targets by HTTP GET to `/metrics`. This is the opposite of push-based systems (StatsD, InfluxDB line protocol) where the application sends data to a central endpoint.

Pull model advantages:
- Prometheus knows immediately if a target is down (scrape fails)
- No credentials stored in applications; applications just expose an endpoint
- Scrape interval is controlled centrally; no agent storm

Pull model limitations:
- Targets must be reachable from Prometheus (no NAT traversal without pushgateway)
- Short-lived jobs (batch jobs, CI scripts) cannot be scraped; use Pushgateway

### TSDB: Prometheus time series database

Prometheus stores samples in a local on-disk TSDB:
- Data is written to a **head block** (in memory + WAL)
- Every 2 hours the head is compacted into an immutable block on disk
- Each block is a directory containing chunks (compressed samples), an index, and metadata
- Default retention: 15 days (configurable with `--storage.tsdb.retention.time`)

TSDB is not designed for long-term storage. For retention beyond 15 days, use **remote write** to Thanos, Mimir, or Grafana Cloud.

### Scrape loop

Every `scrape_interval` (default 1m), Prometheus:
1. Resolves target addresses from service discovery
2. Sends `GET /metrics` with optional `Authorization` header
3. Parses the text exposition format
4. Applies metric relabelling (`metric_relabel_configs`)
5. Stores samples in TSDB

A scrape is **successful** if HTTP 200 is returned and the body parses. The special metric `up{job, instance}` is set to 1 on success, 0 on failure.

### Service discovery

Prometheus supports many service discovery mechanisms. For this course:

**`static_configs`:** Hardcoded list of targets. Simple; no automation.

**`file_sd_configs`:** Prometheus watches a JSON or YAML file. External automation writes to the file; Prometheus reloads automatically without restart.

**`docker_sd_configs`:** Prometheus connects to the Docker daemon socket and discovers running containers. Labels from container metadata are attached.

**`kubernetes_sd_configs`:** Prometheus discovers Kubernetes objects (pods, services, endpoints). Used in L16.

### Relabelling

Relabelling transforms labels before and after scraping. Two phases:

1. **`relabel_configs`** (before scrape): Drop targets, rename labels derived from service discovery metadata, inject extra labels.
2. **`metric_relabel_configs`** (after scrape): Drop metrics you do not want to store, rename metric labels.

Each rule specifies `source_labels`, a `regex`, and an `action` (`keep`, `drop`, `replace`, `labelmap`, `labeldrop`, `labelkeep`).

### prometheus.yml structure

```yaml
global:
  scrape_interval:     15s
  evaluation_interval: 15s
  external_labels:
    cluster: brewbase-dev

scrape_configs:
  - job_name: 'orders-api'
    static_configs:
      - targets: ['orders-api:8080']
        labels:
          env: dev

  - job_name: 'node-exporter'
    file_sd_configs:
      - files:
          - /etc/prometheus/targets/nodes/*.yaml
        refresh_interval: 30s
    relabel_configs:
      - source_labels: [__address__]
        target_label: instance
      - source_labels: [__meta_filepath_host]
        target_label: host
```

## 5. Architecture and working principles

```mermaid
graph TD
    PROM["Prometheus\n(pull)"]
    ORDERS["orders-api:8080\n/metrics"]
    INVENTORY["inventory-api:8081\n/metrics"]
    NODE["node-exporter:9100\n/metrics"]
    CADVISOR["cadvisor:8080\n/metrics"]
    PG["postgres-exporter:9187\n/metrics"]
    SD["service discovery\n(static / file / docker / k8s)"]
    TSDB[("TSDB\nlocal storage")]
    REMOTEWRITE["Remote write\n(Thanos/Mimir — optional)"]

    SD -->|"target list"| PROM
    PROM -->|"GET /metrics"| ORDERS
    PROM -->|"GET /metrics"| INVENTORY
    PROM -->|"GET /metrics"| NODE
    PROM -->|"GET /metrics"| CADVISOR
    PROM -->|"GET /metrics"| PG
    PROM --> TSDB
    TSDB -.->|"optional"| REMOTEWRITE

    style PROM fill:#e65100,color:#fff
    style TSDB fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The push storm:** A team replaced Prometheus with an in-house push-based metrics system. 400 services sent metrics every 10 seconds to a central endpoint. When the endpoint was briefly unavailable, all 400 services buffered metrics in memory. When the endpoint came back, all 400 hit it simultaneously with 2 minutes of buffered data. The endpoint fell over again. The retry loop repeated. Prometheus pull model avoids this: Prometheus scrapes at its own pace; a brief endpoint outage just results in a gap in the data, not a feedback storm.

**File-based service discovery for a bare-metal fleet:** A team managed 300 bare-metal nodes with no Kubernetes. They wrote a cron job that read from NetBox (the IPAM source of truth) and rewrote `/etc/prometheus/targets/nodes.yaml` every 5 minutes. When a node was decommissioned in NetBox, it disappeared from the Prometheus target list within 5 minutes without touching the Prometheus configuration. No Prometheus restarts required.

## 7. Technical demonstration

```yaml
# docker-compose.prometheus.yml
version: "3.9"
services:
  prometheus:
    image: prom/prometheus:v3.0.0
    volumes:
      - ./prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
      - '--storage.tsdb.retention.time=15d'
      - '--web.enable-lifecycle'
    ports:
      - "9090:9090"

  node-exporter:
    image: prom/node-exporter:v1.8.2
    network_mode: host
    pid: host
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro
    command:
      - '--path.procfs=/host/proc'
      - '--path.sysfs=/host/sys'
      - '--path.rootfs=/rootfs'
      - '--collector.filesystem.mount-points-exclude=^/(sys|proc|dev|host|etc)($$|/)'

  cadvisor:
    image: gcr.io/cadvisor/cadvisor:v0.49.1
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker/:/var/lib/docker:ro
    ports:
      - "8081:8080"

  postgres-exporter:
    image: prometheuscommunity/postgres-exporter:v0.15.0
    environment:
      DATA_SOURCE_NAME: "postgresql://postgres:password@postgres:5432/brewbase?sslmode=disable"
    ports:
      - "9187:9187"

volumes:
  prometheus_data:
```

```yaml
# prometheus/prometheus.yml
global:
  scrape_interval: 15s
  evaluation_interval: 15s
  external_labels:
    cluster: brewbase-dev
    environment: development

scrape_configs:
  - job_name: 'orders-api'
    static_configs:
      - targets: ['orders-api:8080']
        labels:
          service: orders-api
          team: platform

  - job_name: 'inventory-api'
    static_configs:
      - targets: ['inventory-api:8081']
        labels:
          service: inventory-api
          team: platform

  - job_name: 'node-exporter'
    static_configs:
      - targets: ['localhost:9100']

  - job_name: 'cadvisor'
    static_configs:
      - targets: ['cadvisor:8080']
    metric_relabel_configs:
      # Drop high-cardinality container metrics not needed
      - source_labels: [container_label_com_docker_compose_service]
        regex: ""
        action: drop

  - job_name: 'postgres-exporter'
    static_configs:
      - targets: ['postgres-exporter:9187']
```

```bash
# Reload Prometheus configuration without restart
# (requires --web.enable-lifecycle flag)
curl -X POST http://localhost:9090/-/reload

# Check all configured targets and their health
curl -s http://localhost:9090/api/v1/targets \
  | python3 -m json.tool | grep -A3 '"health"'

# Query the number of active targets
curl -s "http://localhost:9090/api/v1/targets?state=active" \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d['data']['activeTargets']),'active targets')"

# Check if orders-api is up
curl -s 'http://localhost:9090/api/v1/query?query=up{job="orders-api"}' \
  | python3 -m json.tool

# Confirm scrape duration
curl -s 'http://localhost:9090/api/v1/query?query=scrape_duration_seconds{job="orders-api"}' \
  | python3 -m json.tool
```

## 8. Hands-on lab

**Lab C25-LAB03: Deploy Prometheus 3 and scrape Brewbase**

1. Deploy the Docker Compose stack above with Prometheus, node-exporter, cAdvisor, and postgres-exporter.
2. Verify all four jobs show as `UP` in the Prometheus targets UI (`http://localhost:9090/targets`).
3. Write a `file_sd_configs` configuration that reads a YAML file listing two targets. Add the second target file and confirm Prometheus picks it up without a restart.
4. Add a `metric_relabel_configs` rule that drops all metrics matching `^go_` (Go runtime metrics) from orders-api.
5. Verify the drop rule by querying `{job="orders-api",__name__=~"go_.*"}` and confirming zero results.

**Success criteria:**
- Prometheus targets page shows 4 jobs, all UP
- File-based service discovery demonstrated with new target picked up without reload
- `go_` metrics absent from orders-api in TSDB after relabelling rule applied

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using `push_gateway` for every service | Pushgateway hides target-down status; `up` metric is always 1 for the pushgateway | Use Pushgateway only for batch/short-lived jobs; use direct scraping for long-running services |
| Scrape interval shorter than the scrape duration | Scrape queue backs up; partial data | Keep `scrape_interval` at minimum 15s; check `scrape_duration_seconds` |
| No retention limit set | TSDB fills disk and Prometheus crashes | Always set `--storage.tsdb.retention.time` or `--storage.tsdb.retention.size` |
| Missing `--web.enable-lifecycle` | Cannot reload configuration without restart | Add flag; use `curl -X POST /-/reload` after config changes |
| `relabel_configs` on the wrong phase | Drop rule at `metric_relabel_configs` still scrapes the metric (bandwidth); drop at `relabel_configs` avoids scraping altogether | Drop noisy per-instance metrics at `metric_relabel_configs`; drop entire target jobs at `relabel_configs` |

## 10. Best practices

1. **Use `--storage.tsdb.retention.size` as a safety net** — set it to 80% of available disk; `--storage.tsdb.retention.time` is the primary control.
2. **Enable lifecycle endpoint** — `--web.enable-lifecycle` enables graceful reload and shutdown via HTTP; always include it.
3. **Set `external_labels`** — `cluster` and `environment` labels on every sample; essential when remote writing from multiple clusters to a single store.
4. **Use `file_sd_configs` for bare-metal** — integrates with any IPAM (NetBox, CMDB, Terraform output) without code changes to Prometheus.
5. **Scrape every 15 seconds** — 15s is a good balance between resolution and storage; go lower only for SLOs that need sub-minute latency precision.

## 11. Knowledge check

1. Prometheus uses a pull model, which means:

   a) Targets push metrics to Prometheus on a timer
   b) Prometheus sends an HTTP GET request to each target's `/metrics` endpoint at every `scrape_interval`; this means Prometheus controls the scrape rate, can immediately detect a failed target (scrape error → `up=0`), and targets do not need credentials or endpoints to reach Prometheus; applications only need to expose a `/metrics` endpoint on a known port
   c) Targets push metrics only when a value changes
   d) Prometheus queries targets only when an alert fires

2. The `up` metric in Prometheus stores:

   a) The number of running instances
   b) 1 if the last scrape of that target succeeded (HTTP 200 and parseable response), 0 if the scrape failed for any reason (connection refused, HTTP error, parse error, timeout); `up{job="orders-api",instance="orders-api:8080"} 0` is the first indicator to investigate when an alert fires for a service being unavailable; a scrape error is always logged in Prometheus at the WARN level
   c) The uptime of the target process in seconds
   d) The number of successful requests to the target

3. `metric_relabel_configs` differs from `relabel_configs` in that:

   a) `metric_relabel_configs` runs before the scrape; `relabel_configs` runs after
   b) `relabel_configs` runs before the scrape and operates on target labels (can drop entire targets, rename discovery metadata labels); `metric_relabel_configs` runs after the scrape and operates on individual metrics (can drop specific metric names, rename metric labels); dropping a target at `relabel_configs` avoids all network cost; dropping metrics at `metric_relabel_configs` still incurs the scrape network cost but avoids TSDB storage cost
   c) `relabel_configs` only works with Kubernetes service discovery
   d) `metric_relabel_configs` applies globally to all jobs

4. `file_sd_configs` is preferable to `static_configs` for a large fleet because:

   a) `file_sd_configs` supports TLS authentication; `static_configs` does not
   b) `static_configs` requires a Prometheus restart to add or remove targets; `file_sd_configs` watches the target file and applies changes dynamically without a restart; this allows external automation (Terraform output, NetBox sync, Ansible inventory) to maintain the target list without operational involvement; for a fleet of 300 hosts, adding a new host means writing one YAML line and waiting for `refresh_interval`
   c) `file_sd_configs` supports more label metadata than `static_configs`
   d) `static_configs` does not support multiple targets per job

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Deploy the lab stack and use the Prometheus HTTP API (`/api/v1/targets`) to retrieve the full list of active targets as JSON. Write a Python one-liner that parses the JSON and prints only the targets with `health != "up"` and their last error.
2. Write a `file_sd_configs` target file that simulates a 5-node fleet with custom labels (`datacenter`, `rack`, `role`). Write a Prometheus relabelling rule that promotes the `datacenter` label to a top-level series label. Document the relabelling logic step by step.
3. Prometheus TSDB stores blocks on disk. After running for 2 hours, examine the `data/` directory structure. How many blocks are present? What is the time range of each block? How much disk space does 1 day of data consume for your Brewbase stack? Use this to estimate storage requirements for a 30-day retention period.

## 13. Lesson summary

Prometheus uses a pull model: it scrapes `/metrics` over HTTP at a configurable interval. The TSDB stores data in 2-hour blocks, compacted from an in-memory head, with configurable retention. Service discovery mechanisms (static, file, Docker, Kubernetes) provide the target list without requiring Prometheus restarts. Two relabelling phases — `relabel_configs` before the scrape and `metric_relabel_configs` after — allow targets and individual metrics to be dropped, renamed, or enriched. The `up` metric and the targets page are the primary tools for diagnosing scrape failures.

## 14. Further learning

- [Prometheus documentation — Storage](https://prometheus.io/docs/prometheus/latest/storage/)
- [Prometheus documentation — Configuration](https://prometheus.io/docs/prometheus/latest/configuration/configuration/)
- [Prometheus documentation — Service discovery](https://prometheus.io/docs/prometheus/latest/configuration/configuration/#scrape_config)
- [Prometheus relabelling guide](https://grafana.com/blog/2022/03/21/how-relabeling-in-prometheus-works/)

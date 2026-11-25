---
id: C25-L19
title: "Scaling metrics beyond one Prometheus"
course: C25
module: C25-M7
lesson_number: 19
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

A single Prometheus instance can handle tens of millions of active time series on modern hardware, but every large organisation eventually hits a wall: too many targets to scrape, too many time series to store, too many Grafana users running expensive queries simultaneously, or the need for years of historical data that TSDB cannot hold. This lesson covers the two dominant open-source solutions — Thanos and Grafana Mimir — and the design patterns that make them work: sidecar/query federation, global query view, long-term object storage, and ruler.

## 2. Prerequisites

- C25-L03: Prometheus architecture
- C25-L04: PromQL
- C25-L06: Recording rules and alerting

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Identify the four scaling limits of a single Prometheus instance
2. Describe how Thanos Sidecar + Query enables a global view across multiple Prometheus instances
3. Configure Thanos Sidecar to ship TSDB blocks to object storage (S3-compatible)
4. Explain how Grafana Mimir differs from Thanos and when to choose each
5. Apply the remote_write pattern to decouple scraping from storage

## 4. Conceptual explanation

### The four scaling limits

| Limit | Symptoms | Typical threshold |
|---|---|---|
| **Active time series** | Prometheus OOMKills; scrape lag increases | 5–20 million series per instance |
| **Query concurrency** | Grafana dashboards time out under load | 10–50 simultaneous range queries |
| **Retention** | TSDB disk grows unboundedly; retention cutoff deletes needed history | 2 years on 1TB SSD |
| **Global view** | No single Prometheus sees all services; federation is expensive | Multi-region, multi-cluster |

### Pattern 1: Prometheus federation (simple, limited)

```yaml
# Prometheus A scrapes a subset of targets
# Prometheus B (global) scrapes Prometheus A
scrape_configs:
  - job_name: 'federate-region-eu'
    honor_labels: true
    metrics_path: '/federate'
    params:
      'match[]':
        - '{job="orders-api"}'
        - '{__name__=~"job:.*"}'  # recording rules only
    static_configs:
      - targets: ['prometheus-eu:9090']
```

Federation works but is unreliable: if the upstream Prometheus is down during the federated scrape, the data is lost. It also creates a secondary scrape load on the upstream Prometheus.

### Pattern 2: Thanos — sidecar + query

Thanos solves the global view and long-term storage problems without replacing Prometheus.

**Components:**

| Component | Role |
|---|---|
| **Thanos Sidecar** | Runs alongside each Prometheus; serves gRPC StoreAPI; ships TSDB blocks to object storage |
| **Thanos Query** | Accepts PromQL queries; fans out to all StoreAPI endpoints; deduplicates results |
| **Thanos Store Gateway** | Serves historical blocks from object storage on demand |
| **Thanos Compactor** | Downsamples old blocks (5m and 1h resolution); applies retention |
| **Thanos Ruler** | Evaluates recording/alerting rules globally across all sidecars |

**Deduplication:** Thanos Sidecar adds `--label` to mark each Prometheus with a unique replica label (e.g., `replica="0"`). Thanos Query deduplicates results when `--query.replica-label=replica` is set, so HA Prometheus pairs appear as one data source.

```yaml
# Prometheus flags with Thanos Sidecar
# docker-compose example
thanos-sidecar:
  image: thanosio/thanos:v0.35.1
  command:
    - sidecar
    - --prometheus.url=http://prometheus:9090
    - --tsdb.path=/prometheus
    - --objstore.config-file=/etc/thanos/objstore.yml
    - --grpc-address=0.0.0.0:10901
    - --http-address=0.0.0.0:10902
```

```yaml
# objstore.yml — S3-compatible (MinIO, AWS S3, GCS with adapter)
type: S3
config:
  bucket: thanos-metrics
  endpoint: minio:9000
  access_key: minioadmin
  secret_key: minioadmin
  insecure: true
```

```yaml
# Thanos Query
thanos-query:
  image: thanosio/thanos:v0.35.1
  command:
    - query
    - --http-address=0.0.0.0:10902
    - --store=thanos-sidecar-eu:10901
    - --store=thanos-sidecar-us:10901
    - --store=thanos-store-gateway:10901
    - --query.replica-label=replica
```

Grafana points to Thanos Query (port 10902) as the Prometheus data source. PromQL queries are automatically distributed to all registered stores.

### Pattern 3: remote_write to centralised storage

Prometheus can push all scraped metrics to a remote backend via `remote_write`. This decouples the local scrape from long-term storage.

```yaml
# prometheus.yml
remote_write:
  - url: "http://mimir:9009/api/v1/push"
    queue_config:
      max_samples_per_send: 10000
      capacity: 50000
      max_shards: 30
    write_relabel_configs:
      - source_labels: [__name__]
        regex: "go_.*"
        action: drop
```

The queue buffers writes in memory. If the remote is unavailable, samples are lost once the queue is full — `remote_write` does **not** guarantee delivery. For guaranteed delivery, use Thanos Sidecar's block shipping (which reads from TSDB blocks, not the write-ahead log).

### Pattern 4: Grafana Mimir

Mimir is a horizontally scalable Prometheus-compatible backend. Each component scales independently.

```
Writes: Prometheus → Distributor → Ingester (in-memory) → Object Storage (chunks)
Reads:  Grafana → Query Frontend → Querier → (Ingester + Store Gateway)
```

```yaml
# mimir-config.yaml (single binary mode for development)
target: all
multitenancy_enabled: false

blocks_storage:
  backend: filesystem
  filesystem:
    dir: /data/mimir/blocks

compactor:
  data_dir: /data/mimir/compactor

ruler_storage:
  backend: filesystem
  filesystem:
    dir: /data/mimir/rules
```

**Thanos vs Mimir:**

| Dimension | Thanos | Grafana Mimir |
|---|---|---|
| Deployment model | Sidecar augments existing Prometheus | Replaces Prometheus as the write destination |
| Scaling model | Horizontal (more Prometheus + sidecar pairs) | Microservices (each component scales independently) |
| Complexity | Low to medium | High |
| Best for | Existing Prometheus fleet, multi-cluster global view | New greenfield deployment, >100M active series |
| Deduplication | Yes (replica labels) | Yes (ingesters deduplicate via consistent hashing) |
| Object storage | Required for long-term | Required |

## 5. Architecture and working principles

```mermaid
graph TD
    P1["Prometheus EU\n+ Thanos Sidecar"]
    P2["Prometheus US\n+ Thanos Sidecar"]
    OBJ["Object Storage\n(S3/MinIO)"]
    SG["Thanos Store Gateway\n(serves historical blocks)"]
    TQ["Thanos Query\n(global PromQL)"]
    GF["Grafana\n(data source: Thanos Query)"]

    P1 -->|"gRPC StoreAPI"| TQ
    P2 -->|"gRPC StoreAPI"| TQ
    P1 -->|"TSDB blocks"| OBJ
    P2 -->|"TSDB blocks"| OBJ
    OBJ --> SG
    SG -->|"gRPC StoreAPI"| TQ
    TQ --> GF
```

## 6. Real-world engineering examples

**The 400M series problem:** A European e-commerce company ran 180 Prometheus instances across 12 Kubernetes clusters. They needed a single Grafana dashboard showing error rates across all clusters. Federation at this scale caused the global Prometheus to scrape 180 endpoints simultaneously, creating 20-second scrape lag and regular OOMKills. They migrated to Thanos: each cluster's Prometheus got a sidecar, all sidecars connected to two Thanos Query instances (for HA), and all TSDB blocks landed in S3. Grafana pointed at Thanos Query. The global dashboard loaded in 4 seconds with no scrape lag.

**The two-year retention requirement:** A financial services firm needed to retain metrics for 24 months for compliance. A single Prometheus with 24 months of data at 100M active series would require 60TB of NVME SSD. With Thanos Compactor, blocks older than 48 hours were downsampled to 5-minute resolution (10x compression), and blocks older than 2 weeks were downsampled to 1-hour resolution (another 12x). Total storage dropped to 800GB in object storage at $18/month in cloud storage costs.

## 7. Technical demonstration

```bash
# Minimal Thanos setup with local Prometheus
# (not executed — lab reference)

# Step 1: Run Prometheus with external labels
# prometheus.yml:
# global:
#   external_labels:
#     cluster: local
#     replica: '0'

# Step 2: Run Thanos Sidecar
# docker run -d thanosio/thanos:v0.35.1 sidecar \
#   --prometheus.url=http://prometheus:9090 \
#   --tsdb.path=/prometheus \
#   --grpc-address=0.0.0.0:10901

# Step 3: Run Thanos Query
# docker run -d -p 10902:10902 thanosio/thanos:v0.35.1 query \
#   --http-address=0.0.0.0:10902 \
#   --store=thanos-sidecar:10901

# Step 4: Verify — open http://localhost:10902
# Should show Prometheus data via Thanos Query UI

# Step 5: Check store status
# curl http://localhost:10902/api/v1/stores
```

```bash
# Grafana Mimir single-binary (development)
# docker run -d \
#   -p 9009:9009 \
#   -v $(pwd)/mimir-config.yaml:/etc/mimir/config.yaml \
#   grafana/mimir:latest \
#   --config.file=/etc/mimir/config.yaml

# Prometheus remote_write to Mimir
# remote_write:
#   - url: http://mimir:9009/api/v1/push
```

## 8. Hands-on lab

**Lab C25-LAB19: Thanos global view with two Prometheus instances**

1. Run two Prometheus instances, each with `external_labels: {cluster: "eu"}` and `{cluster: "us"}`, scraping different sets of Brewbase services.
2. Run a Thanos Sidecar alongside each Prometheus (with or without object storage for this lab — use `--objstore.config-file` pointing to a filesystem bucket for simplicity).
3. Run a Thanos Query instance pointing to both sidecars.
4. Add Thanos Query as a Prometheus data source in Grafana.
5. Write a PromQL query in Grafana that shows request rate from both clusters. Verify that the `cluster` label distinguishes the two, and that enabling deduplication for HA Prometheus pairs works.
6. Bonus: Run Thanos Compactor against the filesystem bucket and observe the downsampled blocks created.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Missing `external_labels` on Prometheus | Thanos cannot deduplicate HA pairs; all series appear twice | Add `global.external_labels` with a unique `cluster` and `replica` label |
| Pointing Grafana at Prometheus directly instead of Thanos Query | No global view; queries miss historical blocks | Update the data source URL to Thanos Query (port 10902) |
| Setting very high `--tsdb.retention.time` on Prometheus when using Thanos | Local disk fills up; defeats the purpose of object storage | Set Prometheus retention to 2–4 hours when using Thanos; long-term data lives in object storage |
| `remote_write` queue full during downstream outage | Metric samples are dropped | Monitor `prometheus_remote_storage_failed_samples_total`; increase queue capacity or use Thanos Sidecar for guaranteed delivery |
| Thanos Query fanning out to too many slow stores | Query timeouts | Use Thanos Query Frontend with query splitting and caching to handle expensive range queries |

## 10. Best practices

1. **Set Prometheus retention to 2 hours when using Thanos Sidecar** — the sidecar uploads blocks every 2 hours; keeping more locally wastes disk and duplicates storage costs.
2. **Always set `external_labels` on every Prometheus instance** — without them, Thanos cannot attribute data to its source or deduplicate HA pairs.
3. **Use Thanos Compactor downsampling for data older than 2 weeks** — `5m` resolution for 2-week+ data and `1h` resolution for 1-month+ data reduces object storage costs by 100x with no meaningful loss for long-term trend analysis.
4. **Deploy Thanos Query Frontend in front of Thanos Query** — it splits large range queries into smaller sub-queries and caches results, reducing query latency for Grafana dashboards dramatically.
5. **Monitor the Thanos Sidecar's upload lag** — if `thanos_objstore_operation_failures_total` grows, blocks are not reaching object storage; this is a data loss risk.

## 11. Knowledge check

1. The primary purpose of the Thanos Sidecar is:

   a) To replace the Prometheus scrape engine with a more scalable one
   b) To run alongside an existing Prometheus instance and serve its current data via gRPC StoreAPI while asynchronously shipping TSDB blocks to object storage — this enables a global PromQL query view across multiple Prometheus instances without changing the scrape configuration, and provides durable long-term storage without requiring large local disks; the sidecar reads from the Prometheus TSDB directly, so it has the same data as Prometheus at any given point
   c) To replace the TSDB with a PostgreSQL-compatible relational store
   d) To provide a Prometheus HA pair by replicating metrics between two instances

2. When Prometheus `remote_write` fails and the write queue fills up:

   a) Prometheus writes the samples to disk and retries them when the remote recovers
   b) Prometheus drops the oldest samples from the queue to make room for new ones — the dropped samples are permanently lost; `remote_write` does NOT guarantee delivery; for guaranteed delivery, Thanos Sidecar uploads blocks from the TSDB (which is durable to disk) rather than from the write-ahead log; this is the key operational difference: a Prometheus `remote_write` outage loses data, while a Thanos Sidecar upload failure only delays the data until the upload succeeds
   c) Prometheus stops scraping new targets until the queue drains
   d) Prometheus falls back to storing samples locally indefinitely

3. Thanos Compactor's downsampling feature:

   a) Reduces the number of active time series by removing duplicate metrics
   b) Creates lower-resolution copies of old TSDB blocks (5-minute and 1-hour resolution) in object storage to reduce query time for long-range queries and reduce storage costs — a 1-year range query against raw 15-second data would scan 2 million data points per series; at 1-hour resolution it scans 8,760 points, returning results 200x faster; raw data is preserved by default and can be used for short ranges while downsampled data serves long ranges
   c) Compresses active series in Prometheus memory using delta-of-delta encoding
   d) Removes duplicate labels from metric series to reduce cardinality

4. Grafana Mimir differs from Thanos in that:

   a) Mimir cannot ingest data from Prometheus; it uses its own scrape engine
   b) Mimir is a fully decomposed microservices architecture where each component (Distributor, Ingester, Querier, Compactor, Store Gateway) scales independently and horizontally, while Thanos is a sidecar-based overlay on existing Prometheus instances; Mimir is better suited to new greenfield deployments handling hundreds of millions of active time series from many Prometheus instances using `remote_write`, while Thanos is easier to adopt incrementally alongside an existing Prometheus fleet; both use object storage for long-term retention and both are PromQL-compatible
   c) Mimir uses a different query language (MimirQL) instead of PromQL
   d) Thanos supports multi-tenancy; Mimir does not

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design a Thanos deployment for Brewbase's expanded infrastructure: 3 Kubernetes clusters (EU-West, US-East, AP-Southeast), each with a kube-prometheus-stack. Draw the component diagram showing each cluster's Prometheus + Sidecar, the Thanos Query topology, the object storage bucket structure, and the Grafana data source configuration. Identify which components should run per-cluster vs. centrally.
2. Calculate the storage cost saving from Thanos Compactor downsampling: assume 50 million active time series, 15-second scrape interval, 1 year retention, 1 byte per sample average (Prometheus TSDB compressed). Without downsampling: total bytes for 1 year. With downsampling (raw retained for 2 weeks, 5m resolution for 2 weeks–3 months, 1h resolution for 3 months–1 year): total bytes. What is the percentage reduction?
3. Research Prometheus Agent mode (`--enable-feature=agent`). How does it differ from normal Prometheus? What components does it disable, and why is it ideal for edge or IoT deployments that use `remote_write`? What is the tradeoff (what do you lose compared to normal Prometheus)?

## 13. Lesson summary

A single Prometheus instance hits four walls: active series memory, query concurrency, retention depth, and global view. Thanos solves three of these by adding a Sidecar to each existing Prometheus (global view via StoreAPI) and shipping TSDB blocks to object storage (long-term storage + Compactor downsampling). Thanos Query fans out PromQL queries to all registered stores and deduplicates HA replica data. Grafana Mimir is an alternative for greenfield deployments needing infinite horizontal scale across all components. The `remote_write` pattern decouples scraping from storage but does not guarantee delivery — Thanos Sidecar's block shipping is the durable alternative.

## 14. Further learning

- [Thanos documentation](https://thanos.io/tip/thanos/)
- [Grafana Mimir documentation](https://grafana.com/docs/mimir/latest/)
- [Prometheus remote_write documentation](https://prometheus.io/docs/prometheus/latest/configuration/configuration/#remote_write)
- [Prometheus Agent mode](https://prometheus.io/docs/prometheus/latest/feature_flags/#prometheus-agent)

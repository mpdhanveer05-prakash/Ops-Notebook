---
id: C20-L17
title: "Multi-cloud observability and operations"
course: C20
module: C20-M6
lesson_number: 17
status: draft
validated_on: null
level: advanced
type: troubleshooting
estimated_minutes: 150
---

## 1. Lesson introduction

A second cloud environment that is invisible in your dashboards is not operational. This lesson starts from a broken setup where a central Grafana receives telemetry from one cluster but not the other, and some series are duplicated with clashing labels. It teaches the design of a multi-environment telemetry architecture and repairs the broken collectors, resource attributes, and dashboards.

## 2. Prerequisites

- C20-L14: Multi-cluster management and federation

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a telemetry architecture that collects metrics, logs and traces from several environments into one view with consistent labels
2. Diagnose missing and duplicated telemetry from a second environment
3. Define an operating model for incidents that span providers

## 4. Conceptual explanation

### Multi-environment telemetry architecture

The recommended pattern for multi-cloud observability:

```
Per-environment:
  OpenTelemetry Collector (DaemonSet or Deployment)
    ↓ enriches with: cloud, region, cluster, team, environment labels
    ↓ exports to:
Central backends:
  Prometheus (metrics)   Loki (logs)   Tempo (traces)
Central frontend:
  Grafana (dashboards + alerts)
```

**Per-environment collector responsibilities:**
1. Collect from all sources in that environment (Kubernetes metrics, application OTLP, cloud provider metrics via scrape)
2. Enrich all telemetry with consistent resource attributes (see below)
3. Export to central backends over a secure channel (mTLS or token auth)

**Central backend responsibilities:**
1. Receive from all collectors
2. Store with consistent label schema
3. Never own environment-specific enrichment — that belongs in the collector

### Consistent resource attributes

Every telemetry signal from every environment must carry a consistent set of labels so dashboards can filter by environment, region, or cluster:

```yaml
# OpenTelemetry Collector: resource processor
processors:
  resource:
    attributes:
      - action: insert
        key: cloud.provider
        value: aws  # or gcp, azure
      - action: insert
        key: cloud.region
        value: us-east-1
      - action: insert
        key: k8s.cluster.name
        value: cluster-aws
      - action: insert
        key: deployment.environment
        value: production
```

If labels are inconsistent — `region` vs `cloud_region` vs `cloud.region` — dashboard queries cannot filter across environments. Pick a convention (OpenTelemetry semantic conventions are the standard) and enforce it in the collector config.

### Label collisions and duplicate series

**Label collision:** Two environments emit a metric with the same name but different label sets. Example: both emit `http_requests_total` but one uses `method="GET"` and the other uses `http_method="GET"`. Grafana aggregation across both environments double-counts some requests and undercounts others.

**Duplicate series:** A collector is misconfigured and ships the same metrics twice — once via its own scrape and once via a forwarding rule — creating duplicate Prometheus series. Symptoms: `sum(http_requests_total)` reports 2× the actual traffic.

Diagnosis:
```promql
# Check for duplicate series
count by (job, instance) (http_requests_total)
# If count > 1 for same job+instance: duplicates

# Check which collectors are sending data
topk(5, count by (collector_id) (up))
```

### Egress cost of central telemetry

Sending all telemetry to a central backend means data leaving each provider. Egress charges:
- AWS: $0.09/GB out to internet; $0.00/GB between services in same region
- GCP: $0.08–0.12/GB egress out of Google network
- Azure: $0.087/GB out of Azure data centres

Mitigation strategies:
- **Sample traces aggressively** — head-based sampling at 10% for high-volume services; tail-based sampling for errors
- **Aggregate metrics at the collector** — downsample from 15s to 60s scrape interval before exporting
- **Ship logs to object storage first** — Loki's S3/GCS backend stores log objects in the source cloud; only the query path needs cross-cloud data transfer

### Cross-provider incident operations

Incidents that span providers require:
1. **Provider health signals** — monitor AWS Service Health Dashboard, Azure Service Health, Google Cloud Service Health; integrate with PagerDuty or Alertmanager webhooks
2. **A unified incident command** — one on-call rotation for all environments; not separate teams per provider
3. **Cross-provider runbooks** — the runbook for "orders-api down" should not be provider-specific; it should start from symptoms and branch based on what the monitoring shows

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "cluster-aws (us-east-1)"
        OTC_AWS[OTel Collector\ncloud.provider=aws\ncloud.region=us-east-1]
        PODS_AWS[Brewbase pods]
        PODS_AWS -->|OTLP| OTC_AWS
    end

    subgraph "cluster-gcp (europe-west1)"
        OTC_GCP[OTel Collector\ncloud.provider=gcp\ncloud.region=europe-west1]
        PODS_GCP[Brewbase pods]
        PODS_GCP -->|OTLP| OTC_GCP
    end

    subgraph "Central observability"
        PROM[Prometheus\nmetrics]
        LOKI[Loki\nlogs]
        TEMPO[Tempo\ntraces]
        GRAFANA[Grafana\ndashboards + alerts]
    end

    OTC_AWS -->|remote_write| PROM
    OTC_AWS -->|loki push| LOKI
    OTC_AWS -->|OTLP| TEMPO
    OTC_GCP -->|remote_write| PROM
    OTC_GCP -->|loki push| LOKI
    OTC_GCP -->|OTLP| TEMPO
    PROM --> GRAFANA
    LOKI --> GRAFANA
    TEMPO --> GRAFANA

    style OTC_AWS fill:#ff9900,color:#000
    style OTC_GCP fill:#34a853,color:#fff
    style GRAFANA fill:#f46800,color:#fff
```

## 6. Real-world engineering examples

**The invisible second cloud:** A startup deployed Brewbase in AWS (primary) and GCP (disaster recovery). After 6 months, they had an incident where the GCP environment had been silently degraded for 3 weeks before anyone noticed — a misconfigured collector had stopped shipping metrics after a GCP-side network change. The incident revealed that the team never actually verified GCP telemetry was working; they had assumed it was fine. Post-incident requirement: a synthetic monitoring check that alerts if any collector stops sending data within 15 minutes.

**The duplicate series that doubled costs:** A platform team configured both a Prometheus scrape in the central backend AND a remote_write from each collector. Each metric was being written twice. Total Prometheus storage doubled. When they ran `sum(http_requests_total)` in Grafana, every rate appeared 2× the actual value. The discovery: `count by (job) (up)` showed 2 series per job. Fix: remove the central scrape; use only remote_write from the collectors. Post-incident: add a Prometheus alert that fires if any job has more than 1 series with the same label set.

**The label that wasn't normalised:** A team had two clusters, one labelling region as `aws_region="us-east-1"` and one as `region="europe-west1"`. Dashboard queries using `region=~".*"` only matched one cluster's metrics. The other cluster's metrics were visible in Prometheus but not on the shared Brewbase dashboard. It took 2 hours to find the label inconsistency because the engineer's first instinct was to check network connectivity, not label schemas. Post-incident: Rego policy added to collector config CI that validates all required OTel semantic attribute names are present.

## 7. Technical demonstration

```bash
# This lab starts from a broken multi-cluster observability setup
bash labs/LAB17_observability_broken/setup_broken_state.sh

# --- Check which collectors are running ---
kubectl --context kind-cluster-aws get pods -n monitoring | grep otelcol
kubectl --context kind-cluster-gcp get pods -n monitoring | grep otelcol

# --- Verify Prometheus is receiving from both clusters ---
# Port-forward Prometheus
kubectl --context karmada port-forward svc/prometheus -n monitoring 9090:9090 &

# Query: check which clusters are sending data
curl -s 'http://localhost:9090/api/v1/query?query=up' | \
  jq '.data.result[].metric | {job, cluster: .["k8s.cluster.name"]}' | sort -u

# If cluster-gcp is missing: check collector config and connectivity

# --- Check for duplicate series ---
curl -s 'http://localhost:9090/api/v1/query?query=count+by+%28job%2C+instance%29+%28up%29' | \
  jq '.data.result[] | select(.value[1] | tonumber > 1)'

# --- Check Loki for logs from both clusters ---
kubectl --context karmada port-forward svc/loki -n monitoring 3100:3100 &
curl -s 'http://localhost:3100/loki/api/v1/query?query={k8s_cluster_name=~".+"}' | \
  jq '.data.result[].stream["k8s.cluster.name"]' | sort -u

# --- FIX: Repair broken collector config ---
# Check the GCP collector's config for missing resource attributes or wrong export endpoint
kubectl --context kind-cluster-gcp get configmap -n monitoring otelcol-config -o yaml

# Edit to add missing resource attributes:
kubectl --context kind-cluster-gcp edit configmap -n monitoring otelcol-config
# Add under processors.resource.attributes:
# - action: insert
#   key: k8s.cluster.name
#   value: cluster-gcp

# Restart the collector
kubectl --context kind-cluster-gcp rollout restart deployment/otelcol -n monitoring

# Wait and re-verify
sleep 30
curl -s 'http://localhost:9090/api/v1/query?query=up' | \
  jq '.data.result[].metric["k8s.cluster.name"]' | sort -u
# Should show both cluster-aws and cluster-gcp

# --- Build cross-environment dashboard ---
# The Grafana dashboard JSON is in labs/LAB17_observability_broken/dashboards/
# Import it via Grafana API or UI
curl -s -X POST http://admin:admin@localhost:3000/api/dashboards/db \
  -H "Content-Type: application/json" \
  -d @labs/LAB17_observability_broken/dashboards/brewbase-multicloud.json
```

## 8. Hands-on lab

See [labs/LAB17_observability_broken/README.md](../labs/LAB17_observability_broken/README.md).

**Setup:** A broken central Grafana receives metrics and logs from cluster-aws but not from cluster-gcp (a broken collector config), and cluster-aws metrics are duplicated (scrape + remote_write both active).

**Goal:** Fix the collector exporters and resource attributes for cluster-gcp, eliminate the duplicate series from cluster-aws, build a cross-environment Brewbase dashboard in Grafana that shows metrics from both clusters filtered by `k8s.cluster.name`, and write the incident note.

**Success criteria:**
- Both clusters visible in the Prometheus `up` metric
- No duplicate series (count per job = 1)
- Grafana dashboard shows request rate per cluster
- Incident note identifies the root cause for each issue

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Inconsistent label names | Dashboard only shows one cluster | Enforce OTel semantic conventions in collector config |
| Both scrape and remote_write active | Duplicate series; 2× metric values | Use only one ingestion path; prefer remote_write for multi-cluster |
| No collector health check | Broken collector invisible for days | Add an alert: `absent(otelcol_exporter_sent_spans)` or `absent(up{job="otelcol"})` |
| High egress from full-fidelity trace export | Unexpected egress bill | Sample aggressively at the collector; use tail-based sampling for errors only |

## 10. Best practices

1. **Enrich at the collector, not the backend** — resource attributes belong in the collector config; a backend that knows nothing about the environment is simpler and more reusable.
2. **Use OTel semantic conventions for all labels** — `k8s.cluster.name`, `cloud.provider`, `cloud.region` are the standard names; using them enables off-the-shelf dashboards.
3. **Alert on collector silence** — an absent metric from a known environment is an incident; add `absent()` alerts for each environment's key metrics.
4. **Sample traces at the edge** — 100% trace collection from two environments doubles trace volume and egress cost; 10% head-sampling with 100% error sampling is a sensible default.
5. **Test cross-cloud observability with a game day** — deploy a known fault in environment B and verify that the central Grafana shows it within 5 minutes; if it doesn't, the observability pipeline is broken.

## 11. Knowledge check

1. The correct place to add `cloud.provider=aws` as a resource attribute to metrics is:
   a) In the application code, so every metric automatically includes the attribute
   b) In the OTel Collector's resource processor in the per-environment collector config
   c) In the central Prometheus configuration as a static label
   d) In the Grafana dashboard query as a constant label

2. Duplicate Prometheus series from the same source are caused by:
   a) Two different applications exporting the same metric name
   b) The same metrics being ingested twice — for example, via both a Prometheus scrape and a remote_write from the collector
   c) Prometheus retaining expired series for too long
   d) High cardinality in the metric's label set

3. For a central observability platform receiving telemetry from two clouds, the most cost-effective approach to traces is:
   a) Ship 100% of traces from both environments to the central backend
   b) Sample traces aggressively (e.g., 10% head-based, 100% errors) at the per-environment collector before exporting
   c) Store traces only in the source cloud and query them remotely from Grafana
   d) Disable traces from one cloud to reduce egress

4. An alert for a broken telemetry collector should use:
   a) A threshold alert on the collector's CPU usage
   b) An absence alert (`absent()`) that fires when expected metrics stop arriving from an environment
   c) A Prometheus scrape error counter threshold
   d) A log-based alert searching for the string "connection refused" in collector logs

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write an OTel Collector config (`otelcol-config.yaml`) for a GCP cluster that: (a) receives OTLP from pods on port 4317, (b) adds resource attributes `cloud.provider=gcp`, `cloud.region=europe-west1`, `k8s.cluster.name=cluster-gcp`, (c) exports metrics via remote_write to a Prometheus endpoint, (d) exports logs via Loki push to a Loki endpoint, (e) samples 10% of traces (head-based).
2. Write a Prometheus alerting rule that fires if any cluster (identified by `k8s.cluster.name`) has not sent a metric in 15 minutes. Use `absent_over_time` or `up`.
3. Research the difference between head-based and tail-based trace sampling. When would tail-based sampling produce better results for Brewbase's orders-api? What are the operational costs of tail-based sampling?

## 13. Lesson summary

Multi-cloud observability uses per-environment OTel Collectors that enrich telemetry with consistent resource attributes before exporting to central Prometheus, Loki, and Tempo backends. Use OTel semantic conventions (`k8s.cluster.name`, `cloud.provider`, `cloud.region`) everywhere. Enrich at the collector, not the backend. Duplicate series come from mixing scrape and remote_write; use one ingestion path per environment. Sample traces aggressively at the collector to control egress cost. Add `absent()` alerts for each environment's collector to catch broken pipelines within 15 minutes. Cross-provider incident operations need a unified on-call rotation and cross-provider runbooks that start from symptoms, not from which cloud they are assigned to.

## 14. Further learning

- [OpenTelemetry Collector documentation](https://opentelemetry.io/docs/collector/) — receivers, processors, exporters
- [OTel semantic conventions](https://opentelemetry.io/docs/concepts/semantic-conventions/) — standard attribute names
- [Grafana Cloud multi-cloud observability](https://grafana.com/solutions/multi-cloud-monitoring/) — reference architecture
- [Prometheus remote_write](https://prometheus.io/docs/practices/remote_write/) — configuration and best practices
- [Loki multi-tenancy](https://grafana.com/docs/loki/latest/operations/multi-tenancy/) — per-environment tenant isolation

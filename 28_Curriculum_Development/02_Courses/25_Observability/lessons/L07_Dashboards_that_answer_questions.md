---
id: C25-L07
title: "Dashboards that answer questions"
course: C25
module: C25-M3
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 110
---

## 1. Lesson introduction

A dashboard is an answer to a question. This lesson teaches how to design and build Grafana 12 dashboards that immediately answer the questions an operator asks under pressure: is it up? is it slow? what changed? It covers Grafana architecture, panel types (time series, stat, gauge, table, heatmap, logs, traces), panel options, dashboard variables, linking between dashboards, and the USE and RED method dashboard patterns.

## 2. Prerequisites

- C25-L06: Recording rules, alerting rules, and Alertmanager
- C25-L04: PromQL for operators

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Navigate the Grafana UI: dashboards, data sources, alerting, and explore
2. Create a Grafana dashboard with time series, stat, and table panels using PromQL data sources
3. Add and use dashboard variables to filter by job, instance, and environment
4. Apply panel thresholds and annotations to highlight anomalies
5. Build a Brewbase service overview dashboard following the RED method row structure

## 4. Conceptual explanation

### Grafana architecture

Grafana is a web application that queries data sources (Prometheus, Loki, Tempo, etc.) and renders visualisations. It does NOT store metric data itself — it is a query and visualisation layer.

**Components:**
- **Data sources:** Configured connections to Prometheus, Loki, Tempo, etc.
- **Dashboards:** Collections of panels, each running queries against one or more data sources
- **Alerting:** Grafana Unified Alerting evaluates queries against data sources and routes alerts via Alertmanager or directly
- **Explore:** Ad hoc query interface for metrics, logs, and traces without a dashboard

### Panel types

| Panel | Use for |
|---|---|
| Time series | Trends over time (request rate, latency, error rate) |
| Stat | Current value with colour threshold (p99 now, error rate now) |
| Gauge | Current value as a dial (memory %, CPU %) |
| Bar gauge | Current value as a bar (top 5 services by latency) |
| Table | Tabular data (all services with their current metrics) |
| Heatmap | Latency distribution over time (histogram heatmap) |
| Logs | Structured log lines from Loki |
| Traces | Trace spans from Tempo/Jaeger |
| State timeline | On/off or multi-state over time (`up` metric history) |
| Candlestick | OHLC financial data (rarely used in ops) |
| Geomap | Geographic data (rarely used in ops) |

### Dashboard variables

Variables make dashboards dynamic:

```
Variable: job
Type: Query
Data source: Prometheus
Query: label_values(up, job)
Refresh: On dashboard load
Multi-value: true
```

Use variables in panel queries: `rate(http_requests_total{job="$job"}[5m])`

Common variable types:
- **Query:** Values from a Prometheus label (e.g., all job names)
- **Custom:** Hardcoded list (`dev,staging,prod`)
- **Interval:** Time range options (`1m,5m,15m,1h`)
- **Text box:** Free text input

### Thresholds and colour coding

Stat panels support thresholds: green (ok) → orange (warning) → red (critical). Match these to your Alertmanager severity classifications.

```
Thresholds for error rate:
  0% → green
  1% → orange
  5% → red
```

### Annotations

Annotations add vertical markers on time series panels from an external data source. Connect deployment annotations to Prometheus:

```
Query: changes(kube_deployment_status_observed_generation{deployment="orders-api"}[1m]) > 0
Step: 60s
Colour: blue
Text: Deployment: {{ $labels.deployment }}
```

### Dashboard design principles

1. **Answer one question per row** — a "Service Health" row should answer "is orders-api healthy?" immediately
2. **Most important panels top-left** — operators scan top-left first; put the `up` stat panel there
3. **Red = bad, green = good** — use colour thresholds consistently across all panels
4. **Show the last 1 hour by default** — 1h gives context without being overwhelming; allow zooming out
5. **Link to related dashboards** — a service overview links to a host dashboard and a database dashboard
6. **Use panel titles that are questions** — "Is orders-api healthy?" not "orders-api status"

### RED method dashboard structure

```
Row: Service Health (RED)
  - Stat: Up/Down              [up{job="$job"}]
  - Time series: Request rate  [rate(http_requests_total{job="$job"}[5m])]
  - Time series: Error rate    [job:http_error_ratio:rate5m{job="$job"}]
  - Stat: p99 latency          [job:http_request_duration_seconds:p99{job="$job"}]

Row: Latency Distribution
  - Time series: p50/p95/p99   [histogram_quantile queries]
  - Heatmap: Latency heatmap   [rate(http_request_duration_seconds_bucket[5m])]

Row: Resource (USE)
  - Gauge: CPU %               [instance:node_cpu_utilisation:rate5m]
  - Gauge: Memory %            [1 - node_memory_MemAvailable_bytes/node_memory_MemTotal_bytes]
  - Gauge: Disk %              [1 - node_filesystem_avail_bytes/node_filesystem_size_bytes]
  - Stat: Disk fill prediction [predict_linear(...)]
```

## 5. Architecture and working principles

```mermaid
graph LR
    USER["Operator browser"]
    GRAFANA["Grafana 12\n(query + visualise)"]
    PROM["Prometheus\n(metrics)"]
    LOKI["Loki\n(logs)"]
    TEMPO["Tempo\n(traces)"]

    USER -->|"browser"| GRAFANA
    GRAFANA -->|"PromQL"| PROM
    GRAFANA -->|"LogQL"| LOKI
    GRAFANA -->|"TraceQL"| TEMPO

    style GRAFANA fill:#e65100,color:#fff
    style USER fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The dashboard that slowed down Prometheus:** A team built a 15-panel dashboard where every panel ran a full `histogram_quantile` query over 30 days. When 10 engineers opened the dashboard simultaneously, Prometheus CPU spiked to 100% and query response times exceeded 30 seconds. Fix: move all expensive queries to recording rules; the dashboard panels then query the pre-computed recording rule metrics, not the raw histograms.

**The variable that made the dashboard universal:** A team had 20 service-specific dashboards, each copy-pasted with the service name hardcoded. When they added a new service, they copied the dashboard again. When they needed to change a panel query, they updated 20 copies (and usually missed a few). After converting to a single dashboard with a `$job` variable backed by `label_values(up, job)`, all services shared one dashboard and new services appeared automatically.

**The annotation that explained the latency spike:** A p99 latency spike appeared on the dashboard at 14:32. The on-call engineer did not know what changed. After adding deployment annotations (vertical lines from Prometheus recording rule tracking deployment generation changes), the spike had a blue line exactly at 14:32 labelled "Deployment: orders-api v2.3.1". Root cause found in 2 minutes instead of 45.

## 7. Technical demonstration

```bash
# Deploy Grafana alongside Prometheus
# docker-compose.grafana.yml
# services:
#   grafana:
#     image: grafana/grafana:12.0.0
#     ports: ["3000:3000"]
#     environment:
#       - GF_SECURITY_ADMIN_PASSWORD=admin
#       - GF_AUTH_ANONYMOUS_ENABLED=true
#       - GF_AUTH_ANONYMOUS_ORG_ROLE=Viewer
#     volumes:
#       - ./grafana/provisioning:/etc/grafana/provisioning
#       - grafana_data:/var/lib/grafana

# Provision a Prometheus data source automatically
# grafana/provisioning/datasources/prometheus.yaml:
# apiVersion: 1
# datasources:
#   - name: Prometheus
#     type: prometheus
#     url: http://prometheus:9090
#     isDefault: true
#     access: proxy
#     jsonData:
#       timeInterval: "15s"

# Access Grafana at http://localhost:3000 (admin/admin)

# Check Grafana health
curl -s http://localhost:3000/api/health | python3 -m json.tool

# List configured data sources
curl -s -u admin:admin http://localhost:3000/api/datasources | python3 -m json.tool

# Import a dashboard via API (using Grafana's JSON model)
curl -s -X POST http://admin:admin@localhost:3000/api/dashboards/import \
  -H "Content-Type: application/json" \
  -d '{
    "dashboard": {"title": "Brewbase Overview", "panels": [], "uid": "brewbase-overview"},
    "overwrite": true,
    "folderId": 0
  }' | python3 -m json.tool
```

## 8. Hands-on lab

**Lab C25-LAB07: Build the Brewbase RED method dashboard**

1. Deploy Grafana 12 and provision the Prometheus data source automatically via YAML.
2. Create a dashboard variable `$job` using `label_values(up, job)` with multi-select enabled.
3. Build a "Service Health" row with four panels: `up` stat, request rate time series, error rate time series, p99 latency stat.
4. Build a "Latency Distribution" row with a p50/p95/p99 time series panel and a latency heatmap panel.
5. Build a "Resources" row with CPU gauge, memory gauge, and disk gauge panels.
6. Add a deployment annotation using `changes(kube_deployment_status_observed_generation[1m]) > 0` (or any counter reset as a proxy for deployment if Kubernetes is not available).
7. Add thresholds to all stat and gauge panels matching the alert severity thresholds (green/orange/red).

**Success criteria:**
- Dashboard has three rows, matches the structure above
- `$job` variable filters all panels simultaneously
- Colour thresholds on stat panels match alert severity thresholds
- Dashboard can be exported as JSON and re-imported without loss

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Hardcoding service name in panel queries | Dashboard cannot be reused for other services | Use `$job` and other dashboard variables |
| `No data` on a panel | Query returns no results for selected time range | Check the PromQL in Explore first; verify metric exists for the time range |
| Heatmap showing wrong colours | Y-axis is inverted or bucket boundaries are wrong | Use `Format: Heatmap` for histogram-based heatmaps; ensure y-axis is bucketed by `le` |
| Panel time range overriding dashboard time range | Panel shows different data than expected | Remove panel-level time overrides unless intentional |
| Slow dashboard load | Expensive queries run on every refresh | Move expensive queries to recording rules |

## 10. Best practices

1. **One dashboard per audience** — ops overview (5-10 panels, 1-hour view) separate from deep-dive debugging dashboard (many panels, flexible time range); different audiences, different information needs.
2. **Back every panel with recording rules** — especially for `histogram_quantile`; raw histogram queries are expensive at scale.
3. **Use consistent colours across all dashboards** — green = healthy, orange = warning, red = critical; teams should not have to decode different colour schemes on different dashboards.
4. **Provision dashboards as code** — store dashboard JSON in Git; deploy via Grafana's provisioning API or the Grafana Operator; never manually edit production dashboards.
5. **Link between dashboards** — from the service overview, link to the host dashboard, database dashboard, and trace search; this creates a navigation path during incidents without users having to remember dashboard names.

## 11. Knowledge check

1. A dashboard variable of type `Query` with query `label_values(up, job)` does what?

   a) Displays the `up` metric value for all jobs in a table
   b) Provides a dropdown selector populated with all unique values of the `job` label found in the `up` metric from Prometheus; selecting `orders-api` from the dropdown sets `$job=orders-api`, and all panel queries using `{job="$job"}` are filtered to that job; selecting "All" shows all jobs simultaneously; this makes one dashboard serve all services without duplication
   c) Filters the dashboard to only show services that are up
   d) Creates a new Prometheus metric called `label_values`

2. The heatmap panel in Grafana is best used for:

   a) Geographic distribution of requests
   b) Showing the distribution of latency values over time — a Prometheus histogram's bucket data (`rate(http_request_duration_seconds_bucket[5m])`) renders as a 2D heatmap where the x-axis is time, the y-axis is latency bucket, and the colour represents the density of requests in each latency bucket; this reveals whether latency is bimodal (two peaks), whether the p99 tail is growing, and whether the distribution shifts after a deployment
   c) Showing the correlation between CPU and memory usage
   d) Displaying the heat index from datacenter temperature sensors

3. Grafana annotations are useful for:

   a) Adding static text labels to dashboard panels
   b) Adding vertical markers on time series panels that mark external events (deployments, incidents, maintenance windows); annotations from Prometheus use a PromQL query whose results produce markers — `changes(deployment_generation[1m]) > 0` marks every deployment; this allows an operator to immediately correlate a latency spike or error rate increase with the deployment that caused it without separately checking deployment logs
   c) Annotating log lines with metadata tags
   d) Setting panel titles as dynamic PromQL expressions

4. Why should every Grafana panel query use a recording rule metric rather than a raw PromQL expression where possible?

   a) Recording rules work in Grafana but raw PromQL does not
   b) Recording rules pre-compute the query result at the `evaluation_interval` and store it as a metric in TSDB; when a Grafana panel queries a recording rule metric, it reads already-computed data for the requested time range; a raw `histogram_quantile` over a 30-day range on a busy service may scan millions of samples at query time, taking several seconds and placing load on Prometheus; with recording rules, 10 engineers opening the same dashboard simultaneously perform 10 light reads instead of 10 expensive scans
   c) Raw PromQL expressions expire after 15 minutes in Grafana
   d) Grafana cannot connect to Prometheus without recording rules

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a "Top 5 Slowest Endpoints" panel using `topk(5, ...)` with the p99 latency per endpoint (using the `endpoint` label). Use a bar gauge panel type. What information does this panel add beyond the overall p99 panel?
2. Research Grafana's dashboard provisioning via the YAML format (`dashboards` provisioner). Write a provisioning YAML that loads a dashboard JSON file from a folder. How does this integrate with a Git-based dashboard management workflow? What happens when a dashboard is modified in the UI when provisioning is active?
3. The Grafana Explore page allows ad hoc metric queries without a dashboard. Document three scenarios where you would use Explore rather than a saved dashboard: (a) during an active incident, (b) when investigating a new failure mode not covered by existing dashboards, (c) when validating a new recording rule before adding it to a dashboard. For each scenario, write the specific PromQL you would use in Explore.

## 13. Lesson summary

Grafana 12 is a query and visualisation layer that queries Prometheus (and other data sources) and renders panels. Panel types — time series, stat, gauge, heatmap, table, logs, traces — each serve different information needs. Dashboard variables (`$job`, `$instance`, `$env`) make dashboards reusable across services. Thresholds and colour coding must be consistent across dashboards and match alert severity. Annotations mark external events (deployments, incidents) on time series panels. All expensive queries should be backed by recording rules. Dashboards belong in Git, deployed via provisioning, not manually managed in the UI.

## 14. Further learning

- [Grafana documentation — Panels overview](https://grafana.com/docs/grafana/latest/panels-visualizations/)
- [Grafana dashboard provisioning](https://grafana.com/docs/grafana/latest/administration/provisioning/#dashboards)
- [Grafana best practices — Dashboard design](https://grafana.com/blog/2019/09/23/how-to-craft-great-grafana-dashboards/)
- [USE Method dashboards (Brendan Gregg)](https://grafana.com/grafana/dashboards/1860)

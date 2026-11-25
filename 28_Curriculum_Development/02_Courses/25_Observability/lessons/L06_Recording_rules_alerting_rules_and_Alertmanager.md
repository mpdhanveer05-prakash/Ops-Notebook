---
id: C25-L06
title: "Recording rules, alerting rules and Alertmanager"
course: C25
module: C25-M2
lesson_number: 6
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Prometheus alert rules evaluate PromQL expressions on a schedule and fire alerts when conditions are met. Alertmanager receives those alerts, deduplicates them, groups related alerts, applies silences, and routes them to receivers (Slack, PagerDuty, email). This lesson covers writing production-quality alert rules, configuring Alertmanager routing trees and inhibition rules, and implementing recording rules to pre-compute expensive queries.

## 2. Prerequisites

- C25-L04: PromQL for operators
- C25-L05: Exporters and infrastructure metrics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write recording rules that pre-compute PromQL expressions and store them as new metrics
2. Write alert rules with `for`, `labels`, and `annotations` using severity classification
3. Configure Alertmanager routing trees, group configuration, and receiver definitions
4. Apply inhibition rules to suppress downstream alerts when a root-cause alert is firing
5. Test alert rules with `promtool` and use the Prometheus alert page to inspect firing alerts

## 4. Conceptual explanation

### Recording rules

Recording rules evaluate a PromQL expression and write the result as a new metric at every `evaluation_interval`. They are stored in the same TSDB as scraped metrics.

Use recording rules to:
- Pre-compute expensive `histogram_quantile` queries used in multiple dashboards
- Pre-aggregate across many instances so dashboard queries are fast
- Create stable metric names for SLO calculations

**Naming convention:** `level:metric:operations`
- `level`: the aggregation level (`job`, `instance`, `cluster`)
- `metric`: the base metric being aggregated
- `operations`: operations applied (`rate5m`, `p99`, `ratio`)

```yaml
# prometheus/rules/recording.yml
groups:
  - name: brewbase_recording
    interval: 15s
    rules:
      # Pre-compute request rate per job
      - record: job:http_requests_total:rate5m
        expr: sum by(job, status) (rate(http_requests_total[5m]))

      # Pre-compute p99 latency per job
      - record: job:http_request_duration_seconds:p99
        expr: >
          histogram_quantile(0.99,
            sum by(job, le) (rate(http_request_duration_seconds_bucket[5m]))
          )

      # Pre-compute error ratio per job
      - record: job:http_error_ratio:rate5m
        expr: >
          sum by(job) (rate(http_requests_total{status=~"5.."}[5m]))
          /
          sum by(job) (rate(http_requests_total[5m]))

      # Pre-compute CPU utilisation per instance
      - record: instance:node_cpu_utilisation:rate5m
        expr: >
          1 - avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m]))
```

### Alert rules

Alert rules are defined in rule files, referenced from `prometheus.yml` with `rule_files:`. Each rule evaluates a PromQL expression; when the expression returns a non-empty result for the `for` duration, the alert fires.

```yaml
# prometheus/rules/alerts.yml
groups:
  - name: brewbase_alerts
    rules:
      # Service availability
      - alert: ServiceDown
        expr: up == 0
        for: 1m
        labels:
          severity: critical
          team: platform
        annotations:
          summary: "Service {{ $labels.job }} is down"
          description: >
            Service {{ $labels.job }} instance {{ $labels.instance }} has been
            unreachable for more than 1 minute.
          runbook_url: https://runbooks.internal/service-down

      # High error rate
      - alert: HighErrorRate
        expr: job:http_error_ratio:rate5m > 0.05
        for: 5m
        labels:
          severity: warning
          team: platform
        annotations:
          summary: "High error rate on {{ $labels.job }}"
          description: >
            {{ $labels.job }} error rate is {{ $value | humanizePercentage }}
            over the last 5 minutes. Threshold: 5%.
          runbook_url: https://runbooks.internal/high-error-rate

      # Slow p99 latency
      - alert: SlowP99Latency
        expr: job:http_request_duration_seconds:p99 > 2
        for: 10m
        labels:
          severity: warning
        annotations:
          summary: "P99 latency above 2s on {{ $labels.job }}"
          description: >
            {{ $labels.job }} p99 latency is {{ $value }}s.

      # Disk filling
      - alert: DiskFilling
        expr: >
          predict_linear(node_filesystem_avail_bytes{fstype!="tmpfs"}[2h], 4*3600) < 0
        for: 15m
        labels:
          severity: warning
        annotations:
          summary: "Disk will be full in 4 hours on {{ $labels.instance }}"
          description: >
            Filesystem {{ $labels.mountpoint }} on {{ $labels.instance }}
            is predicted to be full within 4 hours at current rate.

      # Critical disk space
      - alert: DiskSpaceCritical
        expr: >
          node_filesystem_avail_bytes{fstype!="tmpfs"}
          / node_filesystem_size_bytes < 0.10
        for: 5m
        labels:
          severity: critical
        annotations:
          summary: "Disk < 10% free on {{ $labels.instance }}"

      # SSL certificate expiry
      - alert: SSLCertExpiringSoon
        expr: (probe_ssl_earliest_cert_expiry - time()) / 86400 < 14
        for: 1h
        labels:
          severity: warning
        annotations:
          summary: "SSL certificate expiring in {{ $value | humanizeDuration }} for {{ $labels.instance }}"

      # PostgreSQL connections
      - alert: PostgreSQLConnectionsHigh
        expr: >
          pg_stat_activity_count{state="active"} / pg_settings_max_connections > 0.80
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "PostgreSQL connections at {{ $value | humanizePercentage }} of max"
```

### Alert states

An alert has three states:
1. **Inactive:** Expression returns no results (or results are all zero/false)
2. **Pending:** Expression returns results but the `for` duration has not elapsed
3. **Firing:** Expression has returned results for at least the `for` duration

The `for` duration prevents flapping from temporary spikes.

### Alertmanager

Alertmanager receives alerts from Prometheus (and other sources) over HTTP at `/api/v2/alerts`. It manages:
- **Grouping:** Combine related alerts into a single notification
- **Inhibition:** Suppress downstream alerts when a root-cause alert fires
- **Silences:** Temporarily mute alerts during maintenance
- **Routing:** Send alerts to different receivers based on labels

```yaml
# alertmanager/alertmanager.yml
global:
  resolve_timeout: 5m
  slack_api_url: 'https://hooks.slack.com/services/XXXXX'

route:
  group_by: ['alertname', 'cluster', 'service']
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  receiver: 'slack-platform'
  routes:
    - match:
        severity: critical
      receiver: 'pagerduty-platform'
      continue: true
    - match:
        severity: critical
      receiver: 'slack-platform'
    - match_re:
        team: sre|platform
      receiver: 'slack-sre'

receivers:
  - name: 'slack-platform'
    slack_configs:
      - channel: '#alerts-platform'
        title: '[{{ .Status | toUpper }}] {{ .GroupLabels.alertname }}'
        text: >-
          {{ range .Alerts }}
          *Alert:* {{ .Annotations.summary }}
          *Description:* {{ .Annotations.description }}
          *Runbook:* {{ .Annotations.runbook_url }}
          {{ end }}
        send_resolved: true

  - name: 'pagerduty-platform'
    pagerduty_configs:
      - routing_key: '<PAGERDUTY_INTEGRATION_KEY>'
        description: '{{ .Annotations.description }}'
        severity: '{{ .Labels.severity }}'
        links:
          - href: '{{ .Annotations.runbook_url }}'
            text: Runbook

inhibit_rules:
  # Suppress warning alerts for a job when that job is completely down
  - source_match:
      alertname: ServiceDown
      severity: critical
    target_match_re:
      severity: warning
    equal: ['job', 'instance']
```

### Testing with promtool

```bash
# Validate rule file syntax
promtool check rules prometheus/rules/alerts.yml

# Run unit tests for alert rules
promtool test rules prometheus/rules/tests/alert_tests.yml
```

Alert unit test example:
```yaml
# prometheus/rules/tests/alert_tests.yml
rule_files:
  - ../alerts.yml

evaluation_interval: 1m

tests:
  - interval: 1m
    input_series:
      - series: 'up{job="orders-api",instance="orders-api:8080"}'
        values: '1 1 1 0 0 0'
    alert_rule_test:
      - eval_time: 3m
        alertname: ServiceDown
        exp_alerts: []
      - eval_time: 4m
        alertname: ServiceDown
        exp_alerts:
          - exp_labels:
              severity: critical
              job: orders-api
              instance: orders-api:8080
            exp_annotations:
              summary: "Service orders-api is down"
```

## 5. Architecture and working principles

```mermaid
graph TD
    RULES["Rule files\n(recording + alerting)"]
    PROM["Prometheus\nevaluation engine"]
    AM["Alertmanager"]
    TSDB[("TSDB\nrecording rule metrics")]
    SLACK["Slack\n#alerts-platform"]
    PD["PagerDuty\non-call rotation"]

    RULES -->|"evaluated every\nevaluation_interval"| PROM
    PROM -->|"recording rule results"| TSDB
    PROM -->|"POST /api/v2/alerts"| AM
    AM -->|"route: warning"| SLACK
    AM -->|"route: critical"| SLACK
    AM -->|"route: critical"| PD

    style PROM fill:#e65100,color:#fff
    style AM fill:#1565c0,color:#fff
    style TSDB fill:#1b5e20,color:#fff
```

## 6. Real-world engineering examples

**The alert storm:** A database went down. Within 30 seconds, 47 alerts fired — one for every service that depended on the database. The on-call engineer's phone rang 47 times. Each alert was routed to the same Slack channel and PagerDuty incident, creating 47 separate PagerDuty incidents. The engineer could not find the root-cause alert in the noise. Fix: inhibition rule suppressing all service-level alerts when the `DatabaseDown` alert fires for the same `cluster` label; recording the root-cause first, then suppressing downstream symptoms.

**The recording rule that cut dashboard load time by 90%:** A dashboard had a panel with `histogram_quantile(0.99, sum by(le, job) (rate(http_request_duration_seconds_bucket[5m])))` running against 20 services. The query scanned 20 × 30 bucket series = 600 series for a 24-hour range panel. Load time: 8 seconds. After moving the computation to a recording rule `job:http_request_duration_seconds:p99`, the dashboard query became `job:http_request_duration_seconds:p99` (20 series). Load time: 0.3 seconds.

## 7. Technical demonstration

```bash
# Reference rule files from prometheus.yml
# prometheus/prometheus.yml (add to existing config):
# rule_files:
#   - /etc/prometheus/rules/*.yml

# Reload Prometheus to pick up rule files
curl -X POST http://localhost:9090/-/reload

# Check alert status in Prometheus UI
# Navigate to: http://localhost:9090/alerts

# Check via API
curl -s http://localhost:9090/api/v1/rules | python3 -m json.tool | grep '"state"'

# Check firing alerts
curl -s http://localhost:9090/api/v1/alerts | python3 -m json.tool

# Validate rule files before applying
docker run --rm -v $(pwd)/prometheus/rules:/rules \
  prom/prometheus:v3.0.0 \
  promtool check rules /rules/alerts.yml /rules/recording.yml

# Check Alertmanager configuration
curl -s http://localhost:9093/api/v2/status | python3 -m json.tool

# List active alerts in Alertmanager
curl -s http://localhost:9093/api/v2/alerts | python3 -m json.tool

# Create a silence (suppress alerts for 2 hours for planned maintenance)
curl -s -X POST http://localhost:9093/api/v2/silences \
  -H "Content-Type: application/json" \
  -d '{
    "matchers": [{"name":"job","value":"orders-api","isRegex":false}],
    "startsAt": "2026-11-24T10:00:00Z",
    "endsAt": "2026-11-24T12:00:00Z",
    "createdBy": "operator",
    "comment": "Planned maintenance window"
  }' | python3 -m json.tool
```

## 8. Hands-on lab

**Lab C25-LAB06: Wire up full alerting pipeline for Brewbase**

1. Write three recording rules: request rate per job, error ratio per job, p99 latency per job. Verify they appear as new metrics in Prometheus after the evaluation interval.
2. Write six alert rules: ServiceDown (critical), HighErrorRate (warning), DiskFilling (warning), DiskSpaceCritical (critical), SSLCertExpiringSoon (warning), PostgreSQLConnectionsHigh (warning).
3. Deploy Alertmanager with a routing tree that sends critical alerts to a webhook receiver (use a local webhook catcher like `alertmanager-webhook-logger`) and warning alerts to a different channel.
4. Write a `promtool test rules` unit test that validates the ServiceDown alert fires after 1 minute of `up=0`.
5. Configure an inhibition rule that suppresses all warnings for a job when that job's ServiceDown critical alert is firing.
6. Trigger a ServiceDown alert by stopping the orders-api container and verify the inhibition rule suppresses the HighErrorRate warning for the same job.

**Success criteria:**
- Three recording rule metrics visible in Prometheus
- Six alert rules visible on the Prometheus /alerts page
- ServiceDown unit test passes via `promtool test rules`
- Alertmanager receives and routes the ServiceDown alert
- Inhibition rule suppresses HighErrorRate when ServiceDown is firing for the same job

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Alert `for: 0` | Alert fires immediately on any spike (flapping) | Use `for: 5m` minimum for warning, `for: 1m` for critical (for host/service down); tune per alert |
| Missing `group_by` in Alertmanager route | Each alert creates a separate notification | Group by `alertname` + relevant labels (e.g., `cluster`, `job`) to batch related alerts |
| Inhibition `equal` list too broad | Unexpected suppression of unrelated alerts | Be specific: `equal: ['job', 'instance']` not just `equal: ['cluster']` |
| Recording rule with no `by` clause | Aggregates all labels away; useless for routing | Always include the labels needed for routing in the `by` clause |
| Alert annotations using unavailable labels | Missing annotation values in notifications | Only use `$labels.<name>` for labels that exist on the metric; check with PromQL first |

## 10. Best practices

1. **Classify every alert with a severity** — `critical` (page on-call now), `warning` (investigate within 24h), `info` (awareness only); route each severity differently in Alertmanager.
2. **Every alert must have a runbook URL** — an alert without a runbook is a question with no answer; the annotation `runbook_url` should link to a runbook that explains what the alert means and what to do.
3. **Use recording rules for all dashboard queries** — pre-computed recording rule metrics make dashboards fast and prevent query-time Prometheus load; compute once, query many times.
4. **Test alert rules with `promtool`** — unit tests for alert rules catch regressions when PromQL expressions are changed; include tests in CI alongside application tests.
5. **Write inhibition rules proactively** — before go-live, identify which alerts are symptoms of which root-cause alerts; configure inhibitions so on-call engineers see one root-cause alert, not 47 symptoms.

## 11. Knowledge check

1. A recording rule `record: job:http_requests_total:rate5m` with `expr: sum by(job) (rate(http_requests_total[5m]))` creates:

   a) A new alert that fires when request rate is high
   b) A new metric stored in Prometheus TSDB under the name `job:http_requests_total:rate5m` with one series per unique `job` label value; this metric is updated at every `evaluation_interval` by running the PromQL expression; Grafana dashboards query this pre-aggregated metric instead of running the full `sum by(job) (rate(http_requests_total[5m]))` at every panel refresh, which is significantly faster for large time ranges and many series
   c) An alias for the existing `http_requests_total` counter
   d) A gauge metric that shows the current request rate

2. The `for` duration in an alert rule does what?

   a) Sets the notification repeat interval
   b) Specifies how long the alert condition must be true before the alert transitions from pending to firing; `for: 5m` means Prometheus evaluates the condition at every `evaluation_interval`, and when the condition has been true for 5 consecutive minutes, the alert fires; this prevents spurious alerts from temporary spikes; set `for` to 0 (or omit it) only for alerts that must fire immediately, such as production system outages
   c) Sets the duration that Alertmanager waits before sending the notification
   d) Limits the alert to firing only for 5 minutes before it auto-resolves

3. Alertmanager inhibition rules are used to:

   a) Silence all alerts during a maintenance window
   b) Suppress alerts that are downstream symptoms of a known root-cause alert — when `source_match` conditions are met (e.g., `ServiceDown` with `severity=critical`), `target_match_re` alerts (e.g., all `severity=warning` alerts) for the same `equal` labels (e.g., same `job` and `instance`) are suppressed; this prevents alert storms where one database outage generates 50 alerts from services depending on that database; inhibitions are configured per cluster or per infrastructure unit
   c) Prevent duplicate notifications from multiple Prometheus instances
   d) Block alerts from reaching PagerDuty while Slack is still receiving them

4. `group_by: ['alertname', 'cluster']` in an Alertmanager route means:

   a) Alerts are sorted by alertname, then by cluster
   b) Alerts with the same values for both `alertname` and `cluster` labels are grouped into a single notification — so 10 `HighErrorRate` alerts from cluster `brewbase-prod` become one grouped notification instead of 10 separate messages; `group_wait: 30s` controls how long Alertmanager waits for more alerts to join the group before sending; `group_interval: 5m` controls how frequently new members are added to an existing active group notification
   c) Only alerts that have both `alertname` and `cluster` labels are sent
   d) Alerts are deduplicated by alertname before grouping by cluster

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write `promtool test rules` unit tests for all six alert rules from the lab. Each test must include at least one case where the alert should NOT fire (normal operation) and one case where it SHOULD fire (fault condition). Document any edge cases you discovered while writing the tests (e.g., the `for` duration interaction with test time steps).
2. Write a complete Alertmanager configuration for a three-tier routing tree: (a) critical alerts for the `platform` team go to PagerDuty; (b) warning alerts go to Slack `#alerts-platform`; (c) all alerts for the `security` team go to a separate Slack channel `#alerts-security` regardless of severity. Add an inhibition rule that suppresses all security warnings when any host in the same cluster is down. Document which labels each route matches on.
3. Research the multi-window, multi-burn-rate SLO alerting approach (the "Alerting on SLOs" chapter from the Google SRE Workbook). How does it differ from simple error rate alerting? Write a recording rule and two alert rules (fast burn rate and slow burn rate) for an SLO of 99.9% availability over a 30-day window for Brewbase's orders-api.

## 13. Lesson summary

Recording rules pre-compute expensive PromQL expressions at evaluation time, storing results as new metrics: faster dashboards, stable metric names for SLOs, and reduced query-time Prometheus load. Alert rules evaluate PromQL at the `evaluation_interval`; `for` prevents flapping by requiring the condition to hold continuously before firing. Alertmanager receives alerts, groups related ones, applies routing trees to send to Slack/PagerDuty/email, suppresses downstream symptoms with inhibition rules, and allows temporary silences for maintenance. `promtool check rules` and `promtool test rules` validate rule files before deployment.

## 14. Further learning

- [Prometheus alerting rules](https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/)
- [Alertmanager documentation](https://prometheus.io/docs/alerting/latest/alertmanager/)
- [Alerting on SLOs — Google SRE Workbook](https://sre.google/workbook/alerting-on-slos/)
- [promtool — Rule testing](https://prometheus.io/docs/prometheus/latest/command-line/promtool/)

---
id: C19-L17
title: "Cloud Monitoring and Cloud Logging"
course: C19
module: C19-M5
lesson_number: 17
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A system you cannot observe is a system you cannot operate. Cloud Monitoring (formerly Stackdriver) and Cloud Logging are the two pillars of Google Cloud observability. Cloud Monitoring collects metrics from every Google Cloud resource and your own applications. Cloud Logging stores structured log data at scale and makes it queryable. Together they power dashboards, alerting, and the investigation workflow that reduces mean time to detection (MTTD) and mean time to resolution (MTTR). This lesson builds Brewbase's observability layer: dashboards, alert policies, uptime checks, log-based metrics, and notification channels.

## 2. Prerequisites

- C19-L13 completed: Cloud Run services (source of metrics and logs)
- C19-L10 completed: Cloud SQL (database metrics)
- Familiarity with time-series metrics and logging concepts

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Navigate the Cloud Monitoring metrics explorer and build a dashboard for Brewbase
2. Create an alerting policy on a Cloud Run error rate and a Cloud SQL CPU metric with notification channels
3. Create an uptime check and verify it generates an alert when the service is down
4. Write a log-based metric from Cloud Logging and plot it on a dashboard
5. Use log queries to find the root cause of a production issue

## 4. Conceptual explanation

### Cloud Monitoring metrics

Metrics are time-series data: `(metric type, resource labels, timestamp) → value`. Cloud Monitoring automatically ingests metrics from all Google Cloud resources. The metric type namespace follows the pattern: `service.googleapis.com/resource/metric_name`.

**Key Brewbase metrics:**

| Service | Metric | Alert threshold |
|---|---|---|
| Cloud Run | `run.googleapis.com/request_latencies` (p99) | > 1000ms |
| Cloud Run | `run.googleapis.com/request_count` with `response_code_class=5xx` | > 1% of requests |
| Cloud SQL | `cloudsql.googleapis.com/database/cpu/utilization` | > 80% |
| Cloud SQL | `cloudsql.googleapis.com/database/disk/utilization` | > 80% |
| GKE | `kubernetes.io/container/cpu/request_utilization` | > 80% |
| Pub/Sub | `pubsub.googleapis.com/subscription/num_undelivered_messages` | > 10,000 |

### Alerting policies

An **alerting policy** defines:
- **Condition** — which metric, which threshold, over which time window
- **Notification channel** — where to send the alert (email, PagerDuty, Slack, Pub/Sub)
- **Documentation** — the runbook link and triage steps displayed in the incident

**MQL (Monitoring Query Language)** vs PromQL: Cloud Monitoring supports both. MQL is the native language; PromQL is available via Cloud Managed Service for Prometheus.

### Log-based metrics

A **log-based metric** turns matching log entries into a time-series metric. Use for:
- Counting specific error messages
- Tracking slow query counts from Cloud SQL logs
- Measuring business events (orders placed, payments processed)

```bash
gcloud logging metrics create order-errors \
  --description="Orders API error log count" \
  --log-filter='resource.type="cloud_run_revision" severity=ERROR labels."service_name"="brewbase-orders-api"'
```

### Uptime checks

An **uptime check** sends HTTP/HTTPS requests to your service from Google monitoring locations worldwide and reports whether it responded with 2xx in time. Failing uptime checks can trigger alert policies.

## 5. Architecture and working principles

```mermaid
%% Brewbase observability stack
graph TD
    CR[Cloud Run\nbrewbase-orders-api] -->|metrics| CM[Cloud Monitoring]
    SQL[Cloud SQL\nbrewbase-db] -->|metrics| CM
    GKE[GKE cluster\nbewbase-cluster] -->|metrics| CM
    CR -->|logs| CL[Cloud Logging]
    SQL -->|slow query logs| CL

    CL -->|log-based metric| CM
    CM -->|alerting policy| NC[Notification channels\nEmail / PagerDuty / Slack]
    CM -->|dashboard| DB[Dashboard\nBrewbase SLO]
    CM -->|uptime check| UC[Uptime check\nhttps://api.brewbase.com/readyz]

    style CM fill:#4285f4,color:#fff
    style CL fill:#34a853,color:#fff
    style NC fill:#fbbc04
```

## 6. Real-world engineering examples

**The invisible memory leak:** A Cloud Run service was receiving intermittent 503 errors. The team had no dashboard. After enabling Cloud Monitoring and creating an alert on `run.googleapis.com/request_count` with `5xx` response codes, the alert fired every 6 hours. Correlating the metric timeline with the Cloud Logging log stream showed that the 503s occurred when container memory exceeded 90% — a memory leak that grew over 6 hours until the container was OOM-killed. The fix was identified in 20 minutes; without monitoring it had been an open incident for two weeks.

**The log-based metric that caught fraud:** A fintech company created a log-based metric counting failed payment authorizations per minute. The metric normally averaged 2–3 per minute. During a credential stuffing attack, the metric spiked to 450 per minute within 60 seconds. The alerting policy fired; the team blocked the attacking IP range within 5 minutes of the attack starting.

**The 3 AM CPU alert:** A Cloud SQL database spiked to 100% CPU at 3 AM every night. Without a notification channel configured, the on-call engineer only discovered it the next morning when users complained about slow queries. After creating an alert with PagerDuty integration, the team identified a nightly report query that was doing a full table scan. Adding an index dropped the query time from 180 seconds to 0.5 seconds.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# --- Enable APIs ---
gcloud services enable \
  monitoring.googleapis.com \
  logging.googleapis.com \
  --project="$PROJECT"

# --- Create a notification channel (email) ---
gcloud beta monitoring channels create \
  --channel-content-from-file=/dev/stdin <<EOF
{
  "type": "email",
  "displayName": "Brewbase Oncall Email",
  "labels": {
    "email_address": "oncall@brewbase.example.com"
  }
}
EOF

# Get the notification channel name
NC=$(gcloud beta monitoring channels list \
  --filter="displayName='Brewbase Oncall Email'" \
  --format="value(name)" \
  --project="$PROJECT")

# --- Create a log-based metric ---
gcloud logging metrics create orders-api-errors \
  --description="Error log count for Brewbase orders API" \
  --log-filter='resource.type="cloud_run_revision"
   resource.labels.service_name="brewbase-orders-api"
   severity=ERROR' \
  --project="$PROJECT"

# --- Create an alerting policy ---
# Alert on Cloud Run 5xx error rate > 1%
cat > /tmp/alert-policy.json <<EOF
{
  "displayName": "Brewbase Orders API 5xx rate",
  "conditions": [
    {
      "displayName": "5xx request rate > 1%",
      "conditionThreshold": {
        "filter": "resource.type=\"cloud_run_revision\" metric.type=\"run.googleapis.com/request_count\" metric.labels.response_code_class=\"5xx\"",
        "comparison": "COMPARISON_GT",
        "thresholdValue": 0.01,
        "duration": "60s",
        "aggregations": [
          {
            "alignmentPeriod": "60s",
            "perSeriesAligner": "ALIGN_RATE"
          }
        ]
      }
    }
  ],
  "alertStrategy": {
    "notificationRateLimit": {
      "period": "300s"
    }
  },
  "notificationChannels": ["$NC"],
  "documentation": {
    "content": "## Brewbase Orders API 5xx Rate\n\nRunbook: https://wiki.brewbase.internal/runbooks/orders-api\n\n1. Check Cloud Run logs for the specific error\n2. Verify Cloud SQL connectivity\n3. Check Secret Manager access",
    "mimeType": "text/markdown"
  },
  "enabled": true
}
EOF

gcloud alpha monitoring policies create \
  --policy-from-file=/tmp/alert-policy.json \
  --project="$PROJECT" 2>/dev/null || echo "Alert policy creation requires alpha; create via Console"

# --- Create an uptime check ---
gcloud monitoring uptime-check-configs create \
  --config-from-file=/dev/stdin <<EOF
{
  "displayName": "Brewbase API Readiness",
  "httpCheck": {
    "path": "/readyz",
    "port": 443,
    "useSsl": true,
    "validateSsl": true
  },
  "monitoredResource": {
    "type": "uptime_url",
    "labels": {
      "project_id": "$PROJECT",
      "host": "brewbase-orders-api-HASH-uc.a.run.app"
    }
  },
  "period": "60s",
  "timeout": "10s"
}
EOF
# Note: replace host with actual Cloud Run service URL

# --- Query logs for errors ---
gcloud logging read \
  "resource.type=\"cloud_run_revision\"
   severity>=ERROR
   resource.labels.service_name=\"brewbase-orders-api\"" \
  --freshness=1h \
  --format="table(timestamp,textPayload,httpRequest.status,httpRequest.latency)" \
  --project="$PROJECT"

# --- Query Cloud SQL slow queries ---
gcloud logging read \
  "resource.type=\"cloudsql_database\"
   textPayload=~\"duration:\"" \
  --freshness=1h \
  --format="value(timestamp,textPayload)" \
  --project="$PROJECT" | head -20

# --- Describe a log-based metric ---
gcloud logging metrics describe orders-api-errors \
  --project="$PROJECT"
```

## 8. Hands-on lab

See [labs/LAB17_Brewbase_observability_stack/README.md](../labs/LAB17_Brewbase_observability_stack/README.md).

**Goal:** Create a Cloud Monitoring dashboard with Cloud Run latency (p99), 5xx rate, and Cloud SQL CPU; create an alerting policy on 5xx rate with email notification; create a log-based metric for error count; create an uptime check; trigger a test alert by deploying a broken revision.

**Success criteria:**
- Dashboard shows all three metrics with data
- Alerting policy fires within 5 minutes of the broken revision receiving requests
- Log-based metric appears in Metrics Explorer with values
- Uptime check shows green (or fires alert when endpoint is broken)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Alert condition window too short | Alert fires on transient spikes | Extend the condition window to 5 minutes to filter noise |
| No documentation in alerting policy | On-call engineer has no context when alert fires | Always add a runbook link and triage steps to the documentation field |
| Log filter matches too broadly | Log-based metric counts unrelated events | Test the filter in Logs Explorer first; verify the count matches expectation |
| Notification channel not verified | Alert fires but no notification received | Verify the email or Slack webhook by sending a test notification |
| Too many alert policies | Alert fatigue; on-call ignores alerts | Start with 3–5 high-signal alerts; expand based on incidents |

## 10. Best practices

1. **Alert on symptoms, not causes** — alert on high error rate (symptom), not high CPU (cause); high CPU may not affect users.
2. **Include runbook links in every alert policy** — the on-call engineer should know exactly what to do from the alert.
3. **Use log-based metrics for business events** — instrument order placement, payment success, and user sign-up counts; these are your most valuable SLIs.
4. **Set notification rate limits** — a single bug that fires 1,000 alerts in a minute is more disruptive than the bug itself; limit to one notification per 5 minutes.
5. **Review and tune alerts quarterly** — alerts that never fire are not monitoring anything real; alerts that fire constantly are ignored.

## 11. Knowledge check

1. A log-based metric:
   a) Requires the application to send custom metrics to Cloud Monitoring
   b) Converts matching log entries into a time-series metric in Cloud Monitoring
   c) Can only count log lines; it cannot extract numerical values from log payloads
   d) Is visible only in Logs Explorer, not in Cloud Monitoring dashboards

2. An uptime check:
   a) Monitors CPU utilisation of Cloud Run instances
   b) Sends HTTP/HTTPS requests from Google monitoring locations to verify service availability
   c) Requires a Cloud Monitoring agent on the target VM
   d) Only supports TCP port checks

3. Cloud Monitoring alerting policy documentation:
   a) Is visible only to project owners
   b) Appears in the incident notification and helps the on-call engineer triage the alert
   c) Replaces the need for external runbooks
   d) Is limited to 100 characters

4. `run.googleapis.com/request_latencies` measures:
   a) The time the Cloud Run infrastructure takes to route a request
   b) End-to-end request latency as observed by the Cloud Run infrastructure, including container startup time for cold starts
   c) Only the application processing time, excluding network overhead
   d) The latency between Cloud Run and Cloud SQL

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Create a **custom SLO** in Cloud Monitoring for the Brewbase orders API: 99.5% availability over a 30-day rolling window, based on the uptime check. Verify the SLO dashboard shows current compliance.
2. Build a log-based metric that extracts the **order value** from a JSON log field (`jsonPayload.order_total`) as a distribution metric. Plot the 50th, 95th, and 99th percentile on a dashboard.
3. Configure **Cloud Monitoring for Prometheus** (Managed Service for Prometheus) on the GKE cluster and import the Brewbase application's Prometheus metrics. Add a Prometheus query to the Brewbase dashboard.

## 13. Lesson summary

Cloud Monitoring collects time-series metrics from all Google Cloud resources. Key Brewbase metrics cover Cloud Run latency and error rate, Cloud SQL CPU and disk, and Pub/Sub backlog. Alert policies fire when a condition is met for a duration window and deliver notifications via email, PagerDuty, or Slack. Always include runbook links in alert documentation. Log-based metrics convert matching log entries into time-series data for dashboards and alerting. Uptime checks verify external reachability from worldwide monitoring locations. Alert on symptoms (error rate, latency) rather than causes (CPU, memory).

## 14. Further learning

- [Cloud Monitoring overview](https://cloud.google.com/monitoring/docs) — metrics, dashboards, and alerting concepts
- [Alert policies](https://cloud.google.com/monitoring/alerts) — conditions, MQL, and notification channels
- [Log-based metrics](https://cloud.google.com/logging/docs/logs-based-metrics) — counter, distribution, and boolean metrics
- [Uptime checks](https://cloud.google.com/monitoring/uptime-checks) — HTTP, TCP, and custom content matching
- [Cloud Monitoring for Prometheus](https://cloud.google.com/stackdriver/docs/managed-prometheus) — GKE-native Prometheus integration

---
id: C18-L21
title: "Azure Monitor, Log Analytics and Application Insights"
course: C18
module: C18-M5
lesson_number: 21
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Brewbase is running. Now make it observable. Azure Monitor is the platform-wide observability service: it collects metrics and logs from Azure resources, virtual machines, applications, and Kubernetes clusters. Log Analytics is the query layer for logs (using KQL). Application Insights instruments the inventory-api and orders-api to surface request rates, error rates, latencies, and dependency calls. This lesson connects Brewbase's services to a Log Analytics workspace, writes KQL queries to investigate an error spike, and creates a metric alert that fires when the 5xx rate exceeds a threshold.

## 2. Prerequisites

- Completed L16 (App Service), L11 (VM with AMA), L14 (PostgreSQL)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Route diagnostic logs and metrics from Azure resources to a Log Analytics workspace
2. Collect guest OS data from a VM with the Azure Monitor Agent and a data collection rule
3. Instrument the inventory-api with Application Insights
4. Write KQL queries to find error rates, slowest requests, and dependency failures
5. Create metric and log-based alerts with action groups

## 4. Conceptual explanation

### Azure Monitor data model

```
Signals
├── Metrics — numeric time-series (CPU %, request count); low-latency; 93-day retention
└── Logs — structured text (Activity Log, resource logs, app logs); queried with KQL
    └── Log Analytics workspace — stores all logs; query endpoint
```

### Diagnostic settings

Diagnostic settings route a resource's logs and metrics to:
- A Log Analytics workspace (query with KQL)
- A storage account (archival)
- An Event Hub (stream to SIEM)

Each resource can have multiple diagnostic settings. Enable:
- App Service: `AppServiceHTTPLogs`, `AppServiceConsoleLogs`
- PostgreSQL: `PostgreSQLLogs`
- Key Vault: `AuditEvent`

### Azure Monitor Agent (AMA)

The Log Analytics agent (MMA/OMS) is retired (DEP-65). The replacement is the **Azure Monitor Agent**, deployed via a VM extension and driven by **Data Collection Rules (DCRs)**:
- A DCR defines what to collect (Linux syslog, Windows event log, performance counters)
- A DCR association links a DCR to a VM (or VMSS)

### Application Insights

Application Insights instruments the app SDK-side for distributed tracing, request telemetry, exception capture, and dependency calls (SQL, HTTP). Data lands in the same Log Analytics workspace (workspace-based Application Insights).

Key tables:
- `requests` — HTTP request details, duration, result code
- `exceptions` — stack traces
- `dependencies` — SQL queries, external HTTP calls
- `traces` — custom log statements

### KQL basics

```kql
// Error rate in the last hour
requests
| where timestamp > ago(1h)
| summarize total=count(), errors=countif(success == false)
  by bin(timestamp, 5m)
| extend error_rate = todouble(errors) / total * 100
| render timechart
```

## 5. Architecture and working principles

```mermaid
graph TD
    AppSvc[App Service\ninventory-api] -->|HTTP logs, console| LAW[Log Analytics Workspace]
    PG[PostgreSQL] -->|PostgreSQLLogs| LAW
    KV[Key Vault] -->|AuditEvent| LAW
    AppInsights[Application Insights\nSDK in inventory-api] --> LAW
    VM[Brewbase VM] -->|AMA + DCR| LAW
    LAW --> Alerts[Alert rules]
    Alerts --> AG[Action Group\nemail + webhook]
    AG --> Engineer[On-call engineer]
```

## 6. Real-world engineering examples

**Alert on wrong metric:** A team set a CPU metric alert at 90 % on their App Service plan. The app's CPU was fine but its HTTP 5xx rate was 30 %. The team discovered the outage from customer reports 45 minutes later. After adding a log-based alert on `requests | where resultCode startswith "5"`, future incidents were caught within 5 minutes.

**KQL dependency join:** An engineer noticed latency spikes in Application Insights `requests` table. A KQL join between `requests` and `dependencies` showed that the latency correlated with slow PostgreSQL queries (`type == "SQL"`). The fix: a missing index on the orders table.

**Brewbase context:** The Log Analytics workspace `brewbase-dev-law` receives logs from App Service, PostgreSQL, Key Vault, and the VM. Application Insights instruments the inventory-api with the OpenTelemetry distro.

## 7. Technical demonstration

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"

# 1. Create Log Analytics workspace
az monitor log-analytics workspace create \
  --workspace-name brewbase-dev-law \
  --resource-group $RG \
  --location $LOC \
  --sku PerGB2018 \
  --retention-time 30 \
  --tags env=dev team=platform project=brewbase

LAW_ID=$(az monitor log-analytics workspace show \
  --workspace-name brewbase-dev-law \
  --resource-group $RG --query id -o tsv)

# 2. Enable diagnostic settings on App Service
APPSVC_ID=$(az webapp show --name brewbase-dev-inventory-api \
  --resource-group $RG --query id -o tsv)
az monitor diagnostic-settings create \
  --name appservice-logs \
  --resource $APPSVC_ID \
  --workspace $LAW_ID \
  --logs '[{"category":"AppServiceHTTPLogs","enabled":true},{"category":"AppServiceConsoleLogs","enabled":true}]' \
  --metrics '[{"category":"AllMetrics","enabled":true}]'

# 3. Enable diagnostic settings on PostgreSQL
PG_ID=$(az postgres flexible-server show \
  --name brewbase-dev-pg \
  --resource-group brewbase-dev-data-rg --query id -o tsv)
az monitor diagnostic-settings create \
  --name pg-logs \
  --resource $PG_ID \
  --workspace $LAW_ID \
  --logs '[{"category":"PostgreSQLLogs","enabled":true}]'

# 4. Create Application Insights (workspace-based)
az monitor app-insights component create \
  --app brewbase-dev-insights \
  --location $LOC \
  --resource-group $RG \
  --workspace $LAW_ID \
  --tags env=dev project=brewbase

INSIGHTS_CONN=$(az monitor app-insights component show \
  --app brewbase-dev-insights \
  --resource-group $RG \
  --query connectionString -o tsv)

# Wire Application Insights to App Service
az webapp config appsettings set \
  --name brewbase-dev-inventory-api \
  --resource-group $RG \
  --settings APPLICATIONINSIGHTS_CONNECTION_STRING=$INSIGHTS_CONN

# 5. Create action group (email)
az monitor action-group create \
  --name brewbase-dev-oncall \
  --resource-group $RG \
  --short-name brewbase \
  --action email oncall oncall@brewbase.example

# 6. Create metric alert (5xx count)
az monitor metrics alert create \
  --name brewbase-5xx-alert \
  --resource-group $RG \
  --scopes $APPSVC_ID \
  --condition "count Http5xx > 10" \
  --window-size 5m --evaluation-frequency 1m \
  --severity 2 \
  --action "$(az monitor action-group show \
    --name brewbase-dev-oncall --resource-group $RG --query id -o tsv)"

# 7. Query Application Insights (run after some traffic)
az monitor app-insights query \
  --app brewbase-dev-insights \
  --resource-group $RG \
  --analytics-query "
requests
| where timestamp > ago(1h)
| summarize count(), avg(duration), percentile(duration, 95) by name
| order by percentile_duration_95 desc
| take 10"
```

## 8. Hands-on lab

See [labs/LAB21_See_query_and_alert_on_Brewbase/README.md](../labs/LAB21_See_query_and_alert_on_Brewbase/README.md).

**Goal:** Route App Service and VM logs to a workspace, enable Application Insights on the inventory-api, write KQL queries for error rate and slowest requests, create a log alert on 5xx rate, and trigger it with the Brewbase failure switch.

**Success criteria:**
- KQL query returns App Service HTTP logs: `AppServiceHTTPLogs | take 5`
- Alert email arrives within 5 minutes of triggering
- Application Insights shows request telemetry

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Diagnostic settings without workspace | Logs go to storage only; cannot query with KQL | Add workspace in diagnostic settings |
| AMA installed but no DCR association | VM data not in workspace | Create a DCR and associate it with the VM |
| Alert on wrong metric scope | Alert never fires | Scope the alert to the specific resource, not the resource group |
| Log alert on classic query mode | Query fails | Use workspace-based Application Insights; ensure log alert uses workspace resource ID |
| Free Log Analytics allowance exceeded | Ingestion stops | Reduce diagnostic log categories; set table plan to `Basic` for verbose logs |

## 10. Best practices

1. **One workspace per environment** — dev, staging, and prod workspaces isolate data; developers can query dev logs without risk of seeing prod data.
2. **Enable Application Insights from day one** — adding instrumentation after an incident is too late; the data is not retroactive.
3. **Alert on SLO, not on resource** — alert on `5xx rate > 1 %` not on `CPU > 80 %`; CPU is a symptom, the SLO breach is the signal.
4. **Use `Basic` table plan for verbose logs** — `AppServiceConsoleLogs` can be very high volume; set the table plan to `Basic` for ingest-only archival.
5. **Test alerts regularly** — an action group with a wrong email address is worse than no alert; send a test notification from the action group monthly.

## 11. Knowledge check

1. The Azure Monitor Agent (AMA) replaces:
   a) Application Insights  b) The Log Analytics agent (MMA/OMS)  c) Diagnostic settings  d) Activity Log

2. Application Insights data for a workspace-based component is stored:
   a) In a separate proprietary store  b) In the same Log Analytics workspace  c) In a storage account  d) In Event Hub

3. A metric alert fires based on:
   a) KQL query results on logs  b) Resource metric values over a time window  c) Activity Log events  d) Application Insights traces

4. The KQL operator `summarize` is used to:
   a) Filter rows by a condition  b) Aggregate data, for example computing counts or averages per time bucket  c) Join two tables  d) Sort results

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a KQL query that finds the top 5 error messages from the inventory-api in the last 24 hours, grouped by exception type.
2. Create a log-based alert that fires when the count of PostgreSQL slow queries (duration > 2 seconds) exceeds 5 in a 10-minute window.
3. Build an Azure Monitor Workbook that shows request rate, error rate, and p95 latency on a single dashboard page.

## 13. Lesson summary

Azure Monitor provides metrics (CPU, request count) and logs (App Service HTTP logs, PostgreSQL logs, Application Insights telemetry). Diagnostic settings route resource logs to a Log Analytics workspace for KQL querying. Application Insights instruments the app layer for distributed tracing. KQL queries answer questions like "what broke and when" across all Brewbase services. Alerts on SLO-level signals (5xx rate, slow query count) trigger action groups that notify the on-call engineer. Brewbase is now fully observable.

## 14. Further learning

- [Azure Monitor overview](https://learn.microsoft.com/en-us/azure/azure-monitor/overview)
- [KQL quick reference](https://learn.microsoft.com/en-us/azure/data-explorer/kql-quick-reference)
- [Application Insights overview](https://learn.microsoft.com/en-us/azure/azure-monitor/app/app-insights-overview)
- [Azure Monitor Agent overview](https://learn.microsoft.com/en-us/azure/azure-monitor/agents/azure-monitor-agent-overview)

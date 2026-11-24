---
lesson: C18-L21
type: answers
---

# L21 Answers — Azure Monitor, Log Analytics, and Application Insights

**Q1.** What is the difference between diagnostic settings and the Azure Monitor Agent (AMA)?

Diagnostic settings are a platform-level mechanism that forward resource-level metrics and logs (such as PostgreSQL slow queries or App Service HTTP logs) directly to a Log Analytics workspace, storage account, or Event Hub — no agent required. The Azure Monitor Agent (AMA) runs on VMs and collects guest OS metrics (CPU, memory, disk) and custom log files defined in Data Collection Rules (DCRs). Both are needed for full Brewbase observability: diagnostic settings for platform services, AMA for VM guest metrics.

**Q2.** Write a KQL query that returns the count of Brewbase HTTP 5xx errors per hour over the last 24 hours.

```kql
AppRequests
| where TimeGenerated > ago(24h)
| where ResultCode startswith "5"
| summarize ErrorCount = count() by bin(TimeGenerated, 1h)
| render timechart
```

**Q3.** What is the difference between a metric alert and a log alert in Azure Monitor?

A metric alert evaluates a numeric time-series metric (such as CPU percentage or HTTP 5xx rate) against a threshold using near-real-time data, with evaluation frequency as low as 1 minute. A log alert runs a KQL query against a Log Analytics workspace on a schedule (minimum 1 minute) and fires when the query result meets a condition. Log alerts are more flexible (any KQL expression) but have higher latency and cost more.

**Q4.** A Brewbase developer enables Application Insights on the orders API. What two things must be configured to send telemetry to the workspace-based Application Insights resource?

1. The `APPLICATIONINSIGHTS_CONNECTION_STRING` application setting, set to the connection string from the Application Insights resource (not the deprecated instrumentation key).
2. The Application Insights SDK or the auto-instrumentation agent must be enabled in the runtime. For .NET on App Service, this can be done via the portal's Application Insights blade without code changes.

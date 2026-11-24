---
id: C18-L24
title: "Troubleshooting: what changed, and why did nobody get alerted?"
course: C18
module: C18-M5
lesson_number: 24
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

The inventory-api is returning 500 errors. The alert should have fired 20 minutes ago. It did not. Someone changed an app setting, the app broke, and the alert was misconfigured. This lesson teaches how to reconstruct a configuration change timeline from the Activity Log and Azure Resource Graph change history, correlate the change with application failures using KQL in Application Insights, and fix an alert that did not fire by correcting its scope, threshold, or action group.

## 2. Prerequisites

- Completed L21 (Azure Monitor, Application Insights, alert rules)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Query the Activity Log and change history to identify who changed what and when
2. Correlate a configuration change with an application failure using KQL
3. Fix a misconfigured alert (wrong scope, threshold, missing action group receivers)
4. Write an evidence-based incident note with a UTC timeline
5. Explain the difference between an alert not firing and an alert being correct but suppressed

## 4. Conceptual explanation

### Activity Log

The Activity Log records every control-plane operation on Azure resources: who called which API, what the payload was, and what the result was. Retention is 90 days. Query with:
```
az monitor activity-log list --resource-group <rg> --start-time 2026-11-24T00:00:00Z
```

Key fields: `caller`, `operationName`, `status`, `eventTimestamp`, `resourceId`.

### Azure Resource Graph change history

Resource Graph records configuration changes at the resource level. Access via:
```
az graph query -q "
resourcechanges
| where resourceId contains 'inventory-api'
| order by properties.changeAttributes.timestamp desc
| take 20"
```

Change history shows the before and after values of changed properties, not just the fact that a change occurred.

### Correlating change with failure in KQL

```kql
let change_time = datetime(2026-11-24T14:32:00Z);
requests
| where timestamp between (change_time - 5m .. change_time + 30m)
| summarize count(), errors=countif(success == false)
  by bin(timestamp, 1m)
| render timechart
```

If errors spike at the change time, the change is the likely cause.

### Alert troubleshooting checklist

1. **Wrong scope** — alert is on the resource group, but the resource that changed is in a different group
2. **Wrong metric** — `Http5xx` vs `Http5xx` count — check the aggregation type
3. **Threshold too high** — 100 errors/5min vs 10 errors/5min
4. **Action group has no receivers** — email address removed or webhook URL stale
5. **Alert processing rule suppressing alerts** — a maintenance window rule is still active

## 5. Architecture and working principles

```mermaid
flowchart TD
    Change[App setting changed\nby second identity] --> ActivityLog[Activity Log:\nMicrosoft.Web/sites/config/write]
    ActivityLog --> KQL[KQL: join change time\nwith Application Insights errors]
    KQL --> Correl[Error spike at 14:32 UTC\ncorrelates with change]
    Alert[Alert: Http5xx > 10] --> Scope{Correct scope?}
    Scope -- Wrong RG --> FixScope[Fix: change scope to correct resource]
    Scope -- Correct --> AG{Action group receivers?}
    AG -- Empty --> FixAG[Fix: add email to action group]
    AG -- OK --> Threshold{Threshold correct?}
    Threshold -- Too high --> FixThreshold[Fix: lower threshold to 5]
```

## 6. Real-world engineering examples

**Alert suppressed by maintenance window:** A DevOps team set up a Defender for Cloud maintenance window for a Saturday patching window (22:00-06:00). The alert processing rule silenced all alerts. When a production incident started at 23:30 on Saturday, no alert fired. The team received the first alert notification at 06:01. Maintenance windows must be scoped narrowly and time-limited.

**Change history saves the postmortem:** An SRE team received a "who broke this?" question after a 90-minute outage. The Activity Log showed that at 14:32 UTC, a service principal named `brewbase-deploy-sp` changed `DB_PASSWORD` to an empty string via an Azure Pipelines deployment. The pipeline had an incorrect secret reference. Azure Resource Graph change history showed the before and after values, making the root cause unambiguous.

**Brewbase context:** The setup script changes the `DB_PASSWORD` app setting to an empty string using a second identity. The alert is configured on the wrong resource group (the network RG instead of the app RG), so it never fires even though errors are spiking.

## 7. Technical demonstration

```bash
# INCIDENT INVESTIGATION

# 1. Find who changed the App Service settings in the last 2 hours
az monitor activity-log list \
  --resource-group brewbase-dev-app-rg \
  --start-time "$(date -u -d '-2 hours' +%Y-%m-%dT%H:%M:%SZ)" \
  --query "[?operationName.value=='Microsoft.Web/sites/config/write']
           | [].{time:eventTimestamp,caller:caller,status:status.value}" -o table

# 2. Azure Resource Graph: get change history for the inventory-api
az extension add --name resource-graph 2>/dev/null || true
az graph query -q "
resourcechanges
| where resourceId =~ '/subscriptions/$(az account show --query id -o tsv)/resourceGroups/brewbase-dev-app-rg/providers/Microsoft.Web/sites/brewbase-dev-inventory-api'
| order by properties.changeAttributes.timestamp desc
| project timestamp=properties.changeAttributes.timestamp,
           initiatedBy=properties.changeAttributes.initiatedBy.objectId,
           changedProperties=properties.changes
| take 5" --output table

# 3. KQL: correlate change time with error spike
# (Run in Application Insights → Logs)
# let change_time = datetime(2026-11-24T14:32:00Z);
# requests
# | where timestamp between (change_time - 5m .. change_time + 30m)
# | summarize total=count(), errors=countif(success == false) by bin(timestamp, 1m)
# | extend error_pct = todouble(errors)/total*100
# | render timechart

# Using CLI:
az monitor app-insights query \
  --app brewbase-dev-insights \
  --resource-group brewbase-dev-app-rg \
  --analytics-query "
let change_time = ago(1h);
requests
| where timestamp > change_time - 5m
| summarize total=count(), errors=countif(success == false)
  by bin(timestamp, 1m)
| extend error_pct = round(todouble(errors)/total*100,1)"

# 4. Fix the alert scope (move from network RG to app RG)
APPSVC_ID=$(az webapp show \
  --name brewbase-dev-inventory-api \
  --resource-group brewbase-dev-app-rg --query id -o tsv)

az monitor metrics alert update \
  --name brewbase-5xx-alert \
  --resource-group brewbase-dev-app-rg \
  --add-action "$(az monitor action-group show \
    --name brewbase-dev-oncall \
    --resource-group brewbase-dev-app-rg --query id -o tsv)"

# 5. Fix the action group (add email receiver)
az monitor action-group update \
  --name brewbase-dev-oncall \
  --resource-group brewbase-dev-app-rg \
  --add-action email oncall oncall@brewbase.example

# 6. Send a test notification
az monitor action-group send-test-notifications \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-oncall \
  --alert-type Metric

# 7. Fix the app: restore the correct DB_PASSWORD value
KV_NAME=$(az keyvault list --resource-group brewbase-dev-data-rg --query "[0].name" -o tsv)
az webapp config appsettings set \
  --name brewbase-dev-inventory-api \
  --resource-group brewbase-dev-app-rg \
  --settings DB_PASSWORD="@Microsoft.KeyVault(SecretUri=https://$KV_NAME.vault.azure.net/secrets/db-password/)"
```

## 8. Hands-on lab

See [labs/LAB24_Inventory_API_errors_after_an_unannounced_change/README.md](../labs/LAB24_Inventory_API_errors_after_an_unannounced_change/README.md).

**Goal:** A setup script breaks the inventory-api and misconfigures the alert. Find the change using the Activity Log, correlate it with error spikes using KQL, restore service, and fix the alert so a repeat fault fires within 5 minutes.

**Success criteria:**
- Incident note with a UTC timeline showing the change and the fix
- Alert fires when the fault is re-introduced after the fix
- Action group email is received within 5 minutes of the fault

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Searching Activity Log with wrong time range | Change not found | Activity Log timestamps are UTC; ensure the time range is wide enough |
| Alert scope on resource group instead of resource | Alert fires for all resources in the group, or not for the right one | Scope the alert to the specific resource ID |
| Action group email soft-bounced | No email received | Use `az monitor action-group send-test-notifications` to verify delivery |
| Maintenance window still active | All alerts suppressed | Check alert processing rules: `az monitor alert-processing-rule list` |
| Correlating wrong Application Insights resource | KQL returns no data | Confirm the app sends to the correct Application Insights component |

## 10. Best practices

1. **Write timelines in UTC always** — mixing timezones in an incident note causes confusion; every timestamp is UTC.
2. **Resource Graph change history is not Activity Log** — the Activity Log tells you who called the API; change history tells you what the resource configuration looked like before and after.
3. **Test action groups monthly** — send a test notification; a silent action group is worse than no alerting because it creates false confidence.
4. **Never scope an alert to a resource group if you mean a single resource** — a resource group scope triggers on any resource in the group; it may fire for the wrong reason or miss the right one.
5. **Blameless incident notes** — the note records what happened, not who is at fault; focus on the evidence (Activity Log, change history, KQL) and the fix.

## 11. Knowledge check

1. Azure Resource Graph change history shows:
   a) Only who changed a resource  b) The before and after values of changed resource configuration properties  c) Application logs at the time of a change  d) Network flow logs before and after a change

2. An alert that fires correctly but no email arrives is most likely caused by:
   a) Wrong alert scope  b) Wrong threshold  c) Action group with no receivers or incorrect email addresses  d) The alert is suppressed by an alert processing rule

3. The Activity Log retention period is:
   a) 7 days  b) 30 days  c) 90 days  d) 365 days

4. When correlating a change with an error spike in KQL, the correct approach is:
   a) Search for the change in Application Insights  b) Time-window the requests table around the change time and check for an error rate increase  c) Query the Activity Log with KQL  d) Run `az monitor diagnostics check`

**Answers:** 1-b, 2-c, 3-c, 4-b

## 12. Practical assignment

1. Use `az graph query` with the `resourcechanges` table to list all configuration changes on the Brewbase resource group in the last 7 days, and identify any change made outside business hours.
2. Create an Azure Monitor Workbook that shows the Activity Log filtered to `Write` and `Delete` operations alongside Application Insights error rate on the same timeline.
3. Set up an alert processing rule that suppresses all Brewbase alerts during a Saturday 02:00-06:00 UTC maintenance window, then verify it suppresses a test notification.

## 13. Lesson summary

When an alert does not fire during an incident, the investigation has two threads: find the change that caused the failure (Activity Log + Resource Graph change history), and fix the alert configuration (scope, threshold, action group). KQL correlates the change time with error spikes in Application Insights. Incident notes are always in UTC, blameless, and evidence-driven. Alert testing (send test notification) must be a regular practice, not a reactive one. After this lesson, the Brewbase alert fires within 5 minutes of any 5xx error spike on the inventory-api.

## 14. Further learning

- [Activity Log reference](https://learn.microsoft.com/en-us/azure/azure-monitor/essentials/activity-log)
- [Azure Resource Graph change history](https://learn.microsoft.com/en-us/azure/governance/resource-graph/how-to/get-resource-changes)
- [Alert processing rules](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-processing-rules)
- [KQL tutorial](https://learn.microsoft.com/en-us/azure/data-explorer/kusto/query/tutorials/learn-common-operators)

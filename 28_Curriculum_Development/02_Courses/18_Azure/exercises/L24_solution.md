---
lesson: C18-L24
type: solution
---

# L24 Solution — Correlating changes with the error spike

```bash
# 1. Query Activity Log for resource deletions in the last 2 hours
SUBSCRIPTION=$(az account show --query id -o tsv)
START=$(date -u -d "-2 hours" '+%Y-%m-%dT%H:%M:%SZ')

az monitor activity-log list \
  --subscription $SUBSCRIPTION \
  --start-time $START \
  --filter "eventName.value eq 'Delete'" \
  --query "[].{time:eventTimestamp,caller:caller,operation:operationName.localizedValue,resource:resourceId}" \
  -o table

# 2. Check Resource Graph for property-level changes (last 24h)
# Run in Azure portal Resource Graph Explorer or via az rest:
az graph query -q "
  resourcechanges
  | where properties.changeType == 'Update'
  | where properties.targetResourceId contains 'nsg'
  | where properties.changeAttributes.timestamp > ago(2h)
  | project timestamp=properties.changeAttributes.timestamp,
            resourceId=properties.targetResourceId,
            changes=properties.changes
  | order by timestamp desc
  | limit 10
"

# 3. KQL — correlate change events with HTTP 5xx spike (run in Log Analytics)
# let changeTime = todatetime('2026-11-24T14:23:00Z');
# AppRequests
# | where TimeGenerated between ((changeTime - 30m) .. (changeTime + 30m))
# | summarize TotalRequests=count(), Errors=countif(ResultCode startswith "5")
#     by bin(TimeGenerated, 1m)
# | extend ErrorRate = todouble(Errors)/TotalRequests
# | render timechart

# 4. Create activity log alert for VM deletion
RG="brewbase-dev-shared-rg"
az monitor activity-log alert create \
  --name "brewbase-vm-delete-alert" \
  --resource-group $RG \
  --scope /subscriptions/$(az account show --query id -o tsv)/resourceGroups/brewbase-dev-app-rg \
  --condition category=Administrative operationName=Microsoft.Compute/virtualMachines/delete \
  --action-group $(az monitor action-group show \
    --resource-group $RG --name brewbase-oncall-ag --query id -o tsv)

# 5. Verify action group has a working webhook
az monitor action-group show \
  --resource-group $RG \
  --name brewbase-oncall-ag \
  --query webhookReceivers -o json
```

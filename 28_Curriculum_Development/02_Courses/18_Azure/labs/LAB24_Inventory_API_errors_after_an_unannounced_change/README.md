# LAB24 — Inventory API errors after an unannounced change

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L24  
**Tier:** cloud-free  
**Estimated time:** 60 minutes

## Objective

A script injects a change to the inventory API's App Service (removes a required app setting, causing 500 errors). Using the Azure Activity Log, Resource Graph change history, and KQL in Log Analytics, correlate the error spike with the change and identify what was removed.

## Prerequisites

- Completed LAB16 (App Service), LAB21 (Log Analytics and Application Insights)
- Run the fault-injection script (see Step 1)

## Injected fault

The script removes `CONNECTIONSTRINGS__DEFAULT` from the App Service app settings, causing the .NET app to fail with a database connection error on every request.

## Steps

### 1. Run the fault-injection script

```bash
bash setup-lab24.sh
# Script removes the connection string setting and records the timestamp
FAULT_TIME=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
echo "Fault injected at: $FAULT_TIME"
```

### 2. Observe the error spike in Application Insights

```kql
-- Run in Log Analytics workspace
AppRequests
| where TimeGenerated > ago(1h)
| where ResultCode startswith "5"
| summarize TotalErrors = count() by bin(TimeGenerated, 1m)
| render timechart
```

### 3. Identify the change in the Activity Log

```bash
START=$(date -u -d "-30 minutes" '+%Y-%m-%dT%H:%M:%SZ')
az monitor activity-log list \
  --resource-group brewbase-dev-app-rg \
  --start-time $START \
  --query "[?contains(operationName.value,'Write') || contains(operationName.value,'Delete')].{time:eventTimestamp,caller:caller,op:operationName.localizedValue}" \
  -o table
# Look for a 'Write' operation on the App Service around the error spike time
```

### 4. Use Resource Graph to see what changed

```bash
az graph query -q "
  resourcechanges
  | where properties.targetResourceId contains 'brewbase-dev-inventory-api'
  | where properties.changeAttributes.timestamp > ago(1h)
  | project timestamp=properties.changeAttributes.timestamp,
            changeType=properties.changeType,
            changes=properties.changes
  | order by timestamp desc | limit 5
"
# Should show the connection string setting was removed
```

### 5. Fix: restore the missing app setting

```bash
KV="<key-vault-name>"
SECRET_URI=$(az keyvault secret show \
  --vault-name $KV --name pg-connection-string --query id -o tsv)
az webapp config appsettings set \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-inventory-api \
  --settings "CONNECTIONSTRINGS__DEFAULT=@Microsoft.KeyVault(SecretUri=${SECRET_URI})"
# Errors should stop within 1-2 minutes
```

### 6. Create an Activity Log alert for future protection

```bash
RG="brewbase-dev-shared-rg"
APP_ID=$(az webapp show --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-inventory-api --query id -o tsv)
az monitor activity-log alert create \
  --name "brewbase-appsettings-change-alert" \
  --resource-group $RG --scope $APP_ID \
  --condition "category=Administrative operationName=Microsoft.Web/sites/config/write"
```

## Verification

- Activity Log shows the change was made by the setup script
- KQL confirms error rate returned to 0 after restoring the app setting
- Activity Log alert created

## Clean up

No separate clean up — resources shared with subsequent labs.

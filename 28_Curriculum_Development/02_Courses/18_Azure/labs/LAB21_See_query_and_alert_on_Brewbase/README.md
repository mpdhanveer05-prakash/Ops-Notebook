# LAB21 — See, query and alert on Brewbase

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L21  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

Create a Log Analytics workspace and workspace-based Application Insights resource. Connect the inventory API App Service. Run three KQL queries (5xx errors, slow requests, dependency failures). Create a metric alert for HTTP 5xx rate and test it by deploying a broken endpoint.

## Prerequisites

- Completed LAB16 (App Service for inventory API)

## Steps

### 1. Create the workspace and Application Insights

```bash
RG="brewbase-dev-shared-rg"
LOC="eastus"
WORKSPACE="brewbase-dev-law"
AI="brewbase-dev-ai"

az group create --name $RG --location $LOC --tags env=dev project=brewbase
az monitor log-analytics workspace create \
  --resource-group $RG --workspace-name $WORKSPACE \
  --location $LOC --retention-time 90

LAW_ID=$(az monitor log-analytics workspace show \
  --resource-group $RG --workspace-name $WORKSPACE --query id -o tsv)

az monitor app-insights component create \
  --app $AI --location $LOC --resource-group $RG --workspace $LAW_ID
```

### 2. Connect App Service to Application Insights

```bash
AI_CONN=$(az monitor app-insights component show \
  --app $AI --resource-group $RG --query connectionString -o tsv)

az webapp config appsettings set \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-inventory-api \
  --settings APPLICATIONINSIGHTS_CONNECTION_STRING="$AI_CONN"
```

### 3. Configure App Service diagnostic settings

```bash
APP_ID=$(az webapp show \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-inventory-api --query id -o tsv)

az monitor diagnostic-settings create \
  --resource $APP_ID --name brewbase-app-diag \
  --workspace $LAW_ID \
  --logs '[{"category":"AppServiceHTTPLogs","enabled":true},{"category":"AppServiceAppLogs","enabled":true}]' \
  --metrics '[{"category":"AllMetrics","enabled":true}]'
```

### 4. Run KQL queries in Log Analytics

```kql
-- Query 1: HTTP 5xx errors per hour (last 24h)
AppRequests
| where TimeGenerated > ago(24h)
| where ResultCode startswith "5"
| summarize ErrorCount = count() by bin(TimeGenerated, 1h)
| render timechart

-- Query 2: Slow requests (> 500ms)
AppRequests
| where DurationMs > 500
| project TimeGenerated, Name, DurationMs, ResultCode
| order by DurationMs desc
| limit 20

-- Query 3: Dependency failures
AppDependencies
| where Success == false
| summarize FailureCount = count() by Target, Name, bin(TimeGenerated, 15m)
| order by FailureCount desc
```

### 5. Create a metric alert for HTTP 5xx

```bash
az monitor metrics alert create \
  --resource-group $RG --name "brewbase-http5xx-alert" \
  --scopes $APP_ID \
  --condition "count requests/failed > 5" \
  --window-size 5m --evaluation-frequency 1m \
  --severity 2 --description "Brewbase HTTP 5xx rate exceeded"
```

### 6. Test the alert by calling a non-existent endpoint

```bash
for i in $(seq 1 10); do
  curl -s -o /dev/null "https://brewbase-dev-inventory-api.azurewebsites.net/does-not-exist"
  sleep 1
done
# Wait 5 minutes: alert should fire and send email notification
```

## Verification

- Application Insights showing requests in the Live Metrics stream
- KQL queries return results after a few minutes of traffic
- Alert fires when 5xx count exceeds threshold

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```

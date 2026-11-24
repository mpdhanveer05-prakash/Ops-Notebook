---
lesson: C18-L21
type: solution
---

# L21 Solution — Enabling observability for Brewbase

```bash
RG="brewbase-dev-shared-rg"
LOC="eastus"
WORKSPACE="brewbase-dev-law"
AI="brewbase-dev-ai"
APP="brewbase-dev-inventory-api"
RG_APP="brewbase-dev-app-rg"

# 1. Create Log Analytics workspace
az monitor log-analytics workspace create \
  --resource-group $RG \
  --workspace-name $WORKSPACE \
  --location $LOC \
  --retention-time 90

# 2. Create workspace-based Application Insights
LAW_ID=$(az monitor log-analytics workspace show \
  --resource-group $RG --workspace-name $WORKSPACE --query id -o tsv)

az monitor app-insights component create \
  --app $AI \
  --location $LOC \
  --resource-group $RG \
  --workspace $LAW_ID

# 3. Connect App Service to Application Insights
AI_CONN=$(az monitor app-insights component show \
  --app $AI --resource-group $RG \
  --query connectionString -o tsv)

az webapp config appsettings set \
  --resource-group $RG_APP --name $APP \
  --settings APPLICATIONINSIGHTS_CONNECTION_STRING="$AI_CONN"

# 4. Configure diagnostic settings for App Service to Log Analytics
APP_ID=$(az webapp show --resource-group $RG_APP --name $APP --query id -o tsv)
az monitor diagnostic-settings create \
  --resource $APP_ID \
  --name "brewbase-app-diag" \
  --workspace $LAW_ID \
  --logs '[{"category":"AppServiceHTTPLogs","enabled":true},{"category":"AppServiceAppLogs","enabled":true}]' \
  --metrics '[{"category":"AllMetrics","enabled":true}]'

# 5. Create a metric alert for HTTP 5xx errors
az monitor metrics alert create \
  --resource-group $RG \
  --name "brewbase-http5xx-alert" \
  --scopes $APP_ID \
  --condition "count requests/failed > 10" \
  --window-size 5m \
  --evaluation-frequency 1m \
  --severity 2 \
  --description "Brewbase inventory API HTTP 5xx rate exceeded threshold"

# 6. Example KQL: 5xx errors per hour (run in Log Analytics)
# AppRequests
# | where TimeGenerated > ago(24h)
# | where ResultCode startswith "5"
# | summarize ErrorCount = count() by bin(TimeGenerated, 1h)
# | render timechart
```

---
lesson: C18-L20
type: solution
---

# L20 Solution — Fixing Brewbase platform startup failures

```bash
RG_APP="brewbase-dev-app-rg"
APP="brewbase-dev-inventory-api"
KV="brewbase-dev-kv"
ACR="brewbasedevacr"
CA="brewbase-dev-orders-ca"

# FAULT 1: App Service returns 503 — set WEBSITES_PORT
# Check current port setting:
az webapp config appsettings list \
  --resource-group $RG_APP --name $APP \
  --query "[?name=='WEBSITES_PORT']" -o table

# Fix: set the correct port the .NET app binds to
az webapp config appsettings set \
  --resource-group $RG_APP --name $APP \
  --settings WEBSITES_PORT=8080

# Restart the app
az webapp restart --resource-group $RG_APP --name $APP

# FAULT 2: Key Vault reference stuck at Initializing
# Check managed identity
APP_OID=$(az webapp identity show \
  --resource-group $RG_APP --name $APP --query principalId -o tsv)

# Assign Key Vault Secrets User if missing
az role assignment create \
  --assignee $APP_OID \
  --role "Key Vault Secrets User" \
  --scope $(az keyvault show --name $KV --query id -o tsv)

# If firewall is blocking — add App Service outbound IPs:
OUTBOUND_IPS=$(az webapp show \
  --resource-group $RG_APP --name $APP \
  --query possibleOutboundIpAddresses -o tsv | tr ',' '\n')
for IP in $OUTBOUND_IPS; do
  az keyvault network-rule add --name $KV --ip-address "${IP}/32"
done

# FAULT 3: Container App revision pull failure — assign AcrPull
CA_OID=$(az containerapp identity show \
  --resource-group $RG_APP --name $CA --query principalId -o tsv)
ACR_ID=$(az acr show \
  --resource-group $RG_APP --name $ACR --query id -o tsv)
az role assignment create \
  --assignee $CA_OID \
  --role AcrPull \
  --scope $ACR_ID

# Force a new revision to trigger a fresh image pull
az containerapp update \
  --resource-group $RG_APP --name $CA \
  --set-env-vars FORCE_REDEPLOY=$(date +%s)
```

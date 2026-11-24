# LAB20 — Three Brewbase services that will not start

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L20  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

Three pre-deployed Brewbase services have startup faults: the App Service returns 503 (`WEBSITES_PORT` wrong), the Container App revision is `Failed` (AcrPull missing), and the Function App host is `Unhealthy` (Service Bus connection string misconfigured). Diagnose and fix each.

## Prerequisites

- Completed LAB16 (App Service), LAB18 (Container App), LAB17 (Function App)
- Run the fault-injection script (see Step 1)

## Injected faults

| # | Service | Fault |
|---|---------|-------|
| 1 | App Service | `WEBSITES_PORT=3000` but app binds on 8080 |
| 2 | Container App | Managed identity missing `AcrPull` role on ACR |
| 3 | Function App | `ServiceBusTrigger__fullyQualifiedNamespace` is empty |

## Steps

### 1. Run the fault-injection script

```bash
bash setup-lab20.sh
# Injects the three faults on the pre-deployed services
```

### 2. Fix fault 1 — App Service wrong port

```bash
# Check the current port setting:
az webapp config appsettings list \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-inventory-api \
  --query "[?name=='WEBSITES_PORT'].value" -o tsv
# Fix:
az webapp config appsettings set \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-inventory-api \
  --settings WEBSITES_PORT=8080
az webapp restart --resource-group brewbase-dev-app-rg --name brewbase-dev-inventory-api
# Verify:
curl -I "https://brewbase-dev-inventory-api.azurewebsites.net/healthz"
```

### 3. Fix fault 2 — Container App AcrPull missing

```bash
CA="brewbase-dev-orders-ca"
ACR=$(az acr list --resource-group brewbase-dev-app-rg --query "[0].name" -o tsv)
CA_OID=$(az containerapp identity show \
  --resource-group brewbase-dev-app-rg --name $CA --query principalId -o tsv)
ACR_ID=$(az acr show --resource-group brewbase-dev-app-rg --name $ACR --query id -o tsv)
az role assignment create --assignee $CA_OID --role AcrPull --scope $ACR_ID
# Force new revision:
az containerapp update \
  --resource-group brewbase-dev-app-rg --name $CA \
  --set-env-vars FORCE_REDEPLOY=$(date +%s)
```

### 4. Fix fault 3 — Function App missing Service Bus connection

```bash
SB_NS=$(az servicebus namespace list \
  --resource-group brewbase-dev-shared-rg --query "[0].name" -o tsv)
az functionapp config appsettings set \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-notify-fn \
  --settings "ServiceBusTrigger__fullyQualifiedNamespace=${SB_NS}.servicebus.windows.net"
# Verify host status:
curl -s "https://brewbase-dev-notify-fn.azurewebsites.net/admin/host/status" \
  -H "x-functions-key: $(az functionapp function keys list \
    --resource-group brewbase-dev-app-rg \
    --name brewbase-dev-notify-fn --function-name process_order_notification \
    --query default -o tsv)" | jq .state
# Expected: "Running"
```

## Verification

- App Service `/healthz` returns 200
- Container App revision status: `Running`
- Function App host state: `Running`

## Clean up

```bash
az group delete --name brewbase-dev-app-rg --yes --no-wait
```

---
lesson: C18-L28
type: solution
---

# L28 Solution — Game day: diagnosing and fixing all three faults

```bash
RG_NET="brewbase-dev-network-rg"
RG_APP="brewbase-dev-app-rg"
RG_DATA="brewbase-dev-data-rg"
KV="brewbase-dev-kv"
APP="brewbase-dev-orders-ca"

echo "=== STEP 1: Diagnose DNS (Fault 3 — DNS link removed) ==="
# Check if private DNS zone has a VNet link
az network private-dns link vnet list \
  --resource-group $RG_NET \
  --zone-name "privatelink.postgres.database.azure.com" \
  --query "[].{name:name,state:registrationEnabled,vnet:virtualNetwork.id}" -o table
# If no link: re-create it
az network private-dns link vnet create \
  --resource-group $RG_NET \
  --zone-name "privatelink.postgres.database.azure.com" \
  --name link-spoke-vnet \
  --virtual-network brewbase-dev-vnet \
  --registration-enabled false

# Verify: nslookup from inside the VNet should return 10.10.3.x
echo "DNS fix applied."

echo "=== STEP 2: Diagnose NSG (Fault 2 — DenyAll rule added) ==="
# Check for high-priority deny rules on data-nsg
az network nsg rule list \
  --resource-group $RG_NET \
  --nsg-name data-nsg \
  --query "[?access=='Deny' && priority < \`200\`].{name:name,priority:priority}" \
  -o table

# Fix: move the DenyAll rule to low priority (4096)
az network nsg rule update \
  --resource-group $RG_NET \
  --nsg-name data-nsg \
  --name DenyAllInbound \
  --priority 4096

# Verify connectivity
az network watcher test-ip-flow \
  --resource-group $RG_APP \
  --vm brewbase-dev-app-vm01 \
  --direction Outbound --protocol TCP \
  --local 10.10.2.4:1234 --remote 10.10.3.5:5432
# Expected: "Access: Allow"
echo "NSG fix applied."

echo "=== STEP 3: Diagnose Identity (Fault 1 — Key Vault role removed) ==="
APP_OID=$(az containerapp identity show \
  --resource-group $RG_APP --name $APP --query principalId -o tsv)
KV_ID=$(az keyvault show --name $KV --query id -o tsv)

az role assignment list \
  --assignee $APP_OID --scope $KV_ID \
  --query "[?roleDefinitionName=='Key Vault Secrets User'].roleDefinitionName" -o tsv
# If empty: re-create the assignment
az role assignment create \
  --assignee $APP_OID \
  --role "Key Vault Secrets User" \
  --scope $KV_ID

echo "Identity fix applied."

echo "=== VERIFICATION ==="
# Restart the Container App to force fresh Key Vault reference resolution
az containerapp update \
  --resource-group $RG_APP --name $APP \
  --set-env-vars GAMEDAY_RESET=$(date +%s)

# Verify: check that the app returns 200
sleep 30
curl -sf "https://$(az containerapp show \
  --resource-group $RG_APP --name $APP \
  --query properties.configuration.ingress.fqdn -o tsv)/healthz"
echo "All three faults resolved."
```

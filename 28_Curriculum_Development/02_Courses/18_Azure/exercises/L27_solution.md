---
lesson: C18-L27
type: solution
---

# L27 Solution — Capstone verification commands

```bash
# STAGE 1 CHECKS — Network foundation
echo "=== Stage 1: Network ==="
az network vnet show \
  --resource-group brewbase-dev-network-rg \
  --name brewbase-dev-vnet \
  --query addressSpace.addressPrefixes -o tsv
# Expected: 10.10.0.0/16

for SUBNET in web-subnet app-subnet data-subnet mgmt-subnet AzureBastionSubnet; do
  PREFIX=$(az network vnet subnet show \
    --resource-group brewbase-dev-network-rg \
    --vnet-name brewbase-dev-vnet \
    --name $SUBNET --query addressPrefix -o tsv 2>/dev/null)
  echo "$SUBNET: $PREFIX"
done

# STAGE 2 CHECKS — Data layer
echo "=== Stage 2: Data ==="
az postgres flexible-server show \
  --resource-group brewbase-dev-data-rg \
  --name brewbase-dev-pg \
  --query "{ha:highAvailability.mode,state:state}" -o json
# Expected: ha=ZoneRedundant, state=Ready

# STAGE 3 CHECKS — Application platform
echo "=== Stage 3: App Platform ==="
CA_OID=$(az containerapp identity show \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-orders-ca --query principalId -o tsv)
az role assignment list \
  --assignee $CA_OID \
  --query "[?roleDefinitionName=='AcrPull'].roleDefinitionName" -o tsv
# Expected: AcrPull

# STAGE 4 — Zone resilience test
echo "=== Stage 4: Zone resilience test ==="
ZONE1_IDS=$(az vmss list-instances \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --query "[?zones[0]=='1'].instanceId" -o tsv | tr '\n' ' ')

# Deallocate zone 1
az vmss deallocate \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --instance-ids $ZONE1_IDS

echo "Zone 1 deallocated. Run load test for 60 seconds."
echo "Target: < 1% HTTP 5xx responses"
sleep 60

# Restore zone 1
az vmss start \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --instance-ids $ZONE1_IDS

# STAGE 5 — Teardown
echo "=== Stage 5: Teardown ==="
for RG in brewbase-dev-app-rg brewbase-dev-data-rg brewbase-dev-network-rg brewbase-dev-shared-rg; do
  echo "Deleting $RG ..."
  az group delete --name $RG --yes --no-wait
done
echo "Teardown initiated. Run 'az group list --query \"[?starts_with(name,\"brewbase\")]\"' to verify deletion."
```

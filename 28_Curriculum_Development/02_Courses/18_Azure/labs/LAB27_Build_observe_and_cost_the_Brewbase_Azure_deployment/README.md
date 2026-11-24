# LAB27 — Build, observe and cost the Brewbase Azure deployment

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L27  
**Tier:** cloud-paid  
**Estimated time:** 240 minutes

## Objective

Build the complete zone-redundant Brewbase production architecture across five stages. Each stage has a verification checkpoint. Stage 4 runs a zone resilience test; the target is fewer than 1% failed requests when zone 1 is deallocated. Stage 5 tears down all resources and verifies deletion.

## Prerequisites

- All C18-M1 through C18-M5 labs completed
- Budget alert configured (LAB25)

## Stages

### Stage 1 — Network foundation (45 min)

```bash
# Deploy VNet, subnets, NSGs, Bastion, hub VNet and peering
bash stages/stage1_network.sh
# Verify:
bash stages/verify1_network.sh
# Expected: "Stage 1: PASS"
```

### Stage 2 — Data layer (60 min)

```bash
# Deploy PostgreSQL ZR-HA, Redis Standard, Service Bus, Key Vault
bash stages/stage2_data.sh
# Verify:
bash stages/verify2_data.sh
# Expected: "Stage 2: PASS"
```

### Stage 3 — Application platform (60 min)

```bash
# Deploy ACR, Container Apps Environment, orders-api CA,
# App Service (inventory-api), Function App (notifications)
bash stages/stage3_apps.sh
# Verify:
bash stages/verify3_apps.sh
# Expected: "Stage 3: PASS"
```

### Stage 4 — Zone resilience test (30 min)

```bash
# 1. Start a load test (curl loop or k6)
while true; do
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" \
    "https://brewbase-dev-inventory-api.azurewebsites.net/healthz")
  echo "$(date +%H:%M:%S): $STATUS"
  sleep 1
done &
LOAD_TEST_PID=$!

# 2. Deallocate zone-1 VMSS instances
ZONE1_IDS=$(az vmss list-instances \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --query "[?zones[0]=='1'].instanceId" -o tsv | tr '\n' ' ')
az vmss deallocate \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --instance-ids $ZONE1_IDS

# 3. Run for 60 seconds and count failures
sleep 60
kill $LOAD_TEST_PID

# 4. Restore zone 1
az vmss start \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --instance-ids $ZONE1_IDS

# Check: < 1% of responses should be non-200
```

### Stage 5 — Teardown and cost verification (15 min)

```bash
# Delete all Brewbase resource groups
for RG in brewbase-dev-app-rg brewbase-dev-data-rg brewbase-dev-network-rg brewbase-dev-shared-rg; do
  az group delete --name $RG --yes --no-wait
  echo "Deletion initiated: $RG"
done

# Wait and verify deletion (allow 5-10 minutes)
sleep 600
az group list --query "[?starts_with(name,'brewbase')].{name:name,state:properties.provisioningState}" -o table
# Expected: empty list
```

## Verification

- Stage 1: VNet, subnets, NSGs, Bastion, hub peering all present
- Stage 2: PostgreSQL HA=ZoneRedundant, Redis running, Service Bus queues created
- Stage 3: All apps return `/healthz` 200; Container App AcrPull assigned
- Stage 4: Zone-1 deallocation causes < 1% failed requests in the 60-second window
- Stage 5: `az group list --query "[?starts_with(name,'brewbase')]"` returns empty

## Cost checkpoint

After teardown, check Cost Management:

```bash
az consumption usage list \
  --start-date $(date +%Y-%m-01) \
  --end-date $(date +%Y-%m-%d) \
  --query "[?contains(instanceName,'brewbase')].{name:instanceName,cost:pretaxCost,currency:currency}" \
  -o table
```

# LAB10 — Repair the Brewbase network

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L10  
**Tier:** cloud-paid  
**Estimated time:** 90 minutes

## Objective

A setup script deploys the Brewbase network with four injected faults. Starting from "the orders API times out and the site is intermittently down," diagnose and repair each fault using Network Watcher tools.

## Prerequisites

- Completed LAB06 and LAB08
- Run the fault-injection script (see Step 1)

## Injected faults

| # | Layer | Fault |
|---|-------|-------|
| 1 | NSG | `DenyAll` inbound rule at priority 100 on `data-nsg` |
| 2 | Routing | UDR on `app-subnet` sending `10.10.3.0/24` to `10.0.9.4` (no appliance) |
| 3 | DNS | Private DNS zone `privatelink.postgres.database.azure.com` not linked to `brewbase-dev-vnet` |
| 4 | Load Balancer | Health probe on port 8080 (app listens on 80) |

## Steps

### 1. Run the fault-injection setup

```bash
# This script deploys the VNet, VMs, LB, and PostgreSQL private endpoint
# then injects the four faults listed above.
# (Script provided by instructor or in course repository)
bash setup-lab10.sh
```

### 2. Diagnose fault 1 — NSG priority inversion

```bash
az network nsg rule list \
  --resource-group brewbase-dev-network-rg --nsg-name data-nsg \
  --query "[?priority < \`200\`].{name:name,priority:priority,access:access}" -o table
# Fix:
az network nsg rule update \
  --resource-group brewbase-dev-network-rg --nsg-name data-nsg \
  --name DenyAllInbound --priority 4096
```

### 3. Diagnose fault 2 — missing UDR next hop

```bash
az network watcher show-next-hop \
  --resource-group brewbase-dev-app-rg --vm brewbase-dev-app-vm01 \
  --source-ip 10.10.2.4 --dest-ip 10.10.3.5
# If nextHopType is None or VirtualAppliance with no appliance: remove the UDR
az network route-table route delete \
  --resource-group brewbase-dev-network-rg --route-table-name app-rt \
  --name data-subnet-route
```

### 4. Diagnose fault 3 — missing DNS link

```bash
az network private-dns link vnet list \
  --resource-group brewbase-dev-network-rg \
  --zone-name "privatelink.postgres.database.azure.com" -o table
# If empty: create the link
az network private-dns link vnet create \
  --resource-group brewbase-dev-network-rg \
  --zone-name "privatelink.postgres.database.azure.com" \
  --name link-spoke-vnet \
  --virtual-network brewbase-dev-vnet --registration-enabled false
```

### 5. Diagnose fault 4 — wrong LB probe port

```bash
az network lb probe show \
  --resource-group brewbase-dev-app-rg --lb-name brewbase-dev-lb \
  --name http-readyz --query port -o tsv
# If 8080: fix to 80
az network lb probe update \
  --resource-group brewbase-dev-app-rg --lb-name brewbase-dev-lb \
  --name http-readyz --port 80
```

### 6. Run the validation script

```bash
bash validate-lab10.sh
# Expected: "All 4 faults repaired. Lab complete."
```

## Verification

Validation script outputs `PASS` for each of the four checks.

## Clean up

```bash
az group delete --name brewbase-dev-app-rg --yes --no-wait
az group delete --name brewbase-dev-data-rg --yes --no-wait
```

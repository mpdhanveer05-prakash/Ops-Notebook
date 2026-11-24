# LAB28 — Brewbase game day on Azure

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L28  
**Tier:** cloud-paid  
**Estimated time:** 90 minutes

## Objective

Three faults are simultaneously injected into a running Brewbase deployment. Diagnose all three within 90 minutes using only Azure CLI and portal tools. Document each fault as a mini incident note (observed symptom → root cause → fix → verification).

## Rules

- Clock starts when the facilitator says "go"
- No hints for the first 30 minutes
- All three faults must be fixed and verified within 90 minutes
- Document every command you run

## Prerequisites

- Completed LAB27 (full Brewbase deployment running)
- Facilitator has run the fault-injection script: `bash inject-lab28.sh`

## Injected faults (sealed until after the lab)

| # | Layer | Fault |
|---|-------|-------|
| 1 | Identity | `Key Vault Secrets User` role removed from orders-api Container App identity |
| 2 | Network | `DenyAll` NSG rule at priority 100 added to `data-nsg` |
| 3 | DNS | Private DNS zone VNet link to `brewbase-dev-vnet` removed |

## Recommended diagnosis order

1. **DNS** — test name resolution first
2. **Network** — test TCP connectivity after DNS resolves
3. **Identity** — test Key Vault access after network is reachable

## Tools to use

```bash
# DNS check (run from inside the VNet via Bastion)
nslookup brewbase-dev-pg.postgres.database.azure.com

# Network connectivity
az network watcher test-ip-flow \
  --resource-group brewbase-dev-app-rg --vm brewbase-dev-app-vm01 \
  --direction Outbound --protocol TCP \
  --local 10.10.2.4:1234 --remote 10.10.3.5:5432

# Identity check
CA_OID=$(az containerapp identity show \
  --resource-group brewbase-dev-app-rg --name brewbase-dev-orders-ca \
  --query principalId -o tsv)
az role assignment list --assignee $CA_OID \
  --query "[?roleDefinitionName=='Key Vault Secrets User']" -o table

# NSG check
az network nsg rule list \
  --resource-group brewbase-dev-network-rg --nsg-name data-nsg \
  --query "[?priority < \`200\`].{name:name,priority:priority,access:access}" -o table
```

## Incident note template

For each fault, complete this template:

```markdown
## Fault N: [title]

**Observed symptom:**  

**Root cause:**  

**Fix applied:**  
```bash
# Commands used to fix
```

**Verification:**  
```bash
# Commands used to verify
```
```

## Verification

The facilitator runs the validation script:

```bash
bash validate-lab28.sh
# Expected: "All 3 faults resolved. Game day complete."
```

## Post-game debrief

- Which fault did you find first? Why?
- What would you add to your monitoring to detect these faults automatically?
- Write one alert rule for each fault

## Clean up

```bash
for RG in brewbase-dev-app-rg brewbase-dev-data-rg brewbase-dev-network-rg brewbase-dev-shared-rg; do
  az group delete --name $RG --yes --no-wait
done
```

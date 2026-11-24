---
lesson: C18-L10
type: solution
---

# L10 Solution — Repairing the Brewbase network

```bash
RG_NET="brewbase-dev-network-rg"
RG_APP="brewbase-dev-app-rg"
RG_DATA="brewbase-dev-data-rg"

# FAULT 1: DNS zone not linked to spoke VNet
az network private-dns link vnet create \
  --resource-group $RG_NET \
  --zone-name "privatelink.postgres.database.azure.com" \
  --name link-spoke-vnet \
  --virtual-network brewbase-dev-vnet \
  --registration-enabled false

# Verify DNS from app VM:
# nslookup brewbase-dev-pg.postgres.database.azure.com → should return 10.10.3.x

# FAULT 2: NSG priority inversion (DenyAll at 100, allow at 200)
# Find the offending rule:
az network nsg rule list \
  --resource-group $RG_NET --nsg-name data-nsg \
  --query "[?priority < \`200\` && access=='Deny']" -o table

# Fix: delete the low-priority deny rule (or change priority to 4096)
az network nsg rule update \
  --resource-group $RG_NET --nsg-name data-nsg \
  --name DenyAllInbound \
  --priority 4096

# Verify with test-ip-flow:
az network watcher test-ip-flow \
  --resource-group $RG_APP --vm brewbase-dev-app-vm01 \
  --direction Outbound --protocol TCP \
  --local 10.10.2.4:1234 --remote 10.10.3.5:5432
# Expected: "Access: Allow"

# FAULT 3: Private endpoint not approved
az network private-endpoint-connection approve \
  --resource-group $RG_DATA \
  --resource-name brewbase-dev-pg \
  --type Microsoft.DBforPostgreSQL/flexibleServers \
  --name brewbase-pg-connection \
  --description "Approved for Brewbase VNet access"
```

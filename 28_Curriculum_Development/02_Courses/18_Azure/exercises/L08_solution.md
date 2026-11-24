---
lesson: C18-L08
type: solution
---

# L08 Solution — Private endpoint for Brewbase storage

```bash
RG="brewbase-dev-network-rg"
LOC="eastus"
SA_NAME="brewbasedevstorage"  # replace with actual name

# 1. Create private endpoint for storage
SA_ID=$(az storage account show --name $SA_NAME \
  --resource-group brewbase-dev-data-rg --query id -o tsv)
az network private-endpoint create \
  --name brewbase-storage-pe \
  --resource-group $RG \
  --vnet-name brewbase-dev-vnet \
  --subnet data-subnet \
  --private-connection-resource-id $SA_ID \
  --group-id blob \
  --connection-name brewbase-storage-conn \
  --location $LOC

# 2. Create private DNS zone for blob
az network private-dns zone create \
  --resource-group $RG \
  --name "privatelink.blob.core.windows.net"

# 3. Link the DNS zone to the VNet
az network private-dns link vnet create \
  --resource-group $RG \
  --zone-name "privatelink.blob.core.windows.net" \
  --name link-brewbase-vnet \
  --virtual-network brewbase-dev-vnet \
  --registration-enabled false

# 4. Create DNS zone group (auto-registers A record)
az network private-endpoint dns-zone-group create \
  --resource-group $RG \
  --endpoint-name brewbase-storage-pe \
  --name default \
  --private-dns-zone "privatelink.blob.core.windows.net" \
  --zone-name "privatelink.blob.core.windows.net"

# 5. Disable public access
az storage account update \
  --name $SA_NAME \
  --resource-group brewbase-dev-data-rg \
  --public-network-access Disabled

# Verify: from a VM in data-subnet
# nslookup brewbasedevstorage.blob.core.windows.net
# Should return 10.10.3.x
```

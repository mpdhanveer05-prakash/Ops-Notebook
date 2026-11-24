# LAB08 — Brewbase storage reachable only from the VNet

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L08  
**Tier:** cloud-paid  
**Estimated time:** 90 minutes

## Objective

Create a storage account, a private endpoint in `app-subnet`, and a linked private DNS zone. Disable public access. Verify that `nslookup` from inside the VNet returns a private IP, and that a blob upload works from the VM but fails from Cloud Shell.

## Prerequisites

- Completed LAB06 (`brewbase-dev-vnet` exists with five subnets)
- A B-series VM deployed in `app-subnet` (or deploy one as step 1)

## Steps

### 1. Create the storage account

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"
ACCT="brewbasedatastorage$(openssl rand -hex 4)"
az group create --name $RG --location $LOC --tags env=dev project=brewbase
az storage account create \
  --resource-group $RG --name $ACCT --location $LOC \
  --sku Standard_ZRS --kind StorageV2 \
  --https-only true --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --default-action Deny
az storage container create --account-name $ACCT --name uploads --auth-mode login
```

### 2. Create the private endpoint

```bash
VNET_RG="brewbase-dev-network-rg"
SA_ID=$(az storage account show --resource-group $RG --name $ACCT --query id -o tsv)
az network private-endpoint create \
  --resource-group $VNET_RG --name brewbase-storage-pe \
  --vnet-name brewbase-dev-vnet --subnet app-subnet \
  --private-connection-resource-id $SA_ID \
  --group-id blob \
  --connection-name brewbase-storage-connection
```

### 3. Create the private DNS zone and link it

```bash
az network private-dns zone create \
  --resource-group $VNET_RG \
  --name "privatelink.blob.core.windows.net"

az network private-dns link vnet create \
  --resource-group $VNET_RG \
  --zone-name "privatelink.blob.core.windows.net" \
  --name link-brewbase-dev-vnet \
  --virtual-network brewbase-dev-vnet \
  --registration-enabled false

# Register the private endpoint IP in the DNS zone
PE_NIC=$(az network private-endpoint show \
  --resource-group $VNET_RG --name brewbase-storage-pe \
  --query networkInterfaces[0].id -o tsv)
PE_IP=$(az network nic show --ids $PE_NIC \
  --query ipConfigurations[0].privateIPAddress -o tsv)

az network private-dns record-set a add-record \
  --resource-group $VNET_RG \
  --zone-name "privatelink.blob.core.windows.net" \
  --record-set-name "$ACCT" \
  --ipv4-address $PE_IP
```

### 4. Verify DNS from inside the VM

```bash
# Connect to the VM via Bastion
az network bastion ssh --resource-group $VNET_RG --name brewbase-dev-bastion \
  --target-resource-id $(az vm show -g brewbase-dev-app-rg -n brewbase-dev-app-vm01 --query id -o tsv) \
  --auth-type ssh-key --username azureuser --ssh-key ~/.ssh/id_rsa

# From inside the VM:
nslookup ${ACCT}.blob.core.windows.net
# Expected: should resolve to 10.10.x.x (private IP)
```

### 5. Upload a blob from the VM (should succeed)

```bash
# From inside the VM (using managed identity):
az storage blob upload \
  --account-name $ACCT --container-name uploads \
  --name test.txt --data "hello from VNet" \
  --auth-mode login
# Expected: upload succeeds
```

### 6. Verify upload fails from Cloud Shell

```bash
# From Azure Cloud Shell (outside the VNet):
az storage blob upload \
  --account-name $ACCT --container-name uploads \
  --name test-from-cloud-shell.txt --data "should fail" \
  --auth-mode login
# Expected: AuthorizationFailure or network error (public access is denied)
```

## Verification

- `nslookup` from VM returns `10.10.x.x` (not `*.blob.core.windows.net` public IP)
- Blob upload from VM: succeeds
- Blob upload from Cloud Shell: fails with network or auth error

## Clean up

```bash
az group delete --name $RG --yes --no-wait
# Keep brewbase-dev-network-rg for subsequent labs
```

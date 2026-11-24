---
lesson: C18-L12
type: solution
---

# L12 Solution — Creating Brewbase storage accounts

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"
ACCT="brewbasedatastorage"

# 1. Create ZRS storage account for application assets
az storage account create \
  --resource-group $RG \
  --name $ACCT \
  --location $LOC \
  --sku Standard_ZRS \
  --kind StorageV2 \
  --https-only true \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --default-action Deny

# 2. Add VNet rule so app-subnet can access storage
az storage account network-rule add \
  --resource-group $RG \
  --account-name $ACCT \
  --vnet-name brewbase-dev-vnet \
  --subnet app-subnet

# 3. Create a container for order attachments
az storage container create \
  --account-name $ACCT \
  --name order-attachments \
  --auth-mode login

# 4. Assign Storage Blob Data Contributor to the orders-api managed identity
IDENTITY_OID=$(az vm identity show \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-app-vm01 \
  --query principalId -o tsv)

SCOPE=$(az storage account show \
  --resource-group $RG --name $ACCT \
  --query id -o tsv)

az role assignment create \
  --assignee $IDENTITY_OID \
  --role "Storage Blob Data Contributor" \
  --scope "$SCOPE/blobServices/default/containers/order-attachments"

# 5. Generate a user-delegation SAS for temporary partner upload access
END=$(date -u -d "+2 hours" '+%Y-%m-%dT%H:%MZ')
az storage blob generate-sas \
  --account-name $ACCT \
  --container-name order-attachments \
  --name partner-upload-$(date +%s).pdf \
  --permissions w \
  --expiry $END \
  --auth-mode login \
  --as-user \
  --full-uri
```

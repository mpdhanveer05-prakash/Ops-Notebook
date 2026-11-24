# LAB12 — A secure, versioned menu-images container

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L12  
**Tier:** cloud-free  
**Estimated time:** 60 minutes

## Objective

Create a ZRS storage account for Brewbase menu images. Enable versioning, configure a network rule to restrict access to `app-subnet`, assign `Storage Blob Data Contributor` to a managed identity, and generate a time-limited SAS for partner upload access.

## Prerequisites

- Completed LAB06 (`brewbase-dev-vnet` exists)
- A managed identity or App Service (from LAB11 or LAB16)

## Steps

### 1. Create the storage account

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"
ACCT="brewbasemenuimages$(openssl rand -hex 4)"

az group create --name $RG --location $LOC --tags env=dev project=brewbase
az storage account create \
  --resource-group $RG --name $ACCT --location $LOC \
  --sku Standard_ZRS --kind StorageV2 \
  --https-only true --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --default-action Deny

az storage container create \
  --account-name $ACCT --name menu-images --auth-mode login
```

### 2. Enable blob versioning

```bash
az storage account blob-service-properties update \
  --account-name $ACCT --resource-group $RG \
  --enable-versioning true
```

### 3. Add VNet rule for app-subnet

```bash
az storage account network-rule add \
  --resource-group $RG --account-name $ACCT \
  --vnet-name brewbase-dev-vnet \
  --subnet app-subnet
```

### 4. Assign Storage Blob Data Contributor to managed identity

```bash
# Replace with the object ID of your managed identity or App Service identity
MI_OID="<managed-identity-object-id>"
ACCT_ID=$(az storage account show --resource-group $RG --name $ACCT --query id -o tsv)
az role assignment create \
  --assignee $MI_OID \
  --role "Storage Blob Data Contributor" \
  --scope "$ACCT_ID/blobServices/default/containers/menu-images"
```

### 5. Generate a user-delegation SAS for partner upload

```bash
END=$(date -u -d "+2 hours" '+%Y-%m-%dT%H:%MZ')
az storage blob generate-sas \
  --account-name $ACCT --container-name menu-images \
  --name test-image.jpg --permissions w \
  --expiry $END --auth-mode login --as-user --full-uri
```

### 6. Upload a test image using the SAS

```bash
# Use the SAS URL from step 5:
curl -X PUT "<SAS_URL>" \
  -H "x-ms-blob-type: BlockBlob" \
  --data-binary @/path/to/test-image.jpg
# Expected: HTTP 201
```

## Verification

- Blob versioning enabled: `az storage account blob-service-properties show --account-name $ACCT --query isVersioningEnabled`
- Network rule applied: upload from outside the VNet fails (403)
- SAS upload succeeds within the expiry window

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```

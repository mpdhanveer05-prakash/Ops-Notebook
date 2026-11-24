# LAB16 — Inventory API on App Service with secrets from Key Vault

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L16  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

Deploy the Brewbase inventory API to App Service with VNet integration, configure Key Vault references for all secrets, verify the app can reach PostgreSQL through the private endpoint, and perform a zero-downtime slot swap.

## Prerequisites

- Completed LAB06 (VNet), LAB13 (Key Vault with secrets), LAB14 (PostgreSQL)

## Steps

### 1. Create Premium P1v3 App Service plan

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
PLAN="brewbase-dev-asp"
APP="brewbase-dev-inventory-api"
KV="<key-vault-name>"

az group create --name $RG --location $LOC --tags env=dev project=brewbase
az appservice plan create \
  --resource-group $RG --name $PLAN --location $LOC \
  --sku P1V3 --is-linux
az webapp create \
  --resource-group $RG --plan $PLAN \
  --name $APP --runtime "DOTNETCORE:8.0"
```

### 2. Enable managed identity and VNet integration

```bash
az webapp identity assign --resource-group $RG --name $APP
az webapp vnet-integration add \
  --resource-group $RG --name $APP \
  --vnet brewbase-dev-vnet --subnet app-subnet \
  --vnet-resource-group brewbase-dev-network-rg
az webapp config appsettings set \
  --resource-group $RG --name $APP \
  --settings WEBSITE_VNET_ROUTE_ALL=1
```

### 3. Configure Key Vault reference

```bash
# Assign Key Vault Secrets User to the App Service identity
APP_OID=$(az webapp identity show --resource-group $RG --name $APP --query principalId -o tsv)
KV_ID=$(az keyvault show --name $KV --resource-group brewbase-dev-shared-rg --query id -o tsv)
az role assignment create --assignee $APP_OID \
  --role "Key Vault Secrets User" --scope $KV_ID

# Set Key Vault reference as app setting
SECRET_URI=$(az keyvault secret show --vault-name $KV --name pg-connection-string --query id -o tsv)
az webapp config appsettings set \
  --resource-group $RG --name $APP \
  --settings "CONNECTIONSTRINGS__DEFAULT=@Microsoft.KeyVault(SecretUri=${SECRET_URI})"
```

### 4. Deploy the inventory API

```bash
# Build and publish the .NET app
cd src/inventory-api/
dotnet publish -c Release -o ./publish
zip -r publish.zip ./publish

az webapp deploy \
  --resource-group $RG --name $APP \
  --src-path publish.zip --slot staging --async false
```

### 5. Create a staging slot and perform a swap

```bash
az webapp deployment slot create \
  --resource-group $RG --name $APP --slot staging

# After deploying to staging and verifying health:
az webapp deployment slot swap \
  --resource-group $RG --name $APP \
  --slot staging --target-slot production
```

### 6. Verify

```bash
APP_URL="https://${APP}.azurewebsites.net"
curl -s "$APP_URL/healthz"
# Expected: {"status":"healthy"}

# Check Key Vault reference status:
az webapp config appsettings list --resource-group $RG --name $APP \
  --query "[?name=='CONNECTIONSTRINGS__DEFAULT'].value" -o tsv
# Expected: @Microsoft.KeyVault(...) — not the plaintext value
```

## Verification

- App Service returns `200` on `/healthz`
- Key Vault reference resolves (not `Initializing`)
- VNet integration shows subnet `app-subnet`

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```

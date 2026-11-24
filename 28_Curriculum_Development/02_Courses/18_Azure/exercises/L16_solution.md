---
lesson: C18-L16
type: solution
---

# L16 Solution — App Service for the Brewbase inventory API

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
PLAN="brewbase-dev-asp"
APP="brewbase-dev-inventory-api"
KV="brewbase-dev-kv"

# 1. Create Premium P1v3 App Service plan (required for VNet integration)
az appservice plan create \
  --resource-group $RG \
  --name $PLAN \
  --location $LOC \
  --sku P1V3 \
  --is-linux

# 2. Create the .NET app
az webapp create \
  --resource-group $RG \
  --plan $PLAN \
  --name $APP \
  --runtime "DOTNETCORE:8.0"

# 3. Enable system-assigned managed identity
az webapp identity assign \
  --resource-group $RG \
  --name $APP

# 4. Enable VNet integration (route all outbound traffic through the subnet)
az webapp vnet-integration add \
  --resource-group $RG \
  --name $APP \
  --vnet brewbase-dev-vnet \
  --subnet app-subnet \
  --vnet-resource-group brewbase-dev-network-rg

az webapp config appsettings set \
  --resource-group $RG \
  --name $APP \
  --settings WEBSITE_VNET_ROUTE_ALL=1

# 5. Set Key Vault reference for PostgreSQL connection string
SECRET_URI=$(az keyvault secret show \
  --vault-name $KV --name pg-connection-string \
  --query id -o tsv)

az webapp config appsettings set \
  --resource-group $RG \
  --name $APP \
  --settings "CONNECTIONSTRINGS__DEFAULT=@Microsoft.KeyVault(SecretUri=${SECRET_URI})"

# 6. Create staging slot and perform swap
az webapp deployment slot create \
  --resource-group $RG \
  --name $APP \
  --slot staging

# Deploy new version to staging slot, then swap:
az webapp deployment slot swap \
  --resource-group $RG \
  --name $APP \
  --slot staging \
  --target-slot production
```

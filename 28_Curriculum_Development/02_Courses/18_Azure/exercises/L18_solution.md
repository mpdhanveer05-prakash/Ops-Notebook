---
lesson: C18-L18
type: solution
---

# L18 Solution — ACR and Container Apps for Brewbase

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
ACR="brewbasedevacr"
CA_ENV="brewbase-dev-cae"
CA="brewbase-dev-orders-ca"

# 1. Create Standard ACR
az acr create \
  --resource-group $RG \
  --name $ACR \
  --sku Standard \
  --location $LOC \
  --admin-enabled false

# 2. Build and push the orders-api image using ACR Tasks
az acr build \
  --registry $ACR \
  --image orders-api:latest \
  --file src/orders-api/Dockerfile \
  src/orders-api/

# 3. Create a Container Apps environment in the app-subnet
az containerapp env create \
  --resource-group $RG \
  --name $CA_ENV \
  --location $LOC \
  --infrastructure-subnet-resource-id \
    $(az network vnet subnet show \
      --resource-group brewbase-dev-network-rg \
      --vnet-name brewbase-dev-vnet \
      --name app-subnet --query id -o tsv)

# 4. Deploy the orders-api Container App with managed identity
az containerapp create \
  --resource-group $RG \
  --name $CA \
  --environment $CA_ENV \
  --image "$ACR.azurecr.io/orders-api:latest" \
  --registry-server "$ACR.azurecr.io" \
  --registry-identity system \
  --system-assigned \
  --ingress external \
  --target-port 8080 \
  --min-replicas 1 \
  --max-replicas 10

# 5. Grant the Container App's managed identity AcrPull on the ACR
CA_OID=$(az containerapp identity show \
  --resource-group $RG --name $CA --query principalId -o tsv)
ACR_ID=$(az acr show --resource-group $RG --name $ACR --query id -o tsv)
az role assignment create \
  --assignee $CA_OID \
  --role AcrPull \
  --scope $ACR_ID

# 6. Canary release: deploy new revision with 10% traffic
az containerapp revision copy \
  --resource-group $RG \
  --name $CA \
  --image "$ACR.azurecr.io/orders-api:v2"

NEW_REV=$(az containerapp revision list \
  --resource-group $RG --name $CA \
  --query "[-1].name" -o tsv)

az containerapp ingress traffic set \
  --resource-group $RG \
  --name $CA \
  --revision-weight latest=10 "${NEW_REV}"=10
```

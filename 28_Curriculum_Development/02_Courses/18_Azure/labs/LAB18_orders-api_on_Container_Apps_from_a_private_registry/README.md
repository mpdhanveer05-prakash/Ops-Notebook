# LAB18 — orders-api on Container Apps from a private registry

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L18  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

Create a Standard ACR, build the orders-api image using ACR Tasks, deploy it to a Container Apps environment with managed identity pulling from ACR, then perform a canary release by deploying a new revision with 10% traffic.

## Prerequisites

- Completed LAB06 (VNet with `app-subnet`)
- orders-api source code available locally

## Steps

### 1. Create Standard ACR

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
ACR="brewbasedevacr$(openssl rand -hex 4)"

az group create --name $RG --location $LOC --tags env=dev project=brewbase
az acr create \
  --resource-group $RG --name $ACR --sku Standard \
  --location $LOC --admin-enabled false
```

### 2. Build the orders-api image

```bash
az acr build \
  --registry $ACR \
  --image orders-api:v1 \
  --file src/orders-api/Dockerfile \
  src/orders-api/
```

### 3. Create the Container Apps environment

```bash
CA_ENV="brewbase-dev-cae"
SUBNET_ID=$(az network vnet subnet show \
  --resource-group brewbase-dev-network-rg \
  --vnet-name brewbase-dev-vnet \
  --name app-subnet --query id -o tsv)

az containerapp env create \
  --resource-group $RG --name $CA_ENV \
  --location $LOC \
  --infrastructure-subnet-resource-id $SUBNET_ID
```

### 4. Deploy the orders-api Container App

```bash
CA="brewbase-dev-orders-ca"
az containerapp create \
  --resource-group $RG --name $CA \
  --environment $CA_ENV \
  --image "$ACR.azurecr.io/orders-api:v1" \
  --registry-server "$ACR.azurecr.io" \
  --registry-identity system \
  --system-assigned \
  --ingress external --target-port 8080 \
  --min-replicas 1 --max-replicas 5

# Grant AcrPull to the Container App identity
CA_OID=$(az containerapp identity show --resource-group $RG --name $CA --query principalId -o tsv)
ACR_ID=$(az acr show --resource-group $RG --name $ACR --query id -o tsv)
az role assignment create --assignee $CA_OID --role AcrPull --scope $ACR_ID
```

### 5. Build v2 and deploy as a canary revision

```bash
# Tag a new image version
az acr build \
  --registry $ACR --image orders-api:v2 \
  --file src/orders-api/Dockerfile src/orders-api/

# Create a new revision with 10% traffic
az containerapp update \
  --resource-group $RG --name $CA \
  --image "$ACR.azurecr.io/orders-api:v2"

NEW_REV=$(az containerapp revision list \
  --resource-group $RG --name $CA \
  --query "[-1].name" -o tsv)

az containerapp ingress traffic set \
  --resource-group $RG --name $CA \
  --revision-weight "latest=90" "${NEW_REV}=10"
```

### 6. Verify traffic split

```bash
CA_URL="https://$(az containerapp show \
  --resource-group $RG --name $CA \
  --query properties.configuration.ingress.fqdn -o tsv)"

for i in $(seq 1 20); do
  curl -s "$CA_URL/healthz" | jq '.version'
done
# Expected: mix of "v1" and "v2" responses (~2 v2 out of 20)
```

## Verification

- Container App running: `az containerapp show --resource-group $RG --name $CA --query properties.runningStatus`
- Two revisions with traffic weights: 90/10
- `/healthz` returns HTTP 200

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```

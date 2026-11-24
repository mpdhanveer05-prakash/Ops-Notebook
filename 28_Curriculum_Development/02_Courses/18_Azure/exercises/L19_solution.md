---
lesson: C18-L19
type: solution
---

# L19 Solution — Provisioning AKS for Brewbase

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
CLUSTER="brewbase-dev-aks"

# 1. Create Standard-tier AKS cluster with Azure CNI Overlay and workload identity
az aks create \
  --resource-group $RG \
  --name $CLUSTER \
  --location $LOC \
  --tier standard \
  --kubernetes-version 1.31 \
  --node-count 3 \
  --node-vm-size Standard_D4s_v3 \
  --zones 1 2 3 \
  --network-plugin azure \
  --network-plugin-mode overlay \
  --pod-cidr 192.168.0.0/16 \
  --vnet-subnet-id \
    $(az network vnet subnet show \
      --resource-group brewbase-dev-network-rg \
      --vnet-name brewbase-dev-vnet \
      --name app-subnet --query id -o tsv) \
  --enable-oidc-issuer \
  --enable-workload-identity \
  --enable-azure-rbac \
  --enable-aad \
  --aad-admin-group-object-ids \
    $(az ad group show --group brewbase-cluster-admins --query id -o tsv) \
  --generate-ssh-keys

# 2. Get credentials
az aks get-credentials \
  --resource-group $RG \
  --name $CLUSTER

# 3. Create a managed identity and service account for the orders-api workload
MI=$(az identity create \
  --resource-group $RG \
  --name brewbase-orders-wi \
  --query "{clientId:clientId, id:id}" -o json)
MI_CLIENT_ID=$(echo $MI | jq -r .clientId)
MI_ID=$(echo $MI | jq -r .id)

OIDC_ISSUER=$(az aks show \
  --resource-group $RG --name $CLUSTER \
  --query oidcIssuerProfile.issuerUrl -o tsv)

# 4. Create Kubernetes service account with workload identity annotation
kubectl create serviceaccount orders-api-sa -n brewbase
kubectl annotate serviceaccount orders-api-sa -n brewbase \
  azure.workload.identity/client-id=$MI_CLIENT_ID

# 5. Create federated credential
az identity federated-credential create \
  --resource-group $RG \
  --identity-name brewbase-orders-wi \
  --name orders-api-fedcred \
  --issuer $OIDC_ISSUER \
  --subject "system:serviceaccount:brewbase:orders-api-sa" \
  --audience api://AzureADTokenExchange

# 6. Grant the managed identity access to PostgreSQL and Service Bus
az role assignment create \
  --assignee $MI_CLIENT_ID \
  --role "Azure Service Bus Data Sender" \
  --scope $(az servicebus namespace show \
    --resource-group brewbase-dev-data-rg \
    --name brewbase-dev-sb --query id -o tsv)
```

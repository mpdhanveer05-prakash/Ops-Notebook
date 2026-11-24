# LAB19 — An AKS cluster with Entra integration and workload identity

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L19  
**Tier:** cloud-paid  
**Estimated time:** 120 minutes

## Objective

Provision a Standard-tier AKS cluster with Azure CNI Overlay, Entra ID integration, Azure RBAC, and workload identity. Deploy a test pod using a Kubernetes service account federated to a managed identity, and verify the pod can retrieve a Key Vault secret without a client secret.

## Prerequisites

- Completed LAB06 (VNet with `app-subnet`)
- Completed LAB13 (Key Vault)
- `kubectl` and `kubelogin` installed

## Steps

### 1. Create the AKS cluster

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
CLUSTER="brewbase-dev-aks"

az aks create \
  --resource-group $RG --name $CLUSTER --location $LOC \
  --tier standard --kubernetes-version 1.31 \
  --node-count 3 --node-vm-size Standard_D4s_v3 \
  --zones 1 2 3 \
  --network-plugin azure --network-plugin-mode overlay \
  --pod-cidr 192.168.0.0/16 \
  --vnet-subnet-id $(az network vnet subnet show \
    --resource-group brewbase-dev-network-rg \
    --vnet-name brewbase-dev-vnet --name app-subnet --query id -o tsv) \
  --enable-oidc-issuer --enable-workload-identity \
  --enable-azure-rbac --enable-aad \
  --aad-admin-group-object-ids $(az ad group show \
    --group brewbase-cluster-admins --query id -o tsv) \
  --generate-ssh-keys
```

### 2. Get credentials

```bash
az aks get-credentials --resource-group $RG --name $CLUSTER
kubelogin convert-kubeconfig -l azurecli
kubectl get nodes
```

### 3. Create managed identity and service account

```bash
MI=$(az identity create --resource-group $RG --name brewbase-orders-wi)
MI_CLIENT_ID=$(echo $MI | jq -r .clientId)
OIDC_ISSUER=$(az aks show --resource-group $RG --name $CLUSTER \
  --query oidcIssuerProfile.issuerUrl -o tsv)

kubectl create namespace brewbase
kubectl create serviceaccount orders-api-sa -n brewbase
kubectl annotate serviceaccount orders-api-sa -n brewbase \
  azure.workload.identity/client-id=$MI_CLIENT_ID
```

### 4. Create federated credential

```bash
az identity federated-credential create \
  --resource-group $RG --identity-name brewbase-orders-wi \
  --name orders-api-fedcred \
  --issuer $OIDC_ISSUER \
  --subject "system:serviceaccount:brewbase:orders-api-sa" \
  --audience api://AzureADTokenExchange

# Grant Key Vault Secrets User to the managed identity
KV_ID=$(az keyvault show --name <kv-name> \
  --resource-group brewbase-dev-shared-rg --query id -o tsv)
az role assignment create --assignee $MI_CLIENT_ID \
  --role "Key Vault Secrets User" --scope $KV_ID
```

### 5. Deploy a test pod

```bash
kubectl apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: kv-test
  namespace: brewbase
  labels:
    azure.workload.identity/use: "true"
spec:
  serviceAccountName: orders-api-sa
  containers:
  - name: test
    image: mcr.microsoft.com/azure-cli:latest
    command: ["/bin/sh", "-c", "az login --federated-token \$(cat \$AZURE_FEDERATED_TOKEN_FILE) --service-principal -u \$AZURE_CLIENT_ID --tenant \$AZURE_TENANT_ID --allow-no-subscriptions; az keyvault secret show --vault-name <kv-name> --name pg-connection-string --query value -o tsv; sleep 3600"]
EOF

kubectl logs kv-test -n brewbase
# Expected: the connection string value printed without entering credentials
```

## Verification

- `kubectl get nodes` returns three nodes across three zones
- Pod logs show Key Vault secret retrieved without entering credentials
- `az aks show` shows `oidcIssuerProfile.enabled = true`

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```

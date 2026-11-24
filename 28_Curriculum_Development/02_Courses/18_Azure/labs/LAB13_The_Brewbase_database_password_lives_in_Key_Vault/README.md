# LAB13 — The Brewbase database password lives in Key Vault

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L13  
**Tier:** cloud-free  
**Estimated time:** 75 minutes

## Objective

Create a Key Vault, store the PostgreSQL connection string as a secret, assign `Key Vault Secrets User` to a managed identity, verify the application can retrieve the secret without a password in its environment. Also provision Redis Standard and a Service Bus namespace with a queue and topic.

## Prerequisites

- Completed LAB11 (a VM or App Service with a managed identity)

## Steps

### 1. Create the Key Vault

```bash
RG="brewbase-dev-shared-rg"
LOC="eastus"
KV="brewbase-dev-kv-$(openssl rand -hex 4)"

az group create --name $RG --location $LOC --tags env=dev project=brewbase
az keyvault create \
  --resource-group $RG --name $KV --location $LOC \
  --sku standard \
  --enable-rbac-authorization true \
  --soft-delete-retention-days 7
```

### 2. Store secrets

```bash
az keyvault secret set \
  --vault-name $KV --name pg-connection-string \
  --value "Host=brewbase-dev-pg.postgres.database.azure.com;Port=6432;Database=brewbase;Username=brewbaseadmin;Password=<your-password>"

az keyvault secret set \
  --vault-name $KV --name redis-connection-string \
  --value "<redis-host>:6380,password=<key>,ssl=True"
```

### 3. Assign Key Vault Secrets User to managed identity

```bash
MI_OID="<managed-identity-object-id>"
KV_ID=$(az keyvault show --name $KV --resource-group $RG --query id -o tsv)
az role assignment create \
  --assignee $MI_OID \
  --role "Key Vault Secrets User" \
  --scope $KV_ID
```

### 4. Retrieve secret from VM using managed identity

```bash
# From inside the VM (via Bastion):
TOKEN=$(curl -s -H "Metadata:true" \
  "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https://vault.azure.net" \
  | jq -r '.access_token')

curl -s -H "Authorization: Bearer $TOKEN" \
  "https://${KV}.vault.azure.net/secrets/pg-connection-string?api-version=7.4" \
  | jq '.value'
# Expected: the connection string value (no plaintext password in env)
```

### 5. Create Redis Standard C0

```bash
az redis create \
  --resource-group $RG --name brewbase-dev-redis \
  --location $LOC --sku Standard --vm-size c0 \
  --minimum-tls-version 1.2 --enable-non-ssl-port false
```

### 6. Create Service Bus namespace, queue, and topic

```bash
SB_NS="brewbase-dev-sb-$(openssl rand -hex 4)"
az servicebus namespace create \
  --resource-group $RG --name $SB_NS \
  --location $LOC --sku Standard
az servicebus queue create \
  --resource-group $RG --namespace-name $SB_NS \
  --name orders --max-delivery-count 5
az servicebus topic create \
  --resource-group $RG --namespace-name $SB_NS --name order-events
az servicebus topic subscription create \
  --resource-group $RG --namespace-name $SB_NS \
  --topic-name order-events --name notifications
```

## Verification

- Secret retrieved from VM using managed identity token (no password in `env`)
- Redis endpoint reachable: `az redis show --resource-group $RG --name brewbase-dev-redis --query hostName`
- Service Bus queue and topic exist: `az servicebus queue list --resource-group $RG --namespace-name $SB_NS`

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```

---
lesson: C18-L13
type: solution
---

# L13 Solution — Provisioning Redis and Service Bus for Brewbase

```bash
RG="brewbase-dev-data-rg"
LOC="eastus"
SB_NS="brewbase-dev-sb"

# 1. Create Standard C2 Redis cache (no VNet injection at Standard tier)
az redis create \
  --resource-group $RG \
  --name brewbase-dev-redis \
  --location $LOC \
  --sku Standard \
  --vm-size c2 \
  --minimum-tls-version 1.2 \
  --enable-non-ssl-port false

# 2. Get the Redis connection string for Key Vault
az redis list-keys \
  --resource-group $RG \
  --name brewbase-dev-redis \
  --query primaryConnectionString -o tsv

# 3. Create Service Bus namespace (Standard for topics)
az servicebus namespace create \
  --resource-group $RG \
  --name $SB_NS \
  --location $LOC \
  --sku Standard

# 4. Create orders queue (for command messages)
az servicebus queue create \
  --resource-group $RG \
  --namespace-name $SB_NS \
  --name orders \
  --max-delivery-count 5 \
  --lock-duration PT1M \
  --enable-dead-lettering-on-message-expiration true

# 5. Create order-events topic and two subscriptions
az servicebus topic create \
  --resource-group $RG \
  --namespace-name $SB_NS \
  --name order-events

az servicebus topic subscription create \
  --resource-group $RG \
  --namespace-name $SB_NS \
  --topic-name order-events \
  --name notifications

az servicebus topic subscription create \
  --resource-group $RG \
  --namespace-name $SB_NS \
  --topic-name order-events \
  --name analytics

# 6. Assign Azure Service Bus Data Receiver to the worker identity
WORKER_OID=$(az vm identity show \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-app-vm01 \
  --query principalId -o tsv)

SB_ID=$(az servicebus namespace show \
  --resource-group $RG --name $SB_NS --query id -o tsv)

az role assignment create \
  --assignee $WORKER_OID \
  --role "Azure Service Bus Data Receiver" \
  --scope "$SB_ID/queues/orders"
```

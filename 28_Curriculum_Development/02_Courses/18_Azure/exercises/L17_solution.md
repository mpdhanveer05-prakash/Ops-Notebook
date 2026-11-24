---
lesson: C18-L17
type: solution
---

# L17 Solution — Azure Functions for Brewbase notifications

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
STORAGE="brewbasedevfnstorage"
FUNC_APP="brewbase-dev-notify-fn"
SB_NS="brewbase-dev-sb"

# 1. Create a storage account for the Functions host
az storage account create \
  --resource-group $RG \
  --name $STORAGE \
  --location $LOC \
  --sku Standard_LRS \
  --https-only true

# 2. Create a Flex Consumption Function App
az functionapp create \
  --resource-group $RG \
  --name $FUNC_APP \
  --runtime python \
  --runtime-version 3.11 \
  --os-type linux \
  --flexconsumption-location $LOC \
  --storage-account $STORAGE

# 3. Enable system-assigned managed identity
az functionapp identity assign \
  --resource-group $RG \
  --name $FUNC_APP

# 4. Configure identity-based Service Bus connection
SB_HOST="${SB_NS}.servicebus.windows.net"
az functionapp config appsettings set \
  --resource-group $RG \
  --name $FUNC_APP \
  --settings \
    "ServiceBusTrigger__fullyQualifiedNamespace=${SB_HOST}" \
    "ServiceBusTrigger__credential=managedidentity"

# 5. Use identity-based storage connection (replace key-based AzureWebJobsStorage)
STORAGE_HOST="${STORAGE}.blob.core.windows.net"
az functionapp config appsettings set \
  --resource-group $RG \
  --name $FUNC_APP \
  --settings \
    "AzureWebJobsStorage__accountName=${STORAGE}" \
    "AzureWebJobsStorage__credential=managedidentity"

# Remove the old key-based setting:
az functionapp config appsettings delete \
  --resource-group $RG \
  --name $FUNC_APP \
  --setting-names AzureWebJobsStorage

# 6. Grant the Function App managed identity Service Bus Data Receiver
FN_OID=$(az functionapp identity show \
  --resource-group $RG --name $FUNC_APP --query principalId -o tsv)
SB_ID=$(az servicebus namespace show \
  --resource-group brewbase-dev-data-rg --name $SB_NS --query id -o tsv)
az role assignment create \
  --assignee $FN_OID \
  --role "Azure Service Bus Data Receiver" \
  --scope "$SB_ID/queues/order-events"
```

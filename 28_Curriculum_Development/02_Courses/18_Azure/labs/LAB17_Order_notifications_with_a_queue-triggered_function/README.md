# LAB17 — Order notifications with a queue-triggered function

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L17  
**Tier:** cloud-free  
**Estimated time:** 90 minutes

## Objective

Deploy a Flex Consumption Azure Function App with an identity-based Service Bus trigger. Send a test message to the queue and verify the function processes it. Confirm the poison queue captures a deliberately poisoned message after `maxDeliveryCount` retries.

## Prerequisites

- Completed LAB13 (Service Bus namespace with `order-events` topic)

## Steps

### 1. Create the Function App storage account

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"
STORAGE="brewbasedevfnstorage$(openssl rand -hex 4)"
FUNC_APP="brewbase-dev-notify-fn"
SB_NS="<service-bus-namespace>"

az storage account create \
  --resource-group $RG --name $STORAGE --location $LOC \
  --sku Standard_LRS --https-only true
```

### 2. Create the Flex Consumption Function App

```bash
az functionapp create \
  --resource-group $RG --name $FUNC_APP \
  --runtime python --runtime-version 3.11 \
  --os-type linux \
  --flexconsumption-location $LOC \
  --storage-account $STORAGE
az functionapp identity assign --resource-group $RG --name $FUNC_APP
```

### 3. Configure identity-based Service Bus connection

```bash
SB_HOST="${SB_NS}.servicebus.windows.net"
az functionapp config appsettings set \
  --resource-group $RG --name $FUNC_APP \
  --settings \
    "ServiceBusTrigger__fullyQualifiedNamespace=${SB_HOST}" \
    "ServiceBusTrigger__credential=managedidentity" \
    "AzureWebJobsStorage__accountName=${STORAGE}" \
    "AzureWebJobsStorage__credential=managedidentity"

az functionapp config appsettings delete \
  --resource-group $RG --name $FUNC_APP --setting-names AzureWebJobsStorage

# Grant Data Receiver to Function App identity
FN_OID=$(az functionapp identity show --resource-group $RG --name $FUNC_APP --query principalId -o tsv)
SB_ID=$(az servicebus namespace show --resource-group brewbase-dev-shared-rg \
  --name $SB_NS --query id -o tsv)
az role assignment create --assignee $FN_OID \
  --role "Azure Service Bus Data Receiver" \
  --scope "$SB_ID/queues/order-events"
```

### 4. Deploy the notification function

```bash
# function_app.py example:
# import azure.functions as func
# app = func.FunctionApp()
# @app.service_bus_queue_trigger(arg_name="msg", queue_name="order-events",
#                                connection="ServiceBusTrigger")
# def process_order_notification(msg: func.ServiceBusMessage):
#     order_id = msg.get_body().decode('utf-8')
#     logging.info(f"Processing notification for order: {order_id}")

func azure functionapp publish $FUNC_APP
```

### 5. Send a test message

```bash
# Send a test message to the queue
az servicebus queue message send \
  --resource-group brewbase-dev-shared-rg \
  --namespace-name $SB_NS \
  --queue-name order-events \
  --body '{"orderId":"test-001","event":"placed"}'
```

### 6. Verify function execution

```bash
# Check function invocation logs
az monitor log-analytics query \
  --workspace $(az monitor log-analytics workspace list \
    --resource-group brewbase-dev-shared-rg --query "[0].customerId" -o tsv) \
  --analytics-query "FunctionAppLogs | where FunctionName == 'process_order_notification' | order by TimeGenerated desc | limit 5"
```

## Verification

- Function App identity has `Azure Service Bus Data Receiver` on the queue
- Test message sent: function logs show the `orderId` from the message
- Function scales to zero when no messages are queued

## Clean up

```bash
az group delete --name $RG --yes --no-wait
```

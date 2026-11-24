---
id: C18-L17
title: "Azure Functions for event-driven notifications"
course: C18
module: C18-M4
lesson_number: 17
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Brewbase sends order confirmation emails and SMS notifications by processing messages from a queue. This event-driven pattern decouples the orders-api from the notification system and handles bursts gracefully. Azure Functions, triggered by Storage Queue or Service Bus messages, is the right fit: it scales to zero when idle, scales out automatically under load, and integrates with Application Insights. This lesson builds a queue-triggered function that processes Brewbase order notifications.

## 2. Prerequisites

- Completed L16 (App Service, managed identity pattern) and L12 (Storage account, queues)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose a Functions hosting plan for a given requirement
2. Build a queue-triggered function with an identity-based connection
3. Configure retries and explain the poison message pattern
4. Observe function executions in Application Insights
5. Explain idempotency requirements for queue triggers

## 4. Conceptual explanation

### Hosting plans

| Plan | Scaling | Cold start | Min instances | Cost model |
|---|---|---|---|---|
| **Flex Consumption** | Rapid scale to 0 | Yes (seconds) | 0 or N (pre-warmed) | Per-execution + pre-warmed instances |
| **Consumption** (legacy) | Scale to 0 | Yes | 0 | Per-execution |
| **Premium** | Rapid scale, no cold start | No (always warm) | 1+ | Instance time |
| **Dedicated (App Service)** | Manual or autoscale | No | 1+ | App Service plan cost |
| **Container Apps** | KEDA-driven | Yes/configurable | 0 or N | Container Apps pricing |

Flex Consumption is the current recommended plan for most functions. Use Premium for latency-sensitive workloads that cannot tolerate cold starts.

### Triggers and bindings

```
Trigger → Function invoked on each event
Input binding → Data read automatically before the function runs
Output binding → Data written automatically after the function returns
```

Brewbase uses a Storage Queue trigger and a Table Storage output binding (identity-based).

### Identity-based connections

Old pattern: connection string in app setting `AzureWebJobsStorage`.
New pattern: set `AzureWebJobsStorage__accountName` and assign `Storage Queue Data Message Processor` to the function's managed identity. No connection string stored.

### Poison messages

When a message fails processing 5 times (configurable), the runtime moves it to a poison queue: `<original-queue>-poison`. The function must:
1. Be **idempotent** — processing a message twice must not create duplicate effects
2. Alert on poison queue depth to trigger manual review

## 5. Architecture and working principles

```mermaid
graph TD
    OrdersAPI[orders-api\nContainer App] -->|enqueue| Queue[Storage Queue:\norder-notifications]
    Queue -->|trigger| Function[Azure Function:\nProcessOrderNotification]
    Function -->|output binding| Table[Table Storage:\nnotification-log]
    Function -->|HTTP call| EmailSvc[Email provider]
    Queue -->|after 5 retries| Poison[Poison queue:\norder-notifications-poison]
    Function --> AppInsights[Application Insights:\nexecutions + exceptions]
```

## 6. Real-world engineering examples

**Poison message storm:** A logistics company's function processed tracking updates but had a bug where certain international characters in the shipper name caused an exception. After 5 retries, those messages went to the poison queue. Without a poison-queue monitor, 50,000 undelivered notifications accumulated overnight. Alerting on poison-queue depth >0 is now standard.

**Idempotency with Table Storage:** A payment function used a Cosmos DB record keyed on the payment ID as an idempotency guard: before processing, it checked for the key; if found, it returned success without re-charging. With a queue at-least-once delivery, every function should implement this.

**Brewbase context:** The worker function processes order notifications. The queue trigger checks `order-notifications` every 1 second. Failed messages (bad JSON, transient SMTP error) retry 5 times then land in `order-notifications-poison`.

## 7. Technical demonstration

```bash
RG="brewbase-dev-app-rg"
LOC="eastus"

# 1. Create storage account for function triggers and state
SA_FUNC="brewbasefunc$(openssl rand -hex 3)"
az storage account create \
  --name $SA_FUNC --resource-group $RG \
  --location $LOC --sku Standard_LRS \
  --kind StorageV2 --https-only true --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --tags env=dev team=platform project=brewbase

# Create the queue
az storage queue create --name order-notifications --account-name $SA_FUNC
az storage queue create --name order-notifications-poison --account-name $SA_FUNC

# 2. Create App Insights workspace (or reuse from L21)
az monitor app-insights component create \
  --app brewbase-dev-insights \
  --location $LOC --resource-group $RG \
  --workspace "$(az monitor log-analytics workspace list --resource-group $RG --query '[0].id' -o tsv)" \
  --tags env=dev project=brewbase 2>/dev/null || true

# 3. Create the Function App (Flex Consumption)
az functionapp create \
  --name brewbase-dev-notifications-fn \
  --resource-group $RG \
  --storage-account $SA_FUNC \
  --consumption-plan-location $LOC \
  --runtime python \
  --runtime-version 3.11 \
  --functions-version 4 \
  --app-insights brewbase-dev-insights \
  --tags env=dev team=platform project=brewbase

# 4. Assign user-assigned managed identity
MI_RESOURCE_ID=$(az identity show --name brewbase-dev-worker-mi \
  --resource-group brewbase-dev-shared-rg --query id -o tsv)
az functionapp identity assign \
  --name brewbase-dev-notifications-fn \
  --resource-group $RG --identities $MI_RESOURCE_ID

# 5. Set identity-based connection (no connection string)
az functionapp config appsettings set \
  --name brewbase-dev-notifications-fn --resource-group $RG \
  --settings AzureWebJobsStorage__accountName=$SA_FUNC \
             AzureWebJobsStorage__credential=managedidentity

# 6. Grant storage roles to the managed identity
MI_PRINCIPAL=$(az identity show --name brewbase-dev-worker-mi \
  --resource-group brewbase-dev-shared-rg --query principalId -o tsv)
SA_SCOPE="/subscriptions/$(az account show --query id -o tsv)/resourceGroups/$RG/providers/Microsoft.Storage/storageAccounts/$SA_FUNC"
az role assignment create --assignee $MI_PRINCIPAL \
  --role "Storage Queue Data Message Processor" --scope $SA_SCOPE
az role assignment create --assignee $MI_PRINCIPAL \
  --role "Storage Blob Data Contributor" --scope $SA_SCOPE
az role assignment create --assignee $MI_PRINCIPAL \
  --role "Storage Table Data Contributor" --scope $SA_SCOPE

# 7. Deploy sample function (function.py)
# Queue trigger + Table output binding — deploy via zip
# cat function_app.py (abbreviated)
cat << 'EOF'
import azure.functions as func
import json, logging

app = func.FunctionApp()

@app.queue_trigger(arg_name="msg", queue_name="order-notifications",
                   connection="AzureWebJobsStorage")
@app.table_output(arg_name="$return", table_name="notification-log",
                  connection="AzureWebJobsStorage")
def process_order_notification(msg: func.QueueMessage) -> func.TableRow:
    data = json.loads(msg.get_body().decode())
    logging.info("Processing order %s", data.get("order_id"))
    return func.TableRow(PartitionKey="notifications",
                         RowKey=data["order_id"],
                         Status="sent")
EOF

# 8. Send test messages
for i in $(seq 1 10); do
  az storage message put \
    --queue-name order-notifications \
    --account-name $SA_FUNC \
    --auth-mode login \
    --content "{\"order_id\": \"ord-$(date +%s%N)-$i\", \"customer\": \"test@example.com\"}"
done
```

## 8. Hands-on lab

See [labs/LAB17_Order_notifications_with_a_queue-triggered_function/README.md](../labs/LAB17_Order_notifications_with_a_queue-triggered_function/README.md).

**Goal:** Create a Python queue-triggered function with identity-based storage connections, process 500 messages including malformed ones, and inspect the poison queue and Application Insights.

**Success criteria:**
- Valid messages appear in Table Storage: `az storage entity query --table-name notification-log`
- Malformed messages appear in poison queue: `az storage message peek --queue-name order-notifications-poison`
- Application Insights shows executions: `az monitor app-insights query --app brewbase-dev-insights --analytics-query 'requests | take 5'`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| AzureWebJobsStorage still a connection string | Function cannot authenticate | Replace with `AzureWebJobsStorage__accountName` + `__credential=managedidentity` |
| Missing `Storage Queue Data Message Processor` role | Function silently cannot read messages | Grant `Storage Queue Data Message Processor` to the function's MI on the storage account |
| Non-idempotent function with at-least-once queue | Duplicate side effects (double emails) | Use Table Storage or Cosmos DB idempotency guard keyed on message ID |
| Poison queue not monitored | Silent message loss | Create a metric alert on poison queue message count > 0 |
| Cold start causes first message delay | First message takes 10-30 seconds | Use `always-ready-instances: 1` in Flex Consumption or use Premium plan |

## 10. Best practices

1. **Use identity-based connections** — connection strings can be leaked; managed identity access uses token-based authentication with no stored credential.
2. **Make functions idempotent** — Storage Queue delivers at-least-once; a message may arrive twice (network hiccup, timeout); always guard against duplicate processing.
3. **Monitor the poison queue** — a poison queue depth >0 means data loss; alert immediately and investigate before the queue fills.
4. **Use Application Insights** — the `traces`, `requests`, and `exceptions` tables give full execution context; wire up at function creation, not after incidents.
5. **Test with malformed messages** — send messages with missing fields, extra whitespace, non-JSON payloads; functions that crash on bad input fill the poison queue quickly.

## 11. Knowledge check

1. Flex Consumption differs from the Consumption plan in that:
   a) It costs more per execution  b) It supports pre-warmed instances to reduce cold starts  c) It does not scale to zero  d) It requires a dedicated storage account

2. The poison queue pattern moves a message there after:
   a) The first failed processing attempt  b) The message expires  c) The maximum retry count is exceeded (default 5)  d) The queue reaches maximum depth

3. Identity-based connections for Azure Functions store:
   a) The storage account key in an app setting  b) Only the account name and a managed identity credential type  c) A SAS token with 24-hour expiry  d) The connection string in Key Vault

4. Idempotency in a queue-triggered function means:
   a) Processing a message exactly once  b) Processing a message again produces the same result as processing it once  c) The message is never retried  d) Ordering of messages is guaranteed

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Add a 5-second artificial delay to the function to simulate slow notification sending, then send 100 messages concurrently and observe how the Functions runtime scales out.
2. Send 50 messages with no `order_id` field (malformed), verify they reach the poison queue, and create an alert that fires when poison queue depth exceeds 0.
3. Write a Durable Function (concept: orchestrator + activity) that sequences a "validate order" activity before the "send notification" activity.

## 13. Lesson summary

Azure Functions on the Flex Consumption plan scales to zero and runs event-driven code without infrastructure management. Queue triggers use at-least-once delivery; functions must be idempotent. Identity-based connections replace connection strings with managed identity token exchange. The poison queue captures messages that fail after the retry limit; monitoring its depth is critical. Brewbase's notification worker now processes order messages from a Storage queue, logs results to Table Storage, and surfaces executions in Application Insights.

## 14. Further learning

- [Azure Functions overview](https://learn.microsoft.com/en-us/azure/azure-functions/functions-overview)
- [Azure Queue Storage trigger](https://learn.microsoft.com/en-us/azure/azure-functions/functions-bindings-storage-queue-trigger)
- [Identity-based connections for Azure Functions](https://learn.microsoft.com/en-us/azure/azure-functions/functions-reference#configure-an-identity-based-connection)
- [Durable Functions overview](https://learn.microsoft.com/en-us/azure/azure-functions/durable/durable-functions-overview)

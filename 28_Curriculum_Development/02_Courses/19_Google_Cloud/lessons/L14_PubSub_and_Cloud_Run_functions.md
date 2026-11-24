---
id: C19-L14
title: "Pub/Sub and Cloud Run functions"
course: C19
module: C19-M4
lesson_number: 14
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Brewbase processes order events asynchronously: an order is placed, an event is published, and multiple downstream services (inventory, notifications, analytics) consume it independently. This decoupling pattern — using Pub/Sub as the message bus — prevents one slow downstream service from blocking the order-taking flow. This lesson covers Pub/Sub topics and subscriptions, push vs pull delivery, dead-letter topics, and Cloud Run functions as lightweight event-driven processors.

## 2. Prerequisites

- C19-L13 completed: Cloud Run services
- C19-L02 completed: IAM and service accounts
- Familiarity with pub/sub messaging patterns (C07 or equivalent)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create Pub/Sub topics and subscriptions with appropriate retention and ack deadline settings
2. Publish and consume messages using pull delivery from a VM and push delivery to a Cloud Run service
3. Configure dead-letter topics for failed message handling
4. Deploy a Cloud Run function (2nd gen) triggered by Pub/Sub
5. Explain exactly-once delivery vs at-least-once and design idempotent message handlers

## 4. Conceptual explanation

### Pub/Sub model

| Component | Description |
|---|---|
| **Topic** | The named channel; publishers send messages here |
| **Subscription** | A named reader of a topic; messages delivered to subscribers |
| **Message** | Up to 10 MB of data + attributes (key-value metadata) |
| **Acknowledgement** | Subscriber confirms processing; unacknowledged messages are redelivered |
| **Retention** | How long undelivered messages are kept (default 7 days; max 7 days) |

### Pull vs push delivery

**Pull:** The subscriber calls `subscriptions.pull` to receive messages. Suitable for high-throughput consumers, batch processors, and VMs/Cloud Run services that want to control fetch rate.

**Push:** Pub/Sub sends HTTP POST requests to a URL (a Cloud Run service or any HTTPS endpoint). Suitable for event-driven processors, webhooks, and Cloud Run services that should scale on message arrival.

```
Push subscription → HTTP POST → Cloud Run service → ack (HTTP 200) or nack (HTTP 500)
```

The push endpoint must return 200–299 within the ack deadline (default 600s) or Pub/Sub redelivers.

### Dead-letter topics

When a message fails processing repeatedly (exceeds `--max-delivery-attempts`), Pub/Sub moves it to a **dead-letter topic**. This prevents a poison pill message from blocking an entire subscription.

```bash
gcloud pubsub subscriptions create orders-sub \
  --topic=order-events \
  --dead-letter-topic=order-events-dlq \
  --max-delivery-attempts=5
```

Create a matching subscription on the DLQ topic for manual investigation and replay.

### At-least-once delivery and idempotency

Pub/Sub guarantees **at-least-once delivery** — a message may be delivered more than once (network retries, ack timeout). Consumers must be **idempotent**: processing the same message twice must produce the same result.

Design patterns:
- Use the `messageId` as a deduplication key
- Write with `INSERT ... ON CONFLICT DO NOTHING` (PostgreSQL) for database writes
- Use a Redis or Cloud Memorystore key to track processed message IDs

**Pub/Sub Lite** offers exactly-once semantics in a region, at the cost of higher latency and no cross-region guarantees.

### Cloud Run functions (2nd gen)

Cloud Run functions (formerly Cloud Functions 2nd gen) are HTTP-triggered or event-triggered containers. They are Cloud Run services under the hood, with:

- Automatic HTTP trigger endpoint
- Longer timeout (up to 60 minutes for event-triggered)
- Pub/Sub trigger via Eventarc

Deploy a function from source code:
```bash
gcloud functions deploy process-order-event \
  --gen2 \
  --runtime=python312 \
  --region=us-central1 \
  --source=./functions/order-processor \
  --entry-point=handle_order \
  --trigger-topic=order-events
```

## 5. Architecture and working principles

```mermaid
%% Brewbase async order processing with Pub/Sub
graph LR
    API[Cloud Run\norders-api] -->|publish| TOPIC[Pub/Sub topic\norder-events]
    TOPIC --> PULL_SUB[Pull subscription\norder-inventory-sub]
    TOPIC --> PUSH_SUB[Push subscription\norder-notify-sub]
    PUSH_SUB -->|HTTP POST| NOTIFY[Cloud Run function\nnotify-customer]
    PULL_SUB --> INVENTORY[Cloud Run\ninventory-worker]
    TOPIC --> DLQ_SUB[Dead-letter topic\norder-events-dlq]
    PULL_SUB -. fail 5x .-> DLQ_SUB

    style TOPIC fill:#4285f4,color:#fff
    style DLQ_SUB fill:#ea4335,color:#fff
    style NOTIFY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The poison pill outage:** A logistics platform had a push subscription to a Cloud Run service. One message contained a malformed order ID that crashed the processor with an unhandled exception. The processor returned HTTP 500; Pub/Sub kept redelivering; the subscription backlog grew to millions. Without a dead-letter topic configured, the DLQ pattern would have isolated the bad message after 5 attempts and let the subscription drain normally.

**The duplicate charge:** An e-commerce platform processed payment events from Pub/Sub. During a network issue, a payment message was delivered twice. The payment processor was not idempotent — it charged the customer twice. Adding `INSERT INTO payments (message_id, ...) ON CONFLICT (message_id) DO NOTHING` prevented the duplicate charge. The `messageId` from the Pub/Sub envelope served as the idempotency key.

**The push endpoint timeout:** A webhook processor that made several external API calls took 90 seconds to complete. The Pub/Sub push subscription had an ack deadline of 60 seconds (the default). The message was redelivered before processing finished, causing duplicate webhook delivery. Extending the ack deadline to 300 seconds solved the redelivery issue.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# --- Enable APIs ---
gcloud services enable \
  pubsub.googleapis.com \
  cloudfunctions.googleapis.com \
  eventarc.googleapis.com \
  --project="$PROJECT"

# --- Create topics ---
gcloud pubsub topics create order-events \
  --message-retention-duration=7d \
  --project="$PROJECT"

gcloud pubsub topics create order-events-dlq \
  --project="$PROJECT"

# --- Create pull subscription with DLQ ---
# Grant Pub/Sub the right to publish to the DLQ on delivery failure
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT" --format="value(projectNumber)")
gcloud pubsub topics add-iam-policy-binding order-events-dlq \
  --member="serviceAccount:service-$PROJECT_NUMBER@gcp-sa-pubsub.iam.gserviceaccount.com" \
  --role="roles/pubsub.publisher"

gcloud pubsub subscriptions create order-inventory-sub \
  --topic=order-events \
  --ack-deadline=120 \
  --message-retention-duration=7d \
  --expiration-period=never \
  --dead-letter-topic=order-events-dlq \
  --max-delivery-attempts=5 \
  --project="$PROJECT"

# --- Publish a test message ---
gcloud pubsub topics publish order-events \
  --message='{"order_id": "ORD-001", "customer": "alice", "items": 3}' \
  --attribute="source=api,version=1" \
  --project="$PROJECT"

# --- Pull and acknowledge ---
MSG=$(gcloud pubsub subscriptions pull order-inventory-sub \
  --auto-ack \
  --limit=1 \
  --format="value(message.data)" \
  --project="$PROJECT")
echo "Received: $(echo "$MSG" | base64 -d)"

# --- Create push subscription to a Cloud Run service ---
# (Requires the Cloud Run service URL)
SERVICE_URL=$(gcloud run services describe brewbase-orders-api \
  --region="$REGION" --format="value(status.url)" --project="$PROJECT" 2>/dev/null || \
  echo "https://placeholder.example.com")

# Grant Pub/Sub permission to invoke the Cloud Run service
gcloud run services add-iam-policy-binding brewbase-orders-api \
  --region="$REGION" \
  --member="serviceAccount:service-$PROJECT_NUMBER@gcp-sa-pubsub.iam.gserviceaccount.com" \
  --role="roles/run.invoker" \
  --project="$PROJECT" 2>/dev/null || echo "Service not yet deployed"

gcloud pubsub subscriptions create order-notify-push-sub \
  --topic=order-events \
  --push-endpoint="$SERVICE_URL/webhooks/order-event" \
  --push-auth-service-account="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --ack-deadline=300 \
  --project="$PROJECT" 2>/dev/null || echo "Skipped: SERVICE_URL placeholder"

# --- Deploy a Cloud Run function (2nd gen) triggered by Pub/Sub ---
mkdir -p /tmp/order-processor
cat > /tmp/order-processor/main.py <<'PYEOF'
import base64, json, functions_framework

@functions_framework.cloud_event
def handle_order(cloud_event):
    data = base64.b64decode(cloud_event.data["message"]["data"]).decode("utf-8")
    order = json.loads(data)
    print(f"Processing order: {order.get('order_id', 'unknown')}")
PYEOF

cat > /tmp/order-processor/requirements.txt <<'REQ'
functions-framework==3.8.0
REQ

gcloud functions deploy process-order-event \
  --gen2 \
  --runtime=python312 \
  --region="$REGION" \
  --source=/tmp/order-processor \
  --entry-point=handle_order \
  --trigger-topic=order-events \
  --service-account="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --project="$PROJECT"

# Verify the function deployed
gcloud functions describe process-order-event \
  --gen2 \
  --region="$REGION" \
  --format="value(state)" \
  --project="$PROJECT"

# --- Check DLQ subscription for failed messages ---
gcloud pubsub subscriptions pull order-events-dlq-sub \
  --limit=5 \
  --format="value(message.data,deliveryAttempt)" \
  --project="$PROJECT" 2>/dev/null || echo "No DLQ subscription created yet"

# --- Cleanup ---
# gcloud functions delete process-order-event --gen2 --region="$REGION" --quiet
# gcloud pubsub subscriptions delete order-inventory-sub order-notify-push-sub --quiet
# gcloud pubsub topics delete order-events order-events-dlq --quiet
```

## 8. Hands-on lab

See [labs/LAB14_Brewbase_async_events_with_PubSub/README.md](../labs/LAB14_Brewbase_async_events_with_PubSub/README.md).

**Goal:** Create `order-events` and `order-events-dlq` topics; create a pull subscription with DLQ configured; publish 5 messages; pull and acknowledge them; deploy a Cloud Run function triggered by the topic; verify the function logs show message processing.

**Success criteria:**
- `gcloud pubsub subscriptions pull` returns messages with the correct data
- Cloud Run function logs show "Processing order" entries for each published message
- DLQ receives messages that exceed max delivery attempts (simulated by returning HTTP 500)
- Topics and subscriptions deleted at lab end

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Push endpoint not HTTPS | Subscription creation fails | Cloud Run always provides HTTPS; ensure the URL starts with `https://` |
| Pub/Sub SA missing DLQ publisher role | DLQ never receives failed messages | Grant `roles/pubsub.publisher` on the DLQ topic to the Pub/Sub SA |
| Non-idempotent message handler | Duplicate processing on redelivery | Use `messageId` as a deduplication key; implement UPSERT patterns |
| Ack deadline shorter than processing time | Message redelivered during processing | Extend ack deadline beyond max processing time + buffer |
| Cloud Run function not receiving messages | No logs after publishing | Check Eventarc trigger status and ensure the function SA has `pubsub.subscriber` |

## 10. Best practices

1. **Configure dead-letter topics on all subscriptions** — without DLQ, a single bad message blocks the entire subscription.
2. **Design all message handlers to be idempotent** — at-least-once delivery is the default; duplicates are normal, not bugs.
3. **Set message retention to 7 days** — messages not consumed within the window are dropped; monitor subscription backlog and alert before the retention window expires.
4. **Use push subscriptions for serverless consumers** — they scale Cloud Run on message arrival without polling.
5. **Never put large payloads in messages** — the 10 MB limit is a ceiling; keep messages small (< 1 KB) with references to Cloud Storage for larger payloads.
6. **Monitor `pubsub.googleapis.com/subscription/num_undelivered_messages`** — a growing backlog means the subscriber is too slow or failing.

## 11. Knowledge check

1. At-least-once delivery in Pub/Sub means:
   a) Every message is delivered exactly once
   b) A message may be delivered more than once; consumers must handle duplicates
   c) Messages are delivered in order
   d) At least one message per second is guaranteed

2. A dead-letter topic receives messages when:
   a) The topic is deleted
   b) A message exceeds the max delivery attempts without being acknowledged
   c) The subscriber acknowledges with a failure code
   d) The message exceeds the 10 MB size limit

3. A push subscription:
   a) Requires the subscriber to call the Pub/Sub API to fetch messages
   b) Has Pub/Sub deliver messages via HTTP POST to a specified URL
   c) Can only deliver to Cloud Run services
   d) Does not support dead-letter topics

4. Cloud Run functions 2nd gen differ from 1st gen by:
   a) Being built on the App Engine runtime
   b) Being built on Cloud Run, supporting longer timeouts, more memory, and Eventarc triggers
   c) Only supporting Go and Java runtimes
   d) Not supporting Pub/Sub triggers

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Publish 100 messages with `order_id` values from `ORD-001` to `ORD-100`. Write a pull loop that processes messages and writes the `order_id` to a Cloud Storage file, skipping duplicates using the `messageId`.
2. Simulate a DLQ scenario: deploy a Cloud Run function that returns HTTP 500 for every message. Verify that after 5 attempts, messages appear in the DLQ topic. Write a replay script that moves DLQ messages back to the original topic.
3. Use **Pub/Sub Lite** to create a topic and subscription in `us-central1` zone `a`. Compare throughput, latency, and cost per message to standard Pub/Sub.

## 13. Lesson summary

Pub/Sub decouples producers and consumers: topics receive published messages; subscriptions deliver them. Pull subscriptions poll; push subscriptions POST to an HTTPS endpoint. At-least-once delivery means duplicates are possible — design all handlers to be idempotent using `messageId` as a deduplication key. Dead-letter topics isolate poison pill messages after a configurable number of failed deliveries. Cloud Run functions (2nd gen) are Cloud Run services with automatic event triggers via Eventarc; they can be triggered directly by Pub/Sub topics. Monitor subscription backlog and alert before the retention window expires.

## 14. Further learning

- [Pub/Sub overview](https://cloud.google.com/pubsub/docs/overview) — delivery semantics, message ordering, and retention
- [Dead-letter topics](https://cloud.google.com/pubsub/docs/dead-letter-topics) — configuration and replay patterns
- [Cloud Run functions overview](https://cloud.google.com/functions/docs/concepts/overview) — 1st vs 2nd gen and Eventarc triggers
- [Pub/Sub to Cloud Run (push)](https://cloud.google.com/run/docs/tutorials/pubsub) — end-to-end tutorial
- [Pub/Sub best practices](https://cloud.google.com/pubsub/docs/best-practices) — message size, deduplication, and backpressure

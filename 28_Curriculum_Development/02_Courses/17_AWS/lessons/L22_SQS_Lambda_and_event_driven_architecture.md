---
id: C17-L22
title: "Lambda and event-driven Brewbase notifications"
course: C17
module: C17-M5
lesson_number: 22
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Event-driven architecture decouples producers and consumers: the producer (the orders-api) sends a message to a queue; the consumer (the Lambda function) processes it independently. If the consumer is slow or fails, the queue holds the messages until the consumer catches up. This pattern makes Brewbase's order processing resilient to consumer failures and naturally handles traffic spikes.

Amazon SQS (Simple Queue Service) is a managed message queue. AWS Lambda is a serverless compute service that runs code in response to events, including SQS messages. DynamoDB is a fully managed NoSQL database with single-digit millisecond latency at any scale.

## 2. Prerequisites

- Completed C17-L08 (IAM — Lambda execution role)
- Completed C17-L06 (VPC — Lambda can run in a VPC for private resource access)
- Basic understanding of JSON (SQS messages are JSON)

## 3. Learning objectives

- Explain the SQS standard queue vs. FIFO queue tradeoffs
- Configure SQS visibility timeout, retention period, and dead-letter queue (DLQ)
- Write a Lambda function that processes SQS events in batches with error handling
- Connect SQS to Lambda with an event source mapping

## 4. Conceptual explanation

### SQS standard vs. FIFO queues

**Standard queue**: at-least-once delivery (a message may be delivered more than once), best-effort ordering (messages may arrive out of order). Unlimited throughput. Use for the Brewbase order notification queue — exact ordering is not required, and idempotency handles duplicate messages.

**FIFO queue**: exactly-once processing, strict first-in-first-out ordering. Up to 3,000 messages/second with batching (or 300 without). Queue name must end in `.fifo`. Use when the order of operations matters (e.g., bank transactions).

### Key SQS settings

**Visibility timeout**: when a consumer receives a message, the message becomes invisible to other consumers for the visibility timeout duration. If the consumer deletes the message before the timeout, it is gone. If the consumer crashes, the message reappears after the timeout for another consumer to process. Set the visibility timeout to at least 6× the Lambda function timeout.

**Message retention period**: how long SQS retains a message if it is not consumed (default 4 days, max 14 days). After retention expires, the message is deleted.

**Dead-letter queue (DLQ)**: a separate queue where messages go after `maxReceiveCount` failed delivery attempts. The DLQ captures poison-pill messages (messages that always cause the Lambda to fail) for inspection and reprocessing.

**Batch size**: how many messages Lambda receives per invocation (up to 10,000 for standard, 10 for FIFO). A larger batch size increases throughput but means a Lambda failure may cause all messages in the batch to retry.

### Lambda basics for SQS processing

Lambda is billed per 1-millisecond of compute time and per 1 million invocations (the first 1M per month is free). There is no server to provision; Lambda runs your code in a managed runtime (Python 3.11, Node.js 20, Java 21, etc.) and scales automatically based on the number of messages in the queue.

**Event source mapping**: the connection between SQS and Lambda. It is managed by AWS — Lambda polls the queue on your behalf and invokes your function with a batch of messages.

**Concurrency**: each Lambda invocation processes one batch. To process 100 batches concurrently, AWS runs 100 Lambda invocations in parallel (up to the account concurrency limit).

**Partial batch response**: if your Lambda function processes some messages in a batch successfully and fails on others, return `{"batchItemFailures": [{"itemIdentifier": "<messageId>"}]}` to tell SQS which messages failed. SQS retries only the failed messages, not the entire batch.

### DynamoDB basics

DynamoDB stores items in tables. Each item has a primary key (partition key + optional sort key) and any number of additional attributes. DynamoDB uses partition keys to distribute data across multiple storage nodes — choosing a good partition key (high cardinality, uniform distribution) is critical for performance.

**On-demand capacity**: DynamoDB scales automatically, billing per read/write request unit. Best for unpredictable or low traffic. The Brewbase orders table uses on-demand capacity.

**Provisioned capacity**: set read and write capacity units (RCUs/WCUs) in advance. AWS auto scaling can adjust within defined limits. Better for predictable, sustained traffic with cost control.

### Key terms

| Term | Definition |
|---|---|
| Visibility timeout | Time a message is hidden from other consumers after being received |
| Dead-letter queue | A queue that receives messages that failed processing after maxReceiveCount attempts |
| Event source mapping | A Lambda configuration that polls an SQS queue and invokes the function |
| Partial batch response | Returning the IDs of failed messages so SQS retries only those, not the whole batch |
| Partition key | The DynamoDB attribute used to distribute items across storage nodes |
| On-demand capacity | DynamoDB billing mode that scales automatically per request |

## 5. Architecture and working principles

```mermaid
%% C17-D13 — SQS Lambda DynamoDB event flow: order placed → SQS → Lambda → DynamoDB for Brewbase
sequenceDiagram
    participant API as Orders API
    participant SQS as SQS Queue<br/>(brewbase-orders)
    participant DLQ as Dead-Letter Queue<br/>(brewbase-orders-dlq)
    participant Lambda as Lambda Function<br/>(process-order)
    participant DDB as DynamoDB<br/>(Orders table)

    API->>SQS: SendMessage (order JSON)
    Note over SQS: visibilityTimeout=30s<br/>maxReceiveCount=3
    SQS->>Lambda: Event (batch ≤10 messages)
    Lambda->>DDB: PutItem (order record)
    Lambda-->>SQS: Delete on success (implicit)
    SQS->>DLQ: Move after 3 failures
```

## 6. Real-world engineering examples

**Order spike during flash sale**: Brewbase's flash sale generates 5,000 orders in 60 seconds. The orders-api sends each order to SQS as a JSON message. Lambda's event source mapping detects the queue depth growing and invokes up to 500 Lambda instances concurrently (1,000 messages in queue ÷ batch size of 10 = 100 invocations, each processing 10 messages). The queue drains within 2–3 minutes regardless of how many Lambda instances AWS starts. Without SQS, the orders-api would need to handle all 5,000 DynamoDB writes directly under peak load.

**Poison-pill handling**: a corrupt order message (missing the `order_id` field) causes the Lambda function to throw a `KeyError`. After 3 retries (`maxReceiveCount=3`), SQS moves the message to the DLQ. An alarm fires (`ApproximateNumberOfMessagesVisible > 0` on the DLQ), alerting the engineering team. The team inspects the DLQ message, fixes the message format in the orders-api, and replays the corrected message.

## 7. Technical demonstration

```bash
# 1. Create the DLQ
DLQ_URL=$(aws sqs create-queue \
  --queue-name brewbase-orders-dlq \
  --query 'QueueUrl' --output text \
  --profile brewbase-lab)
DLQ_ARN=$(aws sqs get-queue-attributes \
  --queue-url $DLQ_URL \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' --output text \
  --profile brewbase-lab)
echo "DLQ ARN: $DLQ_ARN"

# 2. Create the main queue with the DLQ
QUEUE_URL=$(aws sqs create-queue \
  --queue-name brewbase-orders \
  --attributes '{
    "VisibilityTimeout": "30",
    "MessageRetentionPeriod": "345600",
    "RedrivePolicy": "{\"deadLetterTargetArn\":\"'"$DLQ_ARN"'\",\"maxReceiveCount\":\"3\"}"
  }' \
  --query 'QueueUrl' --output text \
  --profile brewbase-lab)
QUEUE_ARN=$(aws sqs get-queue-attributes \
  --queue-url $QUEUE_URL \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' --output text \
  --profile brewbase-lab)

# 3. Create the DynamoDB table
aws dynamodb create-table \
  --table-name brewbase-orders \
  --attribute-definitions AttributeName=order_id,AttributeType=S \
  --key-schema AttributeName=order_id,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --profile brewbase-lab

# 4. Deploy the Lambda function (zip the Python code first)
cat > process_order.py << 'PYTHON'
import json, boto3, logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)
ddb = boto3.resource("dynamodb")
table = ddb.Table("brewbase-orders")

def handler(event, context):
    failures = []
    for record in event["Records"]:
        msg_id = record["messageId"]
        try:
            body = json.loads(record["body"])
            table.put_item(Item={
                "order_id": body["order_id"],
                "customer_id": body["customer_id"],
                "total": str(body["total"]),
                "status": "received"
            })
            logger.info(f"Processed order {body['order_id']}")
        except Exception as e:
            logger.error(f"Failed {msg_id}: {e}")
            failures.append({"itemIdentifier": msg_id})
    return {"batchItemFailures": failures}
PYTHON

zip function.zip process_order.py

aws lambda create-function \
  --function-name process-order \
  --runtime python3.11 \
  --role $LAMBDA_EXECUTION_ROLE_ARN \
  --handler process_order.handler \
  --zip-file fileb://function.zip \
  --timeout 30 \
  --profile brewbase-lab

# 5. Create the event source mapping
aws lambda create-event-source-mapping \
  --event-source-arn $QUEUE_ARN \
  --function-name process-order \
  --batch-size 10 \
  --function-response-types ReportBatchItemFailures \
  --profile brewbase-lab

# 6. Test: send a message
aws sqs send-message \
  --queue-url $QUEUE_URL \
  --message-body '{"order_id":"ORD-001","customer_id":"CUST-123","total":49.99}' \
  --profile brewbase-lab

# Check DynamoDB for the written record
sleep 10
aws dynamodb get-item \
  --table-name brewbase-orders \
  --key '{"order_id":{"S":"ORD-001"}}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB22 — Wire up SQS, Lambda and DynamoDB for order processing](../labs/LAB22_SQS_Lambda_DynamoDB_order_processing/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Setting visibility timeout shorter than Lambda timeout**: if the Lambda function takes 25 seconds and the visibility timeout is 20 seconds, the message reappears in the queue before Lambda finishes and is processed a second time (double processing). Set visibility timeout = at least 6 × Lambda timeout.
- **Not using `ReportBatchItemFailures`**: without partial batch response, if any message in a batch fails, all messages in the batch retry (including successfully processed ones). With `ReportBatchItemFailures`, only the failed messages retry.
- **Not creating a DLQ**: without a DLQ, a poison-pill message retries indefinitely, blocking the queue and generating Lambda invocation costs. Always attach a DLQ with a `maxReceiveCount` of 3–5.
- **Using a non-idempotent write for SQS standard queues**: SQS standard queues deliver at least once — the same message may arrive twice. If the Lambda function's `PutItem` uses `ConditionExpression=attribute_not_exists(order_id)`, it safely rejects a duplicate write without throwing an exception.

## 10. Best practices

- **Use conditional writes for idempotency**: DynamoDB `PutItem` with `ConditionExpression=attribute_not_exists(order_id)` rejects duplicate writes silently (the item already exists). Handle the `ConditionalCheckFailedException` as a success (the write already happened).
- **Monitor the DLQ with a CloudWatch alarm**: set an alarm on `ApproximateNumberOfMessagesVisible > 0` on the DLQ. Any message in the DLQ indicates a persistent processing failure that needs investigation.
- **Tune the batch size for throughput vs. cost**: a larger batch size reduces Lambda invocations (cheaper) but means a timeout failure retries more messages. A batch of 10 is a good default; increase to 100–1000 for high-throughput pipelines where individual message processing is fast.
- **Use SQS FIFO only when ordering is truly required**: FIFO queues have lower throughput (3,000 messages/second max) and cost more. Most event-driven workloads tolerate out-of-order delivery if the processing logic is idempotent.

## 11. Knowledge check

1. **What is the difference between SQS standard and FIFO queues?**

<details><summary>Answer</summary>
Standard queues offer unlimited throughput but only at-least-once delivery (a message may be delivered more than once) and best-effort ordering (messages may arrive out of order). FIFO queues guarantee exactly-once processing and strict first-in-first-out ordering, but throughput is limited to 3,000 messages/second with batching. Use FIFO only when ordering or exactly-once delivery is required; use standard queues for most workloads where higher throughput and lower cost matter more than ordering.
</details>

2. **What is the visibility timeout, and what happens if it is shorter than the Lambda function's execution time?**

<details><summary>Answer</summary>
The visibility timeout is the period during which a message is hidden from other consumers after being received. If the visibility timeout is shorter than the Lambda function's execution time, the message reappears in the queue before Lambda finishes processing it. Another Lambda invocation picks up the same message and starts processing it again, resulting in double processing. This breaks idempotency and can cause duplicate records. Set the visibility timeout to at least 6× the maximum Lambda function timeout.
</details>

3. **What is a dead-letter queue, and when does a message move to it?**

<details><summary>Answer</summary>
A dead-letter queue (DLQ) is a separate SQS queue configured as the destination for messages that fail processing repeatedly. A message moves to the DLQ after it has been received (and not deleted) `maxReceiveCount` times. This prevents a poison-pill message (one that always causes the Lambda to fail) from blocking the queue indefinitely. The DLQ retains failed messages for inspection and reprocessing. Always set `maxReceiveCount=3–5` and monitor the DLQ with a CloudWatch alarm.
</details>

4. **What is a partial batch response (`ReportBatchItemFailures`), and why is it important?**

<details><summary>Answer</summary>
A partial batch response allows the Lambda function to report which specific messages in a batch failed, rather than reporting the entire batch as failed or succeeded. When Lambda returns `{"batchItemFailures": [{"itemIdentifier": "<messageId>"}]}`, SQS retries only the failed messages; successfully processed messages are deleted from the queue. Without this, any failure causes the entire batch (including successfully processed messages) to retry, leading to duplicate processing of successful messages. It requires setting `FunctionResponseType=ReportBatchItemFailures` on the event source mapping.
</details>

5. **What is the DynamoDB partition key, and why does cardinality matter?**

<details><summary>Answer</summary>
The partition key is the attribute DynamoDB uses to distribute items across its internal storage nodes (shards). Items with the same partition key are stored on the same shard. If the partition key has low cardinality (e.g., a boolean `is_active` with only two values), all items with `is_active=true` land on the same shard, creating a hot partition that throttles writes for that shard. High-cardinality partition keys (e.g., `order_id` with millions of unique values) distribute items evenly across all shards, enabling DynamoDB to scale horizontally without throttling.
</details>

6. **What is Lambda's execution role, and what permissions does the process-order function need?**

<details><summary>Answer</summary>
The Lambda execution role is an IAM role attached to the Lambda function that grants it permission to run and to call AWS services. For the `process-order` function: (1) `AWSLambdaBasicExecutionRole` (write logs to CloudWatch Logs); (2) `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:GetQueueAttributes` on the SQS queue (required for the event source mapping to poll and delete messages); (3) `dynamodb:PutItem` on the `brewbase-orders` DynamoDB table. The function does not need broad permissions — scope each permission to the specific resource ARN.
</details>

7. **What does `billing-mode PAY_PER_REQUEST` mean for DynamoDB?**

<details><summary>Answer</summary>
PAY_PER_REQUEST (on-demand) mode bills per read/write request unit: $0.25 per million writes and $0.05 per million reads (in ap-south-1). DynamoDB scales automatically to any traffic level with no capacity planning. It is more expensive per unit at high sustained throughput but eliminates the risk of throttling and over-provisioning. Use on-demand for unpredictable or low traffic; switch to provisioned capacity with auto scaling when traffic is predictable and cost optimisation is important.
</details>

8. **Why should you use `ConditionExpression=attribute_not_exists(order_id)` on the DynamoDB PutItem for SQS standard queues?**

<details><summary>Answer</summary>
SQS standard queues guarantee at-least-once delivery — the same message may be delivered more than once (e.g., a network glitch causes a retry, delivering a duplicate). Without a conditional write, processing a duplicate message overwrites the existing DynamoDB item with identical data (harmless) but could also run duplicate side effects (e.g., charging the customer twice, sending two confirmation emails). `attribute_not_exists(order_id)` makes the PutItem fail silently if the order already exists, making the write idempotent. Catch `ConditionalCheckFailedException` and treat it as a success.
</details>

## 12. Practical assignment

1. Create a DLQ and a main SQS queue with a redrive policy pointing to the DLQ
2. Create a DynamoDB table `brewbase-orders` with `order_id` as the partition key
3. Write a Python Lambda function that reads SQS messages, writes to DynamoDB, and returns partial batch failures
4. Create the Lambda function and event source mapping with `ReportBatchItemFailures`
5. Send 5 valid messages and 1 invalid message (missing `order_id`) and verify the invalid message ends up in the DLQ

## 13. Lesson summary

- SQS standard queues offer unlimited throughput with at-least-once delivery; FIFO queues add ordering and exactly-once processing at lower throughput
- Visibility timeout must be longer than the Lambda function timeout to prevent duplicate processing
- Dead-letter queues capture poison-pill messages; always monitor the DLQ with a CloudWatch alarm
- Partial batch response (`ReportBatchItemFailures`) retries only failed messages, not the entire batch
- DynamoDB on-demand capacity scales automatically with per-request billing

## 14. Further learning

- [Amazon SQS Developer Guide](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/)
- [Lambda with SQS event source](https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html)
- [Lambda partial batch response](https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html#services-sqs-batchfailurereporting)
- [DynamoDB Developer Guide](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/)
- [DynamoDB partition key design](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/bp-partition-key-design.html)

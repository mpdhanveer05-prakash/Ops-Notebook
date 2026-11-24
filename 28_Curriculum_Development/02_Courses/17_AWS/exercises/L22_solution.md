# L22 Practical Assignment — Solution

**C17-L22 — SQS, Lambda and event-driven architecture**

---

## Task 1: Create DLQ and main queue

```bash
# Create DLQ
DLQ_URL=$(aws sqs create-queue \
  --queue-name brewbase-orders-dlq \
  --query 'QueueUrl' --output text \
  --profile brewbase-lab)

DLQ_ARN=$(aws sqs get-queue-attributes \
  --queue-url $DLQ_URL \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' --output text \
  --profile brewbase-lab)
echo "DLQ: $DLQ_ARN"

# Create main queue with DLQ redrive policy
QUEUE_URL=$(aws sqs create-queue \
  --queue-name brewbase-orders \
  --attributes "{
    \"VisibilityTimeout\": \"180\",
    \"MessageRetentionPeriod\": \"345600\",
    \"RedrivePolicy\": \"{\\\"deadLetterTargetArn\\\":\\\"$DLQ_ARN\\\",\\\"maxReceiveCount\\\":\\\"3\\\"}\"
  }" \
  --query 'QueueUrl' --output text \
  --profile brewbase-lab)

QUEUE_ARN=$(aws sqs get-queue-attributes \
  --queue-url $QUEUE_URL \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' --output text \
  --profile brewbase-lab)
echo "Queue: $QUEUE_ARN"
```

---

## Task 2: Create DynamoDB table

```bash
aws dynamodb create-table \
  --table-name brewbase-orders \
  --attribute-definitions AttributeName=order_id,AttributeType=S \
  --key-schema AttributeName=order_id,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --profile brewbase-lab

aws dynamodb wait table-exists \
  --table-name brewbase-orders \
  --profile brewbase-lab
echo "Table ready"
```

---

## Task 3: Write the Lambda function

```python
# process_order.py
import json
import boto3
import logging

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
            order_id = body["order_id"]  # Will raise KeyError if missing
            table.put_item(
                Item={
                    "order_id": order_id,
                    "customer_id": body.get("customer_id", "unknown"),
                    "total": str(body.get("total", 0)),
                    "status": "received",
                },
                ConditionExpression="attribute_not_exists(order_id)",
            )
            logger.info(f"Processed order {order_id}")
        except ddb.meta.client.exceptions.ConditionalCheckFailedException:
            # Idempotent: order already written — treat as success
            logger.info(f"Duplicate order {body.get('order_id')} — skipped")
        except Exception as e:
            logger.error(f"Failed message {msg_id}: {e}")
            failures.append({"itemIdentifier": msg_id})

    return {"batchItemFailures": failures}
```

---

## Task 4: Deploy Lambda and event source mapping

```bash
# Package and deploy
zip function.zip process_order.py

aws lambda create-function \
  --function-name process-order \
  --runtime python3.11 \
  --role $LAMBDA_EXECUTION_ROLE_ARN \
  --handler process_order.handler \
  --zip-file fileb://function.zip \
  --timeout 30 \
  --profile brewbase-lab

# Create event source mapping with partial batch response
aws lambda create-event-source-mapping \
  --event-source-arn $QUEUE_ARN \
  --function-name process-order \
  --batch-size 10 \
  --function-response-types ReportBatchItemFailures \
  --profile brewbase-lab
echo "Event source mapping created"
```

---

## Task 5: Send valid and invalid messages

```bash
# Send 5 valid messages
for i in 1 2 3 4 5; do
  aws sqs send-message \
    --queue-url $QUEUE_URL \
    --message-body "{\"order_id\":\"ORD-00$i\",\"customer_id\":\"CUST-$i\",\"total\":$((i * 10)).99}" \
    --profile brewbase-lab
  echo "Sent ORD-00$i"
done

# Send 1 invalid message (missing order_id)
aws sqs send-message \
  --queue-url $QUEUE_URL \
  --message-body '{"customer_id":"CUST-999","total":99.99}' \
  --profile brewbase-lab
echo "Sent invalid message"

# Wait for Lambda to process
sleep 60

# Verify valid orders in DynamoDB
for i in 1 2 3 4 5; do
  aws dynamodb get-item \
    --table-name brewbase-orders \
    --key "{\"order_id\":{\"S\":\"ORD-00$i\"}}" \
    --query 'Item.{order_id:order_id.S,status:status.S}' \
    --profile brewbase-lab
done

# Verify invalid message is in the DLQ (after 3 retries × maxReceiveCount)
sleep 120
aws sqs get-queue-attributes \
  --queue-url $DLQ_URL \
  --attribute-names ApproximateNumberOfMessages \
  --profile brewbase-lab
# Expected: ApproximateNumberOfMessages: 1
```

---

## Cleanup

```bash
aws lambda delete-function --function-name process-order --profile brewbase-lab
aws sqs delete-queue --queue-url $QUEUE_URL --profile brewbase-lab
aws sqs delete-queue --queue-url $DLQ_URL --profile brewbase-lab
aws dynamodb delete-table --table-name brewbase-orders --profile brewbase-lab
rm function.zip process_order.py
echo "Cleanup complete"
```

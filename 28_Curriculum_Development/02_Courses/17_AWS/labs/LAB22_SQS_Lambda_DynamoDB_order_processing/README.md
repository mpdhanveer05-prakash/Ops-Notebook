# LAB22 — Wire up SQS, Lambda and DynamoDB for order processing

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** SQS: $0 (free tier covers 1M requests/month). Lambda: $0 (free tier covers 1M invocations/month). DynamoDB: $0 (on-demand free tier covers 25 WCU-hours/month). Total ≈ $0 for this lab.  
**Estimated time:** ~90 minutes  

## Objective

Create an SQS queue with a DLQ, deploy a Python Lambda function with the SQS event source mapping, write processed orders to DynamoDB, and verify that an invalid message ends up in the DLQ after 3 failed processing attempts.

## Prerequisites

- IAM Lambda execution role with SQS read and DynamoDB write permissions
- `brewbase-lab` CLI profile
- Python 3.11 available locally (or use Cloud Shell)
- `zip` available locally

## Steps

### Part A: Create the queues

1. Create the DLQ:
```bash
DLQ_URL=$(aws sqs create-queue \
  --queue-name brewbase-orders-dlq \
  --query 'QueueUrl' --output text \
  --profile brewbase-lab)

DLQ_ARN=$(aws sqs get-queue-attributes \
  --queue-url $DLQ_URL \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' --output text \
  --profile brewbase-lab)
echo "DLQ: $DLQ_URL"
```

2. Create the main queue:
```bash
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
  --queue-url $QUEUE_URL --attribute-names QueueArn \
  --query 'Attributes.QueueArn' --output text \
  --profile brewbase-lab)
echo "Queue: $QUEUE_URL"
```

### Part B: Create DynamoDB table

3. Create the orders table:
```bash
aws dynamodb create-table \
  --table-name brewbase-orders \
  --attribute-definitions AttributeName=order_id,AttributeType=S \
  --key-schema AttributeName=order_id,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --profile brewbase-lab

aws dynamodb wait table-exists \
  --table-name brewbase-orders --profile brewbase-lab
echo "Table ready"
```

### Part C: Deploy the Lambda function

4. Write the Lambda code:
```bash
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
            order_id = body["order_id"]
            table.put_item(
                Item={"order_id": order_id, "status": "received", "total": str(body.get("total", 0))},
                ConditionExpression="attribute_not_exists(order_id)"
            )
            logger.info(f"OK: {order_id}")
        except ddb.meta.client.exceptions.ConditionalCheckFailedException:
            logger.info(f"Duplicate {body.get('order_id')} — skipped")
        except Exception as e:
            logger.error(f"FAIL {msg_id}: {e}")
            failures.append({"itemIdentifier": msg_id})
    return {"batchItemFailures": failures}
PYTHON

zip function.zip process_order.py
```

5. Create the Lambda function:
```bash
aws lambda create-function \
  --function-name process-order \
  --runtime python3.11 \
  --role $LAMBDA_EXECUTION_ROLE_ARN \
  --handler process_order.handler \
  --zip-file fileb://function.zip \
  --timeout 30 \
  --profile brewbase-lab
echo "Lambda deployed"
```

6. Create the event source mapping:
```bash
aws lambda create-event-source-mapping \
  --event-source-arn $QUEUE_ARN \
  --function-name process-order \
  --batch-size 10 \
  --function-response-types ReportBatchItemFailures \
  --profile brewbase-lab
echo "Event source mapping active"
```

### Part D: Test valid and invalid messages

7. Send 5 valid orders:
```bash
for i in 1 2 3 4 5; do
  aws sqs send-message \
    --queue-url $QUEUE_URL \
    --message-body "{\"order_id\":\"ORD-00$i\",\"customer_id\":\"C$i\",\"total\":$((i*10)).00}" \
    --profile brewbase-lab
done
echo "Sent 5 valid orders"
```

8. Send 1 invalid order (missing `order_id`):
```bash
aws sqs send-message \
  --queue-url $QUEUE_URL \
  --message-body '{"customer_id":"C999","total":9.99}' \
  --profile brewbase-lab
echo "Sent 1 invalid order"
```

9. Wait 60 seconds, then check DynamoDB:
```bash
sleep 60
for i in 1 2 3 4 5; do
  aws dynamodb get-item \
    --table-name brewbase-orders \
    --key "{\"order_id\":{\"S\":\"ORD-00$i\"}}" \
    --query 'Item.order_id.S' --output text \
    --profile brewbase-lab
done
# Expected: ORD-001 through ORD-005
```

10. Wait 3 more minutes (3 retries × 30-second visibility), then check DLQ:
```bash
sleep 180
aws sqs get-queue-attributes \
  --queue-url $DLQ_URL \
  --attribute-names ApproximateNumberOfMessages \
  --profile brewbase-lab
# Expected: ApproximateNumberOfMessages: 1
```

## Validation

Success criteria:
- DynamoDB table contains 5 items (ORD-001 through ORD-005)
- DLQ contains 1 message (the invalid order after 3 failed retries)
- Lambda CloudWatch Logs show success for valid orders and error for the invalid message

## Cleanup

```bash
aws lambda delete-function --function-name process-order --profile brewbase-lab
aws sqs delete-queue --queue-url $QUEUE_URL --profile brewbase-lab
aws sqs delete-queue --queue-url $DLQ_URL --profile brewbase-lab
aws dynamodb delete-table --table-name brewbase-orders --profile brewbase-lab
rm -f function.zip process_order.py
echo "Cleanup complete"
```

## Stretch goals (optional)

1. **DLQ alarm**: create a CloudWatch alarm on `ApproximateNumberOfMessages > 0` for the DLQ and configure an SNS topic to email you when it fires.
2. **Duplicate test**: send the same message (`ORD-001`) a second time and verify that the DynamoDB item is not duplicated (the `ConditionExpression` rejects it and the Lambda logs "Duplicate").
3. **FIFO queue**: replace the standard queue with a FIFO queue (`--queue-name brewbase-orders.fifo`) and add `--message-group-id default` to `send-message`. Note the queue name requirement for FIFO.

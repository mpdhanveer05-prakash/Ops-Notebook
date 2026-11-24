# L22 Knowledge Check — Answers

**C17-L22 — SQS, Lambda and event-driven architecture**

---

**Q1. What is the difference between SQS standard and FIFO queues?**

Standard queues offer unlimited throughput but only at-least-once delivery and best-effort ordering. FIFO queues guarantee exactly-once processing and strict ordering, but throughput is limited to 3,000 messages/second with batching. Use FIFO only when ordering or exactly-once delivery is required.

---

**Q2. What is the visibility timeout, and what happens if it is shorter than the Lambda function's execution time?**

The visibility timeout is the period during which a message is hidden from other consumers after being received. If shorter than the Lambda function's execution time, the message reappears in the queue before Lambda finishes and is processed a second time (double processing). Set it to at least 6× the maximum Lambda timeout.

---

**Q3. What is a dead-letter queue, and when does a message move to it?**

A DLQ is a separate SQS queue that receives messages that fail processing repeatedly. A message moves to the DLQ after `maxReceiveCount` failed delivery attempts. It prevents a poison-pill message from blocking the queue indefinitely. Always monitor the DLQ with a CloudWatch alarm.

---

**Q4. What is a partial batch response (`ReportBatchItemFailures`), and why is it important?**

Partial batch response allows Lambda to report which specific messages in a batch failed. SQS retries only the failed messages; successfully processed messages are deleted. Without this, any failure causes the entire batch to retry, leading to duplicate processing of successful messages.

---

**Q5. What is the DynamoDB partition key, and why does cardinality matter?**

The partition key distributes items across DynamoDB's internal storage nodes. Low-cardinality partition keys create hot partitions (all items on one shard), causing throttling. High-cardinality partition keys (e.g., `order_id`) distribute items evenly across all shards, enabling horizontal scaling.

---

**Q6. What is Lambda's execution role, and what permissions does the process-order function need?**

The Lambda execution role grants the function permission to call AWS services. The `process-order` function needs: (1) CloudWatch Logs write access; (2) `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:GetQueueAttributes` on the queue; (3) `dynamodb:PutItem` on the orders table. Scope each permission to the specific resource ARN.

---

**Q7. What does `billing-mode PAY_PER_REQUEST` mean for DynamoDB?**

PAY_PER_REQUEST (on-demand) mode bills per read/write request unit with no capacity planning. DynamoDB scales automatically to any traffic level. More expensive per unit at high sustained throughput but eliminates throttling and over-provisioning risk. Use on-demand for unpredictable or low traffic.

---

**Q8. Why should you use `ConditionExpression=attribute_not_exists(order_id)` on DynamoDB PutItem for SQS standard queues?**

SQS standard queues guarantee at-least-once delivery — the same message may be delivered more than once. `attribute_not_exists(order_id)` makes the PutItem fail silently if the order already exists, making the write idempotent. Catch `ConditionalCheckFailedException` and treat it as a success.

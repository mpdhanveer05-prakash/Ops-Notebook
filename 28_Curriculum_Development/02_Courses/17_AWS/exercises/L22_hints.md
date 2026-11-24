# L22 Knowledge Check — Hints

**C17-L22 — SQS, Lambda and event-driven architecture**

---

**Q1.** Standard queues sacrifice ordering and guarantee delivery for unlimited throughput. FIFO queues sacrifice throughput for strict ordering. Which Brewbase queue needs strict ordering?

**Q2.** Imagine the Lambda is still processing a message when the visibility timeout expires. The message reappears — what happens next?

**Q3.** A "poison pill" message is one that always causes a failure. Without a DLQ, how many times does SQS retry it? What happens to the queue?

**Q4.** Without `ReportBatchItemFailures`, the Lambda either succeeds (all messages deleted) or fails (all messages retry). What problem does this cause for messages that were processed successfully before the failure?

**Q5.** DynamoDB uses the partition key to decide which storage node holds an item. If all orders have `is_premium=true` as the partition key, all items go to the same node. What is the limit of one storage node?

**Q6.** Lambda needs to read from SQS (which the event source mapping does on its behalf) and write to DynamoDB. What specific SQS permissions does the event source mapping need on the Lambda's role?

**Q7.** PAY_PER_REQUEST scales automatically with no provisioned capacity. How is this different from provisioned mode? Which is better when traffic is unpredictable?

**Q8.** SQS standard guarantees at-least-once — the same message may arrive twice. If you write to DynamoDB twice with the same `order_id`, what happens without `attribute_not_exists`? What happens with it?

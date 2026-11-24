# L31 Knowledge Check — Answers

**C17-L31 — Capstone: build the full Brewbase stack**

---

**Q1.** Three things before ECS Fargate can pull from private ECR in a private subnet: (1) task execution role with `ecr:GetAuthorizationToken` and ECR repository permissions; (2) VPC Interface endpoints for `ecr.api` and `ecr.dkr`; (3) VPC Gateway endpoint for S3 (image layers are stored in S3). Missing the S3 endpoint causes image pull failures even with the ECR endpoints present.

**Q2.** Two causes: (1) container health check failing — ALB marks target unhealthy. Check `describe-target-health`; if `unhealthy`, fix the container/health-check path. (2) Target is healthy but application returns 5xx. Check ALB access logs or `HTTPCode_Target_5XX_Count` metric — look at application logs for the root cause (RDS connection, auth failure, etc.).

**Q3.** Step 7 (SQS→Lambda event source mapping) provides at-least-once delivery. Step 8 (DynamoDB `ConditionExpression=attribute_not_exists(order_id)`) makes the write idempotent — a duplicate SQS redelivery is a no-op at the application level.

**Q4.** Order: (1) KMS CMK — Secrets Manager and RDS reference it by ARN; (2) IAM roles — ECS task definitions reference task role and execution role ARNs; (3) Secrets Manager secrets — reference the CMK and are referenced by ECS task definitions. Each resource must exist before resources that reference it are created.

**Q5.** Check in order: (1) RDS SG inbound rules — does it allow TCP 5432 from the ECS task's SG? (2) Actual SG on the running ECS task — use `describe-tasks` → ENI ID → `describe-network-interfaces` to get the real SG IDs (may differ from intended). (3) RDS status — is the instance `available`?

**Q6.** Verify: (1) `describe-db-instances` confirms `MultiAZ: true` and `SecondaryAvailabilityZone` is a different AZ; (2) application uses the RDS endpoint DNS name, not a hardcoded IP (DNS auto-resolves post-failover); (3) optional: `reboot-db-instance --force-failover-db-instance` in a maintenance window and measure actual failover time (~60–120s).

**Q7.** `wait db-instance-available` polls every 30 seconds until RDS reaches `available` state. Without it, the script proceeds while RDS is still `creating` (10–20 minutes), ECS tasks start and immediately get `Connection refused`, causing cascade failures that look like application bugs.

**Q8.** Four checks: (1) `curl http://$ALB_DNS/health` → 200 `{"status":"ok","db":"connected"}`; (2) `curl -X POST /api/orders` → 201 with `order_id`; (3) `aws dynamodb get-item` for that order_id → item exists; (4) `aws sqs get-queue-attributes` on DLQ → `ApproximateNumberOfMessages = 0`.

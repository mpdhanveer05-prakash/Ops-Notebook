---
id: C17-L31
title: "Capstone: Brewbase from one instance to highly available, monitored and cost-controlled"
course: C17
module: C17-M7
lesson_number: 31
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 300
---

## 1. Lesson introduction

This capstone lesson assembles every Brewbase tier — VPC, IAM, RDS, ElastiCache, SQS, Lambda, ECS Fargate, ALB, Route 53, S3, KMS, Secrets Manager, and CloudWatch — into a single end-to-end production-grade deployment. Rather than re-teaching individual services, this lesson focuses on the integration points, ordering dependencies, and operational validation that only emerge when the full system runs together.

By the end, you will have a running Brewbase environment and a documented run-book that proves the HA and DR guarantees from L19.

## 2. Prerequisites

- Completed all lessons L01–L30
- Completed at least L06 (VPC), L07 (EC2/ASG), L11 (RDS), L15 (ElastiCache), L21 (ECS Fargate), L22 (SQS/Lambda), L25 (KMS/Secrets), L30 (CloudWatch)
- `brewbase-lab` AWS CLI profile configured for `ap-south-1`

## 3. Learning objectives

- Deploy the complete Brewbase stack in dependency order
- Validate end-to-end request flow from ALB → ECS → RDS → SQS → Lambda
- Verify HA guarantees (multi-AZ RDS, ECS multi-AZ placement, ALB health checks)
- Document and rehearse the DR runbook (promote read replica, update Route 53)

## 4. Conceptual explanation

### Deployment ordering

Cloud resources have dependency graphs. Deploying in the wrong order causes failures that are hard to diagnose. The correct order for Brewbase:

```
1. IAM roles (no dependencies)
2. KMS CMK (depends on IAM)
3. VPC, subnets, route tables, IGW, NAT GW (no dependencies)
4. VPC endpoints (depends on VPC)
5. Security groups (depends on VPC)
6. Secrets Manager secrets (depends on KMS)
7. S3 buckets (depends on KMS)
8. RDS parameter group, subnet group, then instance (depends on VPC, SGs, KMS, Secrets)
9. ElastiCache subnet group, then cluster (depends on VPC, SGs)
10. SQS queues + DLQ (no dependencies)
11. DynamoDB table (no dependencies)
12. Lambda function (depends on SQS, DynamoDB, IAM, VPC)
13. SQS event source mapping (depends on Lambda)
14. ECR repositories (no dependencies)
15. ECS cluster, task definitions, service (depends on ECR, IAM, VPC, SGs, RDS, ElastiCache, Secrets, ALB)
16. ALB, target groups, listeners (depends on VPC, SGs, ACM cert)
17. Route 53 record (depends on ALB)
18. CloudWatch alarms and dashboard (depends on all above)
```

### Integration points

The five most common integration failures in a first full deploy:

| Integration | Failure mode | Root cause |
|---|---|---|
| ECS → RDS | `Connection refused` | SG rule missing: app SG → DB SG on port 5432 |
| ECS → Secrets Manager | `AccessDenied` | Task role missing `secretsmanager:GetSecretValue` |
| Lambda → SQS | No invocations | Event source mapping not enabled or Lambda in wrong VPC |
| ALB → ECS | `502 Bad Gateway` | Container health check failing; task not reaching `RUNNING` |
| ECS → ElastiCache | Timeout | Redis SG missing inbound from app SG on port 6379 |

### Full request flow

A customer places an order:
1. HTTPS request → Route 53 → ALB (listener rule: `/api/orders` → orders-api TG)
2. ALB → ECS Fargate orders-api task (port 3000)
3. orders-api validates auth (JWT, public key from Secrets Manager)
4. orders-api writes order to RDS PostgreSQL (`INSERT INTO orders`)
5. orders-api publishes `order.created` message to SQS `brewbase-orders`
6. orders-api returns `HTTP 201` to ALB → customer
7. SQS → Lambda (event source mapping, batch size 1 for FIFO)
8. Lambda writes order to DynamoDB (idempotent: `attribute_not_exists(order_id)`)
9. Lambda updates order status in RDS (`UPDATE orders SET status='confirmed'`)
10. CloudWatch receives metrics from all tiers; X-Ray traces steps 2–9

### Key terms

| Term | Definition |
|---|---|
| Dependency order | The sequence in which resources must be created so each has its dependencies available |
| Integration test | A test that exercises the full request path, not individual components |
| Canary check | A lightweight synthetic request that runs every minute to verify the system is healthy |
| Run-book | A documented step-by-step procedure for a specific operational event (DR failover, incident response) |

## 5. Architecture and working principles

```mermaid
%% C17-D15 — Brewbase full production architecture: all tiers from DNS to data, security, CI/CD, and observability
flowchart TD
    subgraph Internet
        User["End User"]
    end

    subgraph DNS_CDN["DNS and CDN"]
        R53["Route 53\nbrewbase.io\nhealth checks"]
    end

    subgraph Network["ap-south-1 VPC"]
        subgraph Public["Public Subnets"]
            ALB["ALB\nHTTPS:443"]
            NGW["NAT Gateways"]
        end
        subgraph App["Private App Subnets"]
            ECS["ECS Fargate\norders-api\n2-10 tasks"]
            Worker["ECS Fargate\nPython worker"]
        end
        subgraph Data["Private Data Subnets"]
            RDS["RDS PostgreSQL\nMulti-AZ"]
            EC["ElastiCache Valkey"]
            SQS_Q["SQS FIFO\nbrewbase-orders"]
        end
    end

    subgraph Serverless["Serverless"]
        Lambda["Lambda\norder-processor\nDynamoDB write"]
        DDB["DynamoDB\norders table"]
    end

    subgraph Security_Ops["Security and Ops"]
        KMS["KMS CMK"]
        SM["Secrets Manager\nDB creds"]
        SSM["Systems Manager\nSession Manager"]
        CW["CloudWatch\nalarms + dashboard"]
    end

    User --> R53
    R53 --> ALB
    ALB --> ECS
    ECS --> RDS
    ECS --> EC
    ECS --> SQS_Q
    SQS_Q --> Lambda
    Lambda --> DDB
    Lambda --> RDS
    Worker --> SQS_Q
    Worker --> RDS
    ECS --> SM
    KMS --> RDS
    KMS --> SM
    ECS --> CW
    Lambda --> CW
    SSM --> ECS
```

## 6. Real-world engineering examples

**The day a misconfigured security group cost 4 hours**: on a real production launch, the orders-api ECS tasks started successfully but every request returned `502 Bad Gateway`. The ALB health check on `/health` passed, but the actual `/api/orders` POST returned a database connection error. The root cause: the RDS security group allowed inbound from the app SG on port 5432, but the ECS task was using a *different* security group than expected (one created for a previous test). The fix: `describe-network-interfaces` on the ENI attached to the ECS task to find the actual SG, then update the RDS SG rule. Lesson: always verify the actual SG IDs on running resources, not just the ones you intended to use.

**Capstone validation checklist** (use this during your lab):
1. ECS task health check shows `HEALTHY` on all tasks
2. ALB target group shows all targets `healthy`
3. `curl https://brewbase.io/health` returns `{"status":"ok","db":"connected","cache":"connected"}`
4. Send a test order: `curl -X POST https://brewbase.io/api/orders -H "Authorization: Bearer $TOKEN" -d '{"item":"lager","qty":2}'` → `HTTP 201`
5. Check DynamoDB: `aws dynamodb get-item --table-name brewbase-orders --key '{"order_id":{"S":"..."}}'`
6. Check SQS DLQ: `aws sqs get-queue-attributes --queue-url $DLQ_URL --attribute-names ApproximateNumberOfMessages` → 0

## 7. Technical demonstration

```bash
# 1. Validate ECS task health (all tasks should be RUNNING and HEALTHY)
aws ecs describe-services \
  --cluster brewbase-cluster \
  --services orders-api-service \
  --query 'services[0].{Running:runningCount,Desired:desiredCount,Pending:pendingCount}' \
  --profile brewbase-lab

# 2. Check ALB target health
TG_ARN=$(aws elbv2 describe-target-groups \
  --names brewbase-orders-api-tg \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)

aws elbv2 describe-target-health \
  --target-group-arn $TG_ARN \
  --query 'TargetHealthDescriptions[*].{Target:Target.Id,Port:Target.Port,Health:TargetHealth.State}' \
  --profile brewbase-lab

# 3. Send a synthetic test order (integration test)
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --names brewbase-alb \
  --query 'LoadBalancers[0].DNSName' --output text \
  --profile brewbase-lab)

curl -s -o /dev/null -w "%{http_code}" \
  "http://$ALB_DNS/health"
# Expected: 200

# 4. Verify DLQ is empty
DLQ_URL=$(aws sqs get-queue-url \
  --queue-name brewbase-orders-dlq.fifo \
  --query 'QueueUrl' --output text \
  --profile brewbase-lab)

aws sqs get-queue-attributes \
  --queue-url $DLQ_URL \
  --attribute-names ApproximateNumberOfMessages \
  --query 'Attributes.ApproximateNumberOfMessages' \
  --profile brewbase-lab
# Expected: "0"

# 5. Check RDS Multi-AZ status
aws rds describe-db-instances \
  --db-instance-identifier brewbase-pg \
  --query 'DBInstances[0].{MultiAZ:MultiAZ,Status:DBInstanceStatus,AZ:AvailabilityZone,SecondaryAZ:SecondaryAvailabilityZone}' \
  --profile brewbase-lab

# 6. Confirm CloudWatch alarms are all OK
aws cloudwatch describe-alarms \
  --alarm-name-prefix brewbase- \
  --query 'MetricAlarms[*].{Alarm:AlarmName,State:StateValue}' \
  --output table \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB31 — Deploy the complete Brewbase stack](../labs/LAB31_Full_Brewbase_stack/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Starting with application resources before networking**: ECS tasks fail to start if placed subnets do not exist. Create the VPC, subnets, and security groups before creating ECS services or RDS instances.
- **Not waiting for resource availability**: RDS takes 10–20 minutes to become `available` after creation. ECS tasks fail with `ResourceInitializationError` if they start before the RDS endpoint is accepting connections. Add `aws rds wait db-instance-available` before starting ECS services.
- **Forgetting the NAT gateway for private subnet outbound**: ECS Fargate tasks in private subnets need a NAT gateway (or VPC endpoints) to reach ECR, Secrets Manager, CloudWatch, and SSM. A common mistake is creating the NAT gateway but not updating the private route table's default route to point to it.
- **Task role vs task execution role confusion**: the task execution role (assumed by the ECS agent) needs `ecr:GetAuthorizationToken` and `secretsmanager:GetSecretValue` for `secrets.valueFrom`. The task role (assumed by the application) needs `sqs:SendMessage`, `dynamodb:PutItem`, and other application permissions. Getting these backwards causes `AccessDenied` errors that look identical but have different fixes.

## 10. Best practices

- **Use Infrastructure as Code (IaC) for the full stack**: even for a lab, writing the deployment as a CloudFormation template or Terraform configuration ensures reproducibility and documents the dependency graph explicitly. The template's resource `DependsOn` and `Ref` relationships encode the ordering shown in Section 4.
- **Validate each tier before the next**: do not deploy all 18 tiers in one pass. After creating RDS, verify connectivity (`nc -zv <rds-endpoint> 5432`) before creating ECS services. Catching problems early makes debugging much faster.
- **Tag all resources consistently**: apply `Project=brewbase`, `Environment=production`, `CostCenter=engineering` to every resource at creation. This enables Cost Explorer filtering, SSM Fleet Manager filtering, and resource-level audit logs.
- **Enable deletion protection on production resources**: add `--deletion-protection` to RDS and `--termination-protection` to CloudFormation stacks. This prevents accidental `delete-db-instance` during routine operations.

## 11. Knowledge check

1. **What must be created before an ECS Fargate task can pull its image from a private ECR repository in a private subnet?**

<details><summary>Answer</summary>
Three things: (1) the ECS task execution role with `ecr:GetAuthorizationToken` and ECR repository permissions; (2) VPC Interface endpoints for `com.amazonaws.ap-south-1.ecr.api` and `com.amazonaws.ap-south-1.ecr.dkr` (for the Docker pull protocol); (3) a VPC Gateway endpoint for S3 (ECR stores image layers in S3). Without the S3 endpoint, even with the ECR API and DKR endpoints, image pulls fail because the layer download goes to S3 over the public internet (blocked in a private subnet without NAT).
</details>

2. **An ECS task starts but returns `502 Bad Gateway` from the ALB. What are the two most likely causes and how do you distinguish them?**

<details><summary>Answer</summary>
(1) The container's health check is failing — the ALB marks the target as unhealthy and returns 502 instead of routing to it. Check: `aws elbv2 describe-target-health --target-group-arn <arn>`. If state is `unhealthy`, the container health check is the problem. (2) The container is healthy but the application is returning 5xx errors on the actual request. Check: ALB access logs (enabled on S3) or CloudWatch metrics `HTTPCode_Target_5XX_Count`. If the target is `healthy` but you see 5xx in logs, the application code or its dependencies (RDS connection, auth) are the problem.
</details>

3. **In the Brewbase request flow, which step ensures at-least-once delivery of the order to DynamoDB?**

<details><summary>Answer</summary>
Step 7: SQS → Lambda event source mapping with the FIFO queue. SQS guarantees that messages are delivered at least once; with FIFO and `exactly-once processing` enabled, it guarantees exactly-once at the queue level. The Lambda function also uses `ConditionExpression=attribute_not_exists(order_id)` on the DynamoDB write (step 8), so a duplicate invocation from SQS redelivery is a no-op — the second write fails the condition and is silently ignored, achieving idempotency at the application level.
</details>

4. **What is the correct order for deploying Brewbase's security resources, and why does order matter?**

<details><summary>Answer</summary>
Order: (1) KMS CMK first (Secrets Manager and RDS both reference the CMK by ARN; it must exist before they are created); (2) IAM roles second (ECS task definitions reference the task role and task execution role ARNs; they must exist before the task definition is registered); (3) Secrets Manager secrets third (the secret is KMS-encrypted; it references the CMK and is referenced by the ECS task definition via `secrets.valueFrom`; it must exist before the task definition). Order matters because AWS API calls that create a resource with a reference to a non-existent resource fail immediately with `ResourceNotFoundException` or `InvalidParameterException`.
</details>

5. **What would you check if ECS Fargate tasks are `RUNNING` but the application logs show `Connection refused` on port 5432?**

<details><summary>Answer</summary>
Check in this order: (1) RDS security group inbound rules — does it allow TCP 5432 from the ECS task's security group? Use `aws ec2 describe-security-groups --group-ids <rds-sg-id>` and verify the inbound rule references the ECS SG, not a CIDR. (2) The actual SG attached to the running ECS task — use `aws ecs describe-tasks` and inspect `networkInterfaces[0].attachmentId`, then `aws ec2 describe-network-interfaces --network-interface-ids <eni-id>` to get the actual SG IDs. The task may be using a different SG than intended. (3) RDS status — is the instance in `available` state? `aws rds describe-db-instances --query 'DBInstances[0].DBInstanceStatus'`.
</details>

6. **How do you verify that RDS Multi-AZ automatic failover is configured correctly before a real failure occurs?**

<details><summary>Answer</summary>
(1) `aws rds describe-db-instances --query 'DBInstances[0].{MultiAZ:MultiAZ,SecondaryAZ:SecondaryAvailabilityZone}'` — verify `MultiAZ: true` and that `SecondaryAvailabilityZone` is a different AZ than the primary. (2) Review the Route 53 endpoint — the application should use the RDS endpoint DNS name (which automatically resolves to the new primary after failover), not a hardcoded IP. (3) Optional: initiate a reboot with failover (`aws rds reboot-db-instance --db-instance-identifier brewbase-pg --force-failover-db-instance`) in a maintenance window and time the actual failover (~60–120 seconds for RDS Multi-AZ). (4) Confirm the application reconnects after the failover — most connection pools have a reconnect-on-next-use behavior; set `connection_timeout` and `retry_on_failure` in the application's DB config.
</details>

7. **What is the purpose of the `aws rds wait db-instance-available` command in a deployment script?**

<details><summary>Answer</summary>
`aws rds wait db-instance-available` polls the RDS API every 30 seconds until the instance reaches `available` state, then returns. Without it, a deployment script that proceeds immediately after `create-db-instance` will try to start ECS tasks while RDS is still in `creating` state (which can take 10–20 minutes). The ECS task will fail with `Connection refused` because RDS is not accepting connections yet. The `wait` command makes the script declarative: "proceed only when RDS is ready", without requiring a manual sleep timer or a polling loop.
</details>

8. **After the full Brewbase stack is deployed, how do you verify the end-to-end request flow works without deploying actual client code?**

<details><summary>Answer</summary>
Use `curl` to send a synthetic HTTP request to the ALB endpoint: (1) `curl http://$ALB_DNS/health` → verify `{"status":"ok","db":"connected","cache":"connected"}`; (2) `curl -X POST http://$ALB_DNS/api/orders -H "Content-Type: application/json" -d '{"item":"lager","qty":1}'` → verify HTTP 201 and an `order_id` in the response; (3) `aws dynamodb get-item --table-name brewbase-orders --key '{"order_id":{"S":"<id>"}}'` → verify the order was written; (4) `aws sqs get-queue-attributes --queue-url $DLQ_URL --attribute-names ApproximateNumberOfMessages` → verify 0 (no failed messages). These four checks validate the full flow: ALB → ECS → RDS → SQS → Lambda → DynamoDB.
</details>

## 12. Practical assignment

1. Deploy all 18 Brewbase tiers in dependency order using the deployment guide in LAB31
2. Validate each tier at the integration point before proceeding to the next tier
3. Run the end-to-end test: send a test order and verify it reaches DynamoDB
4. Verify HA: confirm RDS Multi-AZ, ECS tasks spread across 3 AZs, ALB health checks green
5. Run the DR runbook from L19: promote the read replica and update Route 53 (simulation only — do not break the live stack)

## 13. Lesson summary

- Deploy in dependency order: IAM → KMS → Network → SGs → Secrets → Data → Compute → ALB → DNS → Observability
- The five most common integration failures are SG rules, task role permissions, missing VPC endpoints, wrong health check paths, and incorrect SG IDs on running tasks
- End-to-end validation: `curl /health` → 200, POST order → 201, DynamoDB item exists, DLQ = 0
- RDS Multi-AZ + ECS multi-AZ placement + ALB health checks = HA; use `wait db-instance-available` before starting compute
- Document every operational procedure as a run-book and rehearse it before an incident

## 14. Further learning

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/)
- [AWS CloudFormation User Guide](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [AWS Fault Injection Simulator](https://docs.aws.amazon.com/fis/latest/userguide/) — for resilience testing

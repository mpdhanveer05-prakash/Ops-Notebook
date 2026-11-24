# L31 Practical Assignment — Solution

**C17-L31 — Capstone: build the full Brewbase stack**

---

## Task 1: Deploy tiers in dependency order

The full deployment script is in LAB31. Key ordering checkpoints:

```bash
# After each major tier, verify before proceeding

# 1. Network check: private subnets have NAT routes
aws ec2 describe-route-tables \
  --filters "Name=tag:Name,Values=brewbase-private-rt-*" \
  --query 'RouteTables[0].Routes[?DestinationCidrBlock==`0.0.0.0/0`].GatewayId' \
  --profile brewbase-lab
# Expected: nat-xxxxxxxx

# 2. RDS ready
aws rds wait db-instance-available \
  --db-instance-identifier brewbase-pg \
  --profile brewbase-lab
echo "RDS is available"

# 3. Secrets Manager secret exists
aws secretsmanager describe-secret \
  --secret-id brewbase/production/db-credentials \
  --query 'Name' --output text \
  --profile brewbase-lab

# 4. ECS service running
aws ecs wait services-stable \
  --cluster brewbase-cluster \
  --services orders-api-service \
  --profile brewbase-lab
echo "ECS service is stable"
```

---

## Task 2: Validate each tier at the integration point

```bash
# Integration check: ECS → RDS
# (Run from inside a Session Manager session on a bastion or via ECS exec)
# aws ecs execute-command --cluster brewbase-cluster \
#   --task <task-id> --container orders-api \
#   --interactive --command "/bin/bash"
# Inside: psql -h $DB_HOST -U brewbase_app -d brewbase_db -c "\l"

# Integration check: ALB → ECS
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --names brewbase-alb \
  --query 'LoadBalancers[0].DNSName' --output text \
  --profile brewbase-lab)

curl -s -o /dev/null -w "HTTP %{http_code}\n" "http://$ALB_DNS/health"
# Expected: HTTP 200

# Integration check: ECS targets are healthy
TG_ARN=$(aws elbv2 describe-target-groups \
  --names brewbase-orders-api-tg \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)

aws elbv2 describe-target-health \
  --target-group-arn $TG_ARN \
  --query 'TargetHealthDescriptions[*].{State:TargetHealth.State}' \
  --profile brewbase-lab
# Expected: all "healthy"
```

---

## Task 3: End-to-end test

```bash
# Send a test order
RESPONSE=$(curl -s -X POST "http://$ALB_DNS/api/orders" \
  -H "Content-Type: application/json" \
  -d '{"item":"lager","qty":1,"customer_id":"test-customer-001"}')

echo "Response: $RESPONSE"
ORDER_ID=$(echo $RESPONSE | python3 -c "import sys,json; print(json.load(sys.stdin)['order_id'])")
echo "Order ID: $ORDER_ID"

# Wait for async processing
sleep 10

# Verify DynamoDB
aws dynamodb get-item \
  --table-name brewbase-orders \
  --key "{\"order_id\":{\"S\":\"$ORDER_ID\"}}" \
  --query 'Item.{OrderId:order_id.S,Status:status.S}' \
  --profile brewbase-lab
# Expected: status = "confirmed"

# Verify DLQ is empty
DLQ_URL=$(aws sqs get-queue-url \
  --queue-name brewbase-orders-dlq.fifo \
  --query QueueUrl --output text \
  --profile brewbase-lab)

aws sqs get-queue-attributes \
  --queue-url $DLQ_URL \
  --attribute-names ApproximateNumberOfMessages \
  --query 'Attributes.ApproximateNumberOfMessages' \
  --profile brewbase-lab
# Expected: "0"
```

---

## Task 4: Verify HA

```bash
# RDS Multi-AZ
aws rds describe-db-instances \
  --db-instance-identifier brewbase-pg \
  --query 'DBInstances[0].{MultiAZ:MultiAZ,Primary:AvailabilityZone,Secondary:SecondaryAvailabilityZone}' \
  --profile brewbase-lab
# Expected: MultiAZ: true, Primary and Secondary are different AZs

# ECS tasks spread across AZs
aws ecs list-tasks --cluster brewbase-cluster --service-name orders-api-service \
  --query 'taskArns' --output text --profile brewbase-lab | \
  xargs -I{} aws ecs describe-tasks --cluster brewbase-cluster --tasks {} \
  --query 'tasks[*].availabilityZone' --profile brewbase-lab
# Expected: tasks in ap-south-1a, ap-south-1b, ap-south-1c

# CloudWatch alarms all OK
aws cloudwatch describe-alarms \
  --alarm-name-prefix brewbase- \
  --query 'MetricAlarms[*].{Alarm:AlarmName,State:StateValue}' \
  --output table \
  --profile brewbase-lab
# Expected: all StateValue = OK
```

---

## Task 5: DR runbook simulation

```bash
# Simulate DR (DO NOT run on live production stack)
# This is a simulation walk-through only

# Step 1: Verify DR region has read replica
aws rds describe-db-instances \
  --region ap-southeast-1 \
  --query 'DBInstances[?ReadReplicaSourceDBInstanceIdentifier!=`null`].{Id:DBInstanceIdentifier,Source:ReadReplicaSourceDBInstanceIdentifier,Status:DBInstanceStatus}' \
  --profile brewbase-lab

# Step 2 (simulation — DO NOT run): Promote read replica
# aws rds promote-read-replica \
#   --db-instance-identifier brewbase-pg-dr \
#   --region ap-southeast-1 --profile brewbase-lab

# Step 3 (simulation): Update Route 53 to DR region
# aws route53 change-resource-record-sets \
#   --hosted-zone-id $ZONE_ID \
#   --change-batch '{"Changes":[{"Action":"UPSERT","ResourceRecordSet":{
#     "Name":"brewbase.io","Type":"A","AliasTarget":{
#       "HostedZoneId":"...","DNSName":"<dr-alb-dns>","EvaluateTargetHealth":true}}}]}'

echo "DR runbook simulation complete (no actual changes made)"
```

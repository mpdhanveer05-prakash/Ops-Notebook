# LAB31 — Deploy the Complete Brewbase Stack

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** RDS Multi-AZ db.t3.micro: ~$0.04/hr × 3hr = $0.12. ECS Fargate (0.5vCPU, 1GB × 2 tasks): ~$0.02/hr × 3hr = $0.06. NAT Gateways (3): ~$0.045/hr × 3hr = $0.14. ElastiCache cache.t3.micro: ~$0.017/hr × 3hr = $0.05. Lambda + SQS: free tier. Total ≈ $0.37–0.50.  
**Estimated time:** ~240 minutes  
**broken_start:** false

## Objective

Deploy the complete Brewbase stack in dependency order, validate each tier at the integration point, run an end-to-end order test, and rehearse the DR runbook.

## Prerequisites

- Completed all previous Brewbase labs (LAB06 VPC, LAB11 RDS, LAB15 ElastiCache, LAB21 ECS, LAB22 SQS/Lambda, LAB25 KMS)
- All prerequisite resources can be re-created using the scripts from their respective labs
- `brewbase-lab` CLI profile configured for `ap-south-1`
- Docker installed (for building the orders-api image)

## Deployment guide

### Phase 1: Foundation (IAM, KMS, Network)

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

# --- IAM Roles ---
# ECS task execution role
aws iam create-role --role-name BrewbaseECSExecutionRole \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ecs-tasks.amazonaws.com"},"Action":"sts:AssumeRole"}]}' \
  --profile brewbase-lab

aws iam attach-role-policy --role-name BrewbaseECSExecutionRole \
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy \
  --profile brewbase-lab

# ECS task role (application permissions)
aws iam create-role --role-name BrewbaseOrdersAPIRole \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ecs-tasks.amazonaws.com"},"Action":"sts:AssumeRole"}]}' \
  --profile brewbase-lab

aws iam attach-role-policy --role-name BrewbaseOrdersAPIRole \
  --policy-arn arn:aws:iam::aws:policy/AmazonSQSFullAccess \
  --profile brewbase-lab

# --- KMS CMK ---
CMK_ARN=$(aws kms create-key \
  --description "Brewbase production CMK" \
  --query 'KeyMetadata.Arn' --output text \
  --profile brewbase-lab)
aws kms create-alias --alias-name alias/brewbase-prod --target-key-id $CMK_ARN --profile brewbase-lab
echo "CMK: $CMK_ARN"

# --- VPC (reuse from LAB06 or create) ---
# Reference: use existing VPC_ID, PRIVATE_SUBNET_IDS, PUBLIC_SUBNET_IDS from LAB06
# If starting fresh, run the LAB06 VPC creation script first
```

### Phase 2: Data tier

```bash
# --- Secrets Manager ---
aws secretsmanager create-secret \
  --name brewbase/production/db-credentials \
  --kms-key-id $CMK_ARN \
  --secret-string '{"username":"brewbase_app","password":"ChangeMe123!","dbname":"brewbase_db"}' \
  --profile brewbase-lab

# --- RDS ---
aws rds create-db-subnet-group \
  --db-subnet-group-name brewbase-db-subnet-group \
  --db-subnet-group-description "Brewbase RDS subnet group" \
  --subnet-ids $PRIVATE_DATA_SUBNET_A $PRIVATE_DATA_SUBNET_B $PRIVATE_DATA_SUBNET_C \
  --profile brewbase-lab

aws rds create-db-instance \
  --db-instance-identifier brewbase-pg \
  --db-instance-class db.t3.micro \
  --engine postgres \
  --engine-version 15.4 \
  --master-username brewbase_app \
  --master-user-password ChangeMe123! \
  --allocated-storage 20 \
  --storage-encrypted \
  --kms-key-id $CMK_ARN \
  --vpc-security-group-ids $DB_SG_ID \
  --db-subnet-group-name brewbase-db-subnet-group \
  --multi-az \
  --no-publicly-accessible \
  --profile brewbase-lab

echo "Waiting for RDS (10-20 minutes)..."
aws rds wait db-instance-available --db-instance-identifier brewbase-pg --profile brewbase-lab
echo "RDS ready"

RDS_ENDPOINT=$(aws rds describe-db-instances \
  --db-instance-identifier brewbase-pg \
  --query 'DBInstances[0].Endpoint.Address' --output text \
  --profile brewbase-lab)
echo "RDS endpoint: $RDS_ENDPOINT"

# --- ElastiCache ---
aws elasticache create-replication-group \
  --replication-group-id brewbase-valkey \
  --description "Brewbase Valkey cluster" \
  --engine valkey \
  --cache-node-type cache.t3.micro \
  --num-cache-clusters 2 \
  --cache-subnet-group-name brewbase-cache-subnet-group \
  --security-group-ids $CACHE_SG_ID \
  --at-rest-encryption-enabled \
  --profile brewbase-lab

# --- SQS + DLQ ---
DLQ_URL=$(aws sqs create-queue \
  --queue-name brewbase-orders-dlq.fifo \
  --attributes FifoQueue=true \
  --query QueueUrl --output text --profile brewbase-lab)
DLQ_ARN=$(aws sqs get-queue-attributes --queue-url $DLQ_URL \
  --attribute-names QueueArn --query 'Attributes.QueueArn' --output text --profile brewbase-lab)

QUEUE_URL=$(aws sqs create-queue \
  --queue-name brewbase-orders.fifo \
  --attributes "{\"FifoQueue\":\"true\",\"ContentBasedDeduplication\":\"true\",\"RedrivePolicy\":\"{\\\"deadLetterTargetArn\\\":\\\"$DLQ_ARN\\\",\\\"maxReceiveCount\\\":\\\"3\\\"}\"}" \
  --query QueueUrl --output text --profile brewbase-lab)

# --- DynamoDB ---
aws dynamodb create-table \
  --table-name brewbase-orders \
  --attribute-definitions AttributeName=order_id,AttributeType=S \
  --key-schema AttributeName=order_id,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --profile brewbase-lab
```

### Phase 3: Compute tier

```bash
# --- ECR + Docker build ---
aws ecr create-repository --repository-name brewbase/orders-api --profile brewbase-lab
aws ecr get-login-password --region ap-south-1 --profile brewbase-lab | \
  docker login --username AWS --password-stdin $ACCOUNT_ID.dkr.ecr.ap-south-1.amazonaws.com

docker build -t brewbase/orders-api:latest ./orders-api
docker tag brewbase/orders-api:latest \
  $ACCOUNT_ID.dkr.ecr.ap-south-1.amazonaws.com/brewbase/orders-api:latest
docker push $ACCOUNT_ID.dkr.ecr.ap-south-1.amazonaws.com/brewbase/orders-api:latest

# --- ECS Cluster + Service ---
aws ecs create-cluster --cluster-name brewbase-cluster \
  --settings name=containerInsights,value=enabled \
  --profile brewbase-lab

# Register task definition (see LAB21 for full task definition JSON)
aws ecs register-task-definition --cli-input-json file://orders-api-taskdef.json \
  --profile brewbase-lab

# --- ALB ---
ALB_ARN=$(aws elbv2 create-load-balancer \
  --name brewbase-alb \
  --subnets $PUBLIC_SUBNET_A $PUBLIC_SUBNET_B $PUBLIC_SUBNET_C \
  --security-groups $ALB_SG_ID \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text \
  --profile brewbase-lab)

TG_ARN=$(aws elbv2 create-target-group \
  --name brewbase-orders-api-tg \
  --protocol HTTP --port 3000 \
  --vpc-id $VPC_ID \
  --target-type ip \
  --health-check-path /health \
  --query 'TargetGroups[0].TargetGroupArn' --output text \
  --profile brewbase-lab)

aws elbv2 create-listener \
  --load-balancer-arn $ALB_ARN \
  --protocol HTTP --port 80 \
  --default-actions Type=forward,TargetGroupArn=$TG_ARN \
  --profile brewbase-lab

# Create ECS service
aws ecs create-service \
  --cluster brewbase-cluster \
  --service-name orders-api-service \
  --task-definition orders-api \
  --desired-count 2 \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[$PRIVATE_APP_SUBNET_A,$PRIVATE_APP_SUBNET_B],securityGroups=[$APP_SG_ID],assignPublicIp=DISABLED}" \
  --load-balancers "targetGroupArn=$TG_ARN,containerName=orders-api,containerPort=3000" \
  --health-check-grace-period-seconds 60 \
  --profile brewbase-lab

echo "Waiting for ECS service to stabilize..."
aws ecs wait services-stable \
  --cluster brewbase-cluster --services orders-api-service \
  --profile brewbase-lab
echo "ECS service stable"
```

### Phase 4: Validation

```bash
# Health check
ALB_DNS=$(aws elbv2 describe-load-balancers --names brewbase-alb \
  --query 'LoadBalancers[0].DNSName' --output text --profile brewbase-lab)
curl -s "http://$ALB_DNS/health"
# Expected: {"status":"ok","db":"connected","cache":"connected"}

# End-to-end test
curl -s -X POST "http://$ALB_DNS/api/orders" \
  -H "Content-Type: application/json" \
  -d '{"item":"lager","qty":1,"customer_id":"test-001"}'
# Expected: HTTP 201 with order_id

echo "Full stack deployed and validated"
```

## Validation

Success criteria:
- All 18 resource tiers deployed successfully
- `curl http://$ALB_DNS/health` returns HTTP 200
- POST to `/api/orders` returns HTTP 201
- DynamoDB item exists for the test order
- DLQ has 0 messages
- All CloudWatch alarms in `OK` or `INSUFFICIENT_DATA` state

## Cleanup (reverse dependency order)

```bash
# 1. Delete ECS service
aws ecs update-service --cluster brewbase-cluster \
  --service orders-api-service --desired-count 0 --profile brewbase-lab
aws ecs delete-service --cluster brewbase-cluster \
  --service orders-api-service --force --profile brewbase-lab

# 2. Delete ALB, TG, listener
aws elbv2 delete-load-balancer --load-balancer-arn $ALB_ARN --profile brewbase-lab
sleep 30
aws elbv2 delete-target-group --target-group-arn $TG_ARN --profile brewbase-lab

# 3. Delete RDS (skip final snapshot for lab)
aws rds delete-db-instance --db-instance-identifier brewbase-pg \
  --skip-final-snapshot --profile brewbase-lab

# 4. Delete SQS, DynamoDB, ElastiCache
aws sqs delete-queue --queue-url $QUEUE_URL --profile brewbase-lab
aws sqs delete-queue --queue-url $DLQ_URL --profile brewbase-lab
aws dynamodb delete-table --table-name brewbase-orders --profile brewbase-lab

# 5. Delete Secrets Manager secret (force without recovery)
aws secretsmanager delete-secret \
  --secret-id brewbase/production/db-credentials \
  --force-delete-without-recovery --profile brewbase-lab

# 6. Schedule KMS key deletion (minimum 7 days)
aws kms schedule-key-deletion --key-id $CMK_ARN \
  --pending-window-in-days 7 --profile brewbase-lab

echo "Cleanup initiated (RDS deletion takes ~5 minutes)"
```

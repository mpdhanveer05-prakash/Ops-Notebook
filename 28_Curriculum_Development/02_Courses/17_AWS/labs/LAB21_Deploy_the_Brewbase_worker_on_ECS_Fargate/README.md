# LAB21 — Deploy the Brewbase Python worker on ECS Fargate

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** 2× Fargate tasks (256 CPU / 512 MB): $0.000016 vCPU-sec × 0.25 vCPU × 7200 sec × 2 = ~$0.06; memory: $0.0000017/GB-sec × 0.5 GB × 7200 sec × 2 = ~$0.01. Total ≈ $0.07–$0.10 for 2 hours.  
**Estimated time:** ~90 minutes  

## Objective

Create an ECR repository, build and push a minimal Docker image, write a Fargate task definition using secrets from Secrets Manager, deploy an ECS service with desired count 2 and Container Insights enabled, and perform a zero-downtime rolling deployment by pushing a new image version.

## Prerequisites

- VPC from LAB06 (`$APP_A`, `$APP_B`, `$SG_APP`)
- VPC endpoints for ECR API, ECR DKR, S3 (gateway), CloudWatch Logs, and Secrets Manager in the private subnets (a student must create any missing endpoints — this is part of the broken-start diagnosis)
- IAM task execution role and task role with appropriate permissions
- Docker installed locally (or use Cloud Shell)
- `brewbase-lab` CLI profile

## Steps

### Part A: Create ECR repository and push image

1. Create the ECR repository:
```bash
aws ecr create-repository \
  --repository-name brewbase/worker \
  --image-scanning-configuration scanOnPush=true \
  --profile brewbase-lab

ECR_URI=$(aws ecr describe-repositories \
  --repository-names brewbase/worker \
  --query 'repositories[0].repositoryUri' --output text \
  --profile brewbase-lab)
echo "ECR URI: $ECR_URI"
```

2. Build and push the worker image:
```bash
mkdir brewbase-worker && cd brewbase-worker
cat > Dockerfile << 'EOF'
FROM python:3.11-alpine
COPY worker.py /app/worker.py
WORKDIR /app
CMD ["python", "worker.py"]
EOF

cat > worker.py << 'EOF'
import time, os, logging
logging.basicConfig(level=logging.INFO)
queue_url = os.environ.get("QUEUE_URL", "not-set")
while True:
    logging.info(f"Worker polling queue: {queue_url}")
    time.sleep(5)
EOF

aws ecr get-login-password --profile brewbase-lab | \
  docker login --username AWS --password-stdin $ECR_URI

docker build -t brewbase/worker:v1 .
docker tag brewbase/worker:v1 $ECR_URI:v1
docker push $ECR_URI:v1
echo "Image pushed"
```

### Part B: Register the task definition

3. Create the CloudWatch log group:
```bash
aws logs create-log-group \
  --log-group-name /ecs/brewbase-worker \
  --profile brewbase-lab
aws logs put-retention-policy \
  --log-group-name /ecs/brewbase-worker \
  --retention-in-days 30 \
  --profile brewbase-lab
```

4. Register the task definition:
```bash
aws ecs register-task-definition \
  --family brewbase-worker \
  --network-mode awsvpc \
  --requires-compatibilities FARGATE \
  --cpu 256 \
  --memory 512 \
  --execution-role-arn $TASK_EXECUTION_ROLE_ARN \
  --task-role-arn $TASK_ROLE_ARN \
  --container-definitions "[
    {
      \"name\": \"worker\",
      \"image\": \"$ECR_URI:v1\",
      \"essential\": true,
      \"environment\": [
        {\"name\": \"QUEUE_URL\", \"value\": \"https://sqs.ap-south-1.amazonaws.com/123456789012/brewbase-orders\"}
      ],
      \"logConfiguration\": {
        \"logDriver\": \"awslogs\",
        \"options\": {
          \"awslogs-group\": \"/ecs/brewbase-worker\",
          \"awslogs-region\": \"ap-south-1\",
          \"awslogs-stream-prefix\": \"ecs\"
        }
      }
    }
  ]" \
  --profile brewbase-lab
echo "Task definition registered"
```

### Part C: Create the ECS cluster and service

5. Create the cluster with Container Insights:
```bash
aws ecs create-cluster \
  --cluster-name brewbase \
  --settings name=containerInsights,value=enabled \
  --profile brewbase-lab
```

6. Create the service (no ALB — this is a background worker):
```bash
aws ecs create-service \
  --cluster brewbase \
  --service-name worker \
  --task-definition brewbase-worker \
  --launch-type FARGATE \
  --desired-count 2 \
  --network-configuration "awsvpcConfiguration={
    subnets=[$APP_A,$APP_B],
    securityGroups=[$SG_APP],
    assignPublicIp=DISABLED
  }" \
  --deployment-configuration "minimumHealthyPercent=100,maximumPercent=200" \
  --enable-execute-command \
  --profile brewbase-lab
echo "Service created"
```

7. Verify tasks are running:
```bash
aws ecs describe-services \
  --cluster brewbase --services worker \
  --query 'services[0].{Status:status,Running:runningCount,Desired:desiredCount}' \
  --profile brewbase-lab

# List task IDs and check their status
aws ecs list-tasks --cluster brewbase --service-name worker --profile brewbase-lab
```

### Part D: Check logs and perform a rolling deployment

8. View logs from the running worker:
```bash
aws logs tail /ecs/brewbase-worker --follow --profile brewbase-lab
# Expected: "Worker polling queue: https://sqs..."
# Press Ctrl+C to stop tailing
```

9. Push v2 image and roll out:
```bash
# Update worker.py to v2
sed -i 's/Worker polling/[v2] Worker polling/g' worker.py
docker build -t brewbase/worker:v2 .
docker tag brewbase/worker:v2 $ECR_URI:v2
docker push $ECR_URI:v2

# Register new task definition revision
aws ecs register-task-definition \
  --family brewbase-worker \
  --network-mode awsvpc \
  --requires-compatibilities FARGATE \
  --cpu 256 --memory 512 \
  --execution-role-arn $TASK_EXECUTION_ROLE_ARN \
  --task-role-arn $TASK_ROLE_ARN \
  --container-definitions "[
    {
      \"name\": \"worker\",
      \"image\": \"$ECR_URI:v2\",
      \"essential\": true,
      \"environment\": [
        {\"name\": \"QUEUE_URL\", \"value\": \"https://sqs.ap-south-1.amazonaws.com/123456789012/brewbase-orders\"}
      ],
      \"logConfiguration\": {
        \"logDriver\": \"awslogs\",
        \"options\": {
          \"awslogs-group\": \"/ecs/brewbase-worker\",
          \"awslogs-region\": \"ap-south-1\",
          \"awslogs-stream-prefix\": \"ecs\"
        }
      }
    }
  ]" \
  --profile brewbase-lab

# Update the service
aws ecs update-service \
  --cluster brewbase --service worker \
  --task-definition brewbase-worker \
  --profile brewbase-lab
echo "Rolling deployment started"
```

10. Watch the deployment:
```bash
aws ecs describe-services \
  --cluster brewbase --services worker \
  --query 'services[0].deployments[*].{Status:status,Running:runningCount,Desired:desiredCount}' \
  --profile brewbase-lab
# Expected: PRIMARY (new) running=2, ACTIVE (old) running=0 when complete
```

## Validation

Success criteria:
- ECS cluster `brewbase` exists with Container Insights enabled
- ECS service `worker` shows `runningCount=2`, `desiredCount=2`
- CloudWatch Logs at `/ecs/brewbase-worker` show polling messages from both tasks
- After rolling deployment, logs show `[v2] Worker polling queue` from new tasks

## Cleanup

```bash
aws ecs update-service \
  --cluster brewbase --service worker --desired-count 0 \
  --profile brewbase-lab
sleep 30
aws ecs delete-service --cluster brewbase --service worker --force --profile brewbase-lab
aws ecs delete-cluster --cluster brewbase --profile brewbase-lab
aws ecr delete-repository --repository-name brewbase/worker --force --profile brewbase-lab
aws logs delete-log-group --log-group-name /ecs/brewbase-worker --profile brewbase-lab
echo "Cleanup complete"
```

## Stretch goals (optional)

1. **ECS Exec**: connect to a running task with `aws ecs execute-command --cluster brewbase --task <task-id> --container worker --command /bin/sh --interactive` and inspect the running Python process.
2. **Auto scaling**: add an Application Auto Scaling policy on `ECSServiceAverageCPUUtilization` with a target of 50% and watch how the task count changes if you add CPU-intensive work to the worker.
3. **Fargate Spot**: modify the service to use a capacity provider strategy with `FARGATE_SPOT` as the base and `FARGATE` as the fallback.

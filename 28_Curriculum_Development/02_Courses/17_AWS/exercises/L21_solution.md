# L21 Practical Assignment — Solution

**C17-L21 — ECS Fargate: containers in production**

---

## Task 1: Build and push an image to ECR

```bash
# Create the ECR repository
aws ecr create-repository \
  --repository-name brewbase/orders-api \
  --image-scanning-configuration scanOnPush=true \
  --profile brewbase-lab

ECR_URI=$(aws ecr describe-repositories \
  --repository-names brewbase/orders-api \
  --query 'repositories[0].repositoryUri' --output text \
  --profile brewbase-lab)

# Authenticate Docker with ECR
aws ecr get-login-password --profile brewbase-lab | \
  docker login --username AWS --password-stdin $ECR_URI

# Build the minimal image
mkdir brewbase-orders-demo && cd brewbase-orders-demo
cat > Dockerfile << 'EOF'
FROM nginx:alpine
COPY index.html /usr/share/nginx/html/index.html
EXPOSE 80
EOF
echo "<h1>Brewbase orders-api v1</h1>" > index.html
docker build -t brewbase/orders-api:v1 .
docker tag brewbase/orders-api:v1 $ECR_URI:v1
docker push $ECR_URI:v1
echo "Image pushed: $ECR_URI:v1"
```

---

## Task 2: Write the task definition

```bash
# Create the CloudWatch log group first
aws logs create-log-group \
  --log-group-name /ecs/brewbase-orders-api \
  --profile brewbase-lab

# Register the task definition
aws ecs register-task-definition \
  --family brewbase-orders-api \
  --network-mode awsvpc \
  --requires-compatibilities FARGATE \
  --cpu 256 \
  --memory 512 \
  --execution-role-arn $TASK_EXECUTION_ROLE_ARN \
  --task-role-arn $TASK_ROLE_ARN \
  --container-definitions "[
    {
      \"name\": \"orders-api\",
      \"image\": \"$ECR_URI:v1\",
      \"portMappings\": [{\"containerPort\": 80, \"protocol\": \"tcp\"}],
      \"essential\": true,
      \"logConfiguration\": {
        \"logDriver\": \"awslogs\",
        \"options\": {
          \"awslogs-group\": \"/ecs/brewbase-orders-api\",
          \"awslogs-region\": \"ap-south-1\",
          \"awslogs-stream-prefix\": \"ecs\"
        }
      }
    }
  ]" \
  --profile brewbase-lab

echo "Task definition registered"
```

---

## Task 3: Create the ECS cluster and service

```bash
# Create the cluster with Container Insights
aws ecs create-cluster \
  --cluster-name brewbase \
  --settings name=containerInsights,value=enabled \
  --profile brewbase-lab

# Create the service (attach to ALB target group)
aws ecs create-service \
  --cluster brewbase \
  --service-name orders-api \
  --task-definition brewbase-orders-api \
  --launch-type FARGATE \
  --desired-count 2 \
  --network-configuration "awsvpcConfiguration={
    subnets=[$APP_A,$APP_B],
    securityGroups=[$SG_TASK],
    assignPublicIp=DISABLED
  }" \
  --load-balancers "targetGroupArn=$TG_ARN,containerName=orders-api,containerPort=80" \
  --deployment-configuration "minimumHealthyPercent=100,maximumPercent=200" \
  --enable-execute-command \
  --profile brewbase-lab

echo "Service created"
```

---

## Task 4: Verify both tasks are healthy

```bash
# Check service status
aws ecs describe-services \
  --cluster brewbase \
  --services orders-api \
  --query 'services[0].{Status:status,Running:runningCount,Desired:desiredCount,Pending:pendingCount}' \
  --profile brewbase-lab

# List task IDs
aws ecs list-tasks \
  --cluster brewbase \
  --service-name orders-api \
  --profile brewbase-lab

# Hit the ALB to verify
curl http://$ALB_DNS/
# Expected: <h1>Brewbase orders-api v1</h1>
```

---

## Task 5: Rolling deployment with updated image

```bash
# Update the index.html and push v2
echo "<h1>Brewbase orders-api v2</h1>" > index.html
docker build -t brewbase/orders-api:v2 .
docker tag brewbase/orders-api:v2 $ECR_URI:v2
docker push $ECR_URI:v2

# Register a new task definition revision
aws ecs register-task-definition \
  --family brewbase-orders-api \
  --network-mode awsvpc \
  --requires-compatibilities FARGATE \
  --cpu 256 --memory 512 \
  --execution-role-arn $TASK_EXECUTION_ROLE_ARN \
  --task-role-arn $TASK_ROLE_ARN \
  --container-definitions "[
    {
      \"name\": \"orders-api\",
      \"image\": \"$ECR_URI:v2\",
      \"portMappings\": [{\"containerPort\": 80, \"protocol\": \"tcp\"}],
      \"essential\": true,
      \"logConfiguration\": {
        \"logDriver\": \"awslogs\",
        \"options\": {
          \"awslogs-group\": \"/ecs/brewbase-orders-api\",
          \"awslogs-region\": \"ap-south-1\",
          \"awslogs-stream-prefix\": \"ecs\"
        }
      }
    }
  ]" \
  --profile brewbase-lab

# Update the service to the new revision (rolling deployment)
aws ecs update-service \
  --cluster brewbase \
  --service orders-api \
  --task-definition brewbase-orders-api \
  --deployment-configuration "minimumHealthyPercent=100,maximumPercent=200" \
  --profile brewbase-lab

echo "Rolling deployment started"

# Watch the deployment progress
aws ecs describe-services \
  --cluster brewbase --services orders-api \
  --query 'services[0].deployments[*].{ID:id,Status:status,Running:runningCount,Desired:desiredCount}' \
  --profile brewbase-lab
# Expected: two deployments shown (PRIMARY = new, ACTIVE = old); when old reaches 0, the deployment is complete

# Verify v2 is live
curl http://$ALB_DNS/
# Expected: <h1>Brewbase orders-api v2</h1>
```

---

## Cleanup

```bash
# Scale to 0 then delete
aws ecs update-service \
  --cluster brewbase --service orders-api --desired-count 0 \
  --profile brewbase-lab
sleep 30
aws ecs delete-service \
  --cluster brewbase --service orders-api --force \
  --profile brewbase-lab
aws ecs delete-cluster --cluster brewbase --profile brewbase-lab
aws ecr delete-repository \
  --repository-name brewbase/orders-api --force \
  --profile brewbase-lab
aws logs delete-log-group \
  --log-group-name /ecs/brewbase-orders-api \
  --profile brewbase-lab
echo "Cleanup complete"
```

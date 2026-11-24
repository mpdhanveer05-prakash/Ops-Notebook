---
id: C17-L21
title: "ECR and ECS on Fargate"
course: C17
module: C17-M5
lesson_number: 21
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 165
---

## 1. Lesson introduction

Amazon ECS (Elastic Container Service) is a fully managed container orchestrator. Fargate is ECS's serverless compute engine — you define CPU and memory, and AWS provisions and manages the underlying infrastructure. You write task definitions and services; AWS handles OS patching, cluster scaling, and node management.

For Brewbase, the Python worker service (asynchronous order processing from RabbitMQ) is deployed on ECS Fargate. The orders-api and inventory-api remain on EC2 ASGs, but the worker's bursty, intermittent load pattern is a natural fit for Fargate's per-task billing.

## 2. Prerequisites

- Completed C17-L06 (VPC with private subnets)
- Completed C17-L07 (EC2 security groups — same SG concepts apply to Fargate tasks)
- Completed C17-L08 (IAM — task roles and task execution roles differ)
- Docker basics (image, container, port mapping, environment variables)

## 3. Learning objectives

- Explain the ECS component hierarchy: cluster → service → task → container
- Write a task definition with Fargate launch type, CPU/memory, port mappings, and environment variables from Secrets Manager
- Create an ECS service with an ALB target group, desired count, and service discovery
- Configure ECS service auto scaling with Application Auto Scaling

## 4. Conceptual explanation

### ECS component hierarchy

**Cluster**: a logical grouping of tasks and services. For Fargate, the cluster is just a namespace — AWS manages the underlying compute. For EC2 launch type, the cluster also manages the EC2 instances.

**Task definition**: a blueprint for a container (or a group of containers that run together as a unit — a pod equivalent). It specifies the Docker image, CPU and memory, port mappings, environment variables, IAM role, and logging configuration. Task definitions are versioned — each revision is immutable.

**Task**: a running instance of a task definition. A one-off task (batch job, migration) runs and exits. A service-managed task is restarted if it exits.

**Service**: ensures a desired number of tasks are always running. If a task crashes, the service starts a replacement. Services can be attached to an ALB target group for load-balanced traffic.

### Two IAM roles for ECS

- **Task execution role** (attached to the ECS agent, not to the container): grants the ECS agent permission to pull images from ECR, write logs to CloudWatch, and read secrets from Secrets Manager or SSM Parameter Store during task startup.
- **Task role** (attached to the container): grants the application running inside the container permission to call AWS APIs (e.g., the Python worker needs to read from SQS and write to DynamoDB).

These are separate roles by design. The task execution role is the ECS infrastructure role; the task role is the application role.

### CPU and memory in Fargate

Fargate CPU and memory are specified in task definition units:

| CPU (vCPU) | Valid memory values |
|---|---|
| 256 (.25 vCPU) | 512 MB – 2 GB |
| 512 (.5 vCPU) | 1 GB – 4 GB |
| 1024 (1 vCPU) | 2 GB – 8 GB |
| 2048 (2 vCPU) | 4 GB – 16 GB |
| 4096 (4 vCPU) | 8 GB – 30 GB |

Fargate bills per vCPU-second and GB-second while a task is running. The Brewbase Python worker uses 256 CPU / 512 MB.

### Secrets Manager integration

Pass secrets to containers without embedding them in environment variables. In the task definition, use `secrets` with `valueFrom` pointing to a Secrets Manager ARN. ECS injects the value as an environment variable at task startup. The task execution role needs `secretsmanager:GetSecretValue` for the specific secret ARN.

```json
"secrets": [
  {
    "name": "DATABASE_URL",
    "valueFrom": "arn:aws:secretsmanager:ap-south-1:123456789012:secret:brewbase/prod/db-url"
  }
]
```

### ECS service auto scaling

ECS services support Application Auto Scaling. The most common policy is target-tracking on `ECSServiceAverageCPUUtilization`. When average CPU across all tasks exceeds the target, Application Auto Scaling increases the desired count. This behaves exactly like ASG target-tracking scaling but operates on ECS task count instead of EC2 instance count.

### Key terms

| Term | Definition |
|---|---|
| Task definition | A versioned blueprint: image, CPU, memory, ports, environment, IAM role |
| Task execution role | IAM role for the ECS agent (pull images, write logs, read secrets) |
| Task role | IAM role for the application running inside the container |
| Fargate | ECS serverless compute — no EC2 instances to manage |
| ENI | Elastic Network Interface — each Fargate task gets its own ENI with a private IP |
| awslogs driver | The CloudWatch Logs logging driver for ECS — logs go to a specified log group |

## 5. Architecture and working principles

```mermaid
%% C17-D12 — ECS Fargate service topology: task definition, service, ALB integration, and ECR image pull for Brewbase
flowchart TD
    ECR["ECR\nbrewbase/orders-api:latest"]
    TaskDef["Task Definition\norders-api\nCPU: 256 Memory: 512\nPort: 3000"]
    ECSService["ECS Service\nDesired: 2 tasks\nFargate launch type"]
    ALB["ALB\nListener :80/:443"]
    TG["Target Group\nbrewbase-orders-fargate\nPort 3000"]
    Task1["Fargate Task 1\nap-south-1a\nENI: private IP"]
    Task2["Fargate Task 2\nap-south-1b\nENI: private IP"]
    CW["CloudWatch\nContainer Insights"]

    ECR -->|"image pull"| TaskDef
    TaskDef --> ECSService
    ECSService --> Task1
    ECSService --> Task2
    ALB --> TG
    TG --> Task1
    TG --> Task2
    ECSService --> CW
```

## 6. Real-world engineering examples

**Zero-downtime deployment**: the Brewbase team builds a new Docker image for the orders-api (`v2.1.3`), pushes it to ECR, and creates a new task definition revision pointing to the new image. They update the ECS service to use the new revision with `--deployment-configuration minimumHealthyPercent=100,maximumPercent=200`. ECS starts 2 new tasks (new revision), waits for them to pass ALB health checks, then deregisters and stops the 2 old tasks. At no point does the desired count drop below 2, so there is zero downtime.

**Fargate worker pool**: the Python worker polls a RabbitMQ queue. When a large order batch arrives (1000 orders), the worker's CPU spikes. ECS service auto scaling (target CPU = 50%) detects the increase and launches 4 more tasks. Each task processes orders in parallel. When the queue drains, tasks scale back in.

## 7. Technical demonstration

```bash
# 1. Create ECR repository
aws ecr create-repository \
  --repository-name brewbase/orders-api \
  --image-scanning-configuration scanOnPush=true \
  --profile brewbase-lab

ECR_URI=$(aws ecr describe-repositories \
  --repository-names brewbase/orders-api \
  --query 'repositories[0].repositoryUri' --output text \
  --profile brewbase-lab)
echo "ECR: $ECR_URI"

# 2. Register the task definition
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
      \"image\": \"$ECR_URI:latest\",
      \"portMappings\": [{\"containerPort\": 3000, \"protocol\": \"tcp\"}],
      \"essential\": true,
      \"secrets\": [
        {\"name\": \"DATABASE_URL\", \"valueFrom\": \"$DB_SECRET_ARN\"}
      ],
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

# 3. Create the ECS cluster
aws ecs create-cluster \
  --cluster-name brewbase \
  --settings name=containerInsights,value=enabled \
  --profile brewbase-lab

# 4. Create the ECS service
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
  --load-balancers "targetGroupArn=$TG_ARN,containerName=orders-api,containerPort=3000" \
  --deployment-configuration "minimumHealthyPercent=100,maximumPercent=200" \
  --profile brewbase-lab

# 5. Watch tasks reach RUNNING state
aws ecs describe-services \
  --cluster brewbase \
  --services orders-api \
  --query 'services[0].{Status:status,Running:runningCount,Desired:desiredCount,Pending:pendingCount}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB21 — Deploy the Brewbase Python worker on ECS Fargate](../labs/LAB21_Deploy_the_Brewbase_worker_on_ECS_Fargate/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Confusing task execution role and task role**: the task execution role is for ECS infrastructure (pulling images, writing logs, reading secrets at startup). The task role is for the application code (calling AWS services at runtime). Using one role for both violates least privilege.
- **Not enabling Container Insights**: ECS does not publish per-container memory and CPU metrics to CloudWatch by default. Enable Container Insights on the cluster (`--settings name=containerInsights,value=enabled`) to get task-level metrics for auto scaling and monitoring.
- **Using `LATEST` as the image tag in production**: the `latest` tag is not immutable. If the image is overwritten with a broken version, the next task launch pulls the broken image. Use specific version tags (e.g., `v2.1.3` or the Git commit SHA) in production task definitions.
- **Forgetting to allow ECR VPC endpoint traffic**: in a private subnet without NAT, Fargate tasks need VPC endpoints for ECR, S3 (for ECR layer storage), CloudWatch Logs, and Secrets Manager. Missing a VPC endpoint causes tasks to fail at startup with "CannotPullContainerError."

## 10. Best practices

- **Use task definition revisions for all changes**: never update a task definition in place; create a new revision. This gives you a full history of what was deployed and the ability to roll back to a previous revision by updating the service.
- **Set resource limits for each container**: specify both CPU and memory limits in the container definition. Without limits, a runaway container can exhaust the task's total CPU and memory, starving other containers in the same task.
- **Use Fargate Spot for fault-tolerant workloads**: Fargate Spot runs tasks on spare capacity at up to 70% discount. It is appropriate for the Brewbase Python worker (the queue buffers work, so a spot interruption just delays processing) but not for the orders-api (customers are waiting for the HTTP response).
- **Enable execute command for debugging**: add `--enable-execute-command` to the service to allow `aws ecs execute-command` (ECS Exec) to open an interactive shell in a running container. This replaces SSH for Fargate debugging.

## 11. Knowledge check

1. **What is the difference between the ECS task execution role and the ECS task role?**

<details><summary>Answer</summary>
The task execution role is used by the ECS agent (the infrastructure layer) to pull images from ECR, write logs to CloudWatch, and read secrets from Secrets Manager during task startup. The task role is used by the application code running inside the container to call AWS APIs at runtime (e.g., the Python worker's task role needs SQS read permission and DynamoDB write permission). Separating them follows least privilege: the application never has ECR pull permission, and the ECS agent never has application-level data access.
</details>

2. **What is the `awsvpc` network mode, and why is it required for Fargate?**

<details><summary>Answer</summary>
In `awsvpc` mode, each ECS task gets its own elastic network interface (ENI) with a private IP address within the VPC. This means ECS tasks are first-class VPC citizens: security groups apply directly to the task's ENI, the task has a resolvable private IP, and VPC flow logs capture task-level traffic. Fargate requires `awsvpc` because Fargate has no host EC2 instance for the task to share network resources with — each task needs its own ENI.
</details>

3. **Why should you avoid using `latest` as the Docker image tag in production?**

<details><summary>Answer</summary>
The `latest` tag is not immutable. If a developer pushes a broken image with the `latest` tag, the next ECS task launch (or task replacement on a crash) pulls the broken image. You have no way to know exactly which image version is running. Use specific version tags (Git commit SHA, semantic version, or build number) so the task definition revision unambiguously identifies the running code. This also enables rollback: update the service to the previous task definition revision to restore the previous Docker image.
</details>

4. **What VPC endpoints must be present for a Fargate task in a private subnet (no NAT) to start successfully?**

<details><summary>Answer</summary>
Fargate needs to reach: (1) ECR API (`com.amazonaws.ap-south-1.ecr.api`) to authenticate image pull; (2) ECR DKR (`com.amazonaws.ap-south-1.ecr.dkr`) for the actual image layer download via HTTPS; (3) S3 Gateway endpoint (images are stored in S3 — the ECR DKR endpoint pulls layers from S3); (4) CloudWatch Logs (`com.amazonaws.ap-south-1.logs`) to write container logs; (5) Secrets Manager (`com.amazonaws.ap-south-1.secretsmanager`) if the task definition uses secrets. Missing any of these causes "CannotPullContainerError" or the task failing at start.
</details>

5. **What does `minimumHealthyPercent=100, maximumPercent=200` mean for a service deployment?**

<details><summary>Answer</summary>
During a deployment, the service runs between 100% and 200% of the desired count. For a desired count of 2: ECS launches 2 new tasks (total = 4, which is 200%), waits for them to pass health checks, then terminates the 2 old tasks (total returns to 2, which is 100%). At no point does the running count drop below 2 (100% minimum). This is a blue/green-style rolling deployment with zero downtime. With `minimumHealthyPercent=50, maximumPercent=100`, ECS would instead terminate 1 old task before launching 1 new task (capacity stays at 2 but drops to 1 during the swap).
</details>

6. **What is Container Insights, and what metrics does it add?**

<details><summary>Answer</summary>
Container Insights is an optional ECS cluster feature (enabled with `--settings name=containerInsights,value=enabled`) that publishes per-task CPU utilisation, memory utilisation, network I/O, and storage I/O metrics to CloudWatch at the task and container level. Without Container Insights, ECS only publishes `CPUUtilization` and `MemoryUtilization` at the service level as aggregates. Container Insights is required for per-task-level metrics and for ECS auto scaling policies based on memory utilisation.
</details>

7. **When would you choose Fargate Spot over standard Fargate?**

<details><summary>Answer</summary>
Fargate Spot is appropriate for fault-tolerant, interruptible workloads. A Fargate Spot task can be interrupted (terminated) with a 2-minute warning when AWS needs the capacity back. Suitable workloads: batch jobs (the job can be retried), queue-based workers (the queue buffers unprocessed messages until a new task starts), and scheduled data processing. Not suitable: front-facing services with users waiting for HTTP responses (a spot interruption mid-request causes a 502 error), or any workload that holds state in memory that cannot be recovered.
</details>

8. **What command opens an interactive shell in a running Fargate container for debugging?**

<details><summary>Answer</summary>
`aws ecs execute-command --cluster brewbase --task <task-id> --container orders-api --command /bin/bash --interactive`. This requires the service to have been created or updated with `--enable-execute-command`, the task role to have `ssmmessages:CreateControlChannel`, `ssmmessages:CreateDataChannel`, `ssmmessages:OpenControlChannel`, and `ssmmessages:OpenDataChannel` permissions, and the SSM Messages VPC endpoint to be present in the VPC.
</details>

## 12. Practical assignment

1. Build and push a minimal Docker image (e.g., `nginx` with a custom `index.html` displaying "Brewbase orders-api v1") to an ECR repository
2. Write a task definition with Fargate launch type, 256 CPU, 512 MB memory, and the ECR image
3. Create an ECS cluster with Container Insights enabled and deploy a service with desired count 2
4. Attach the service to the ALB target group and verify both tasks are healthy
5. Update the task definition to change the `index.html` content and perform a rolling deployment

## 13. Lesson summary

- ECS Fargate runs containers without managing EC2 instances; the cluster is a logical namespace only
- Task execution role = ECS infrastructure; task role = application runtime — keep them separate
- Task definitions are versioned and immutable; create a new revision for every change
- `minimumHealthyPercent=100, maximumPercent=200` delivers zero-downtime rolling deployments
- In private subnets without NAT, Fargate requires VPC endpoints for ECR, S3, CloudWatch Logs, and Secrets Manager

## 14. Further learning

- [Amazon ECS Developer Guide](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/)
- [AWS Fargate](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/AWS_Fargate.html)
- [ECS task execution IAM role](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task_execution_IAM_role.html)
- [ECS Exec for debugging](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ecs-exec.html)
- [Container Insights](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/cloudwatch-container-insights.html)

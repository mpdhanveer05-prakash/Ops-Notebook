# L21 Knowledge Check — Answers

**C17-L21 — ECS Fargate: containers in production**

---

**Q1. What is the difference between the ECS task execution role and the ECS task role?**

The task execution role is used by the ECS agent to pull images from ECR, write logs to CloudWatch, and read secrets during task startup. The task role is used by the application code running inside the container to call AWS APIs at runtime (e.g., the Python worker's task role needs SQS read and DynamoDB write). Separating them follows least privilege.

---

**Q2. What is the `awsvpc` network mode, and why is it required for Fargate?**

In `awsvpc` mode, each ECS task gets its own ENI with a private IP within the VPC. Security groups apply directly to the task's ENI. Fargate requires `awsvpc` because Fargate has no host EC2 instance for the task to share network resources with — each task needs its own ENI.

---

**Q3. Why should you avoid using `latest` as the Docker image tag in production?**

The `latest` tag is not immutable. If a developer pushes a broken image with the `latest` tag, the next ECS task launch pulls the broken image. Use specific version tags (Git commit SHA, semantic version, or build number) so the task definition revision unambiguously identifies the running code and enables rollback.

---

**Q4. What VPC endpoints must be present for a Fargate task in a private subnet (no NAT) to start successfully?**

Fargate needs: (1) ECR API endpoint; (2) ECR DKR endpoint; (3) S3 Gateway endpoint (image layers are stored in S3); (4) CloudWatch Logs endpoint; (5) Secrets Manager endpoint (if using secrets). Missing any of these causes "CannotPullContainerError" or the task failing at start.

---

**Q5. What does `minimumHealthyPercent=100, maximumPercent=200` mean for a service deployment?**

For a desired count of 2: ECS launches 2 new tasks (total = 4 = 200%), waits for them to pass health checks, then terminates the 2 old tasks (total returns to 2 = 100%). At no point does the running count drop below 2. This is a rolling deployment with zero downtime.

---

**Q6. What is Container Insights, and what metrics does it add?**

Container Insights publishes per-task CPU, memory, network I/O, and storage I/O metrics to CloudWatch. Without Container Insights, ECS only publishes aggregated service-level metrics. Container Insights is required for per-task-level metrics and ECS auto scaling based on memory utilisation.

---

**Q7. When would you choose Fargate Spot over standard Fargate?**

Fargate Spot is appropriate for fault-tolerant, interruptible workloads: batch jobs, queue-based workers, and scheduled data processing. Not suitable for front-facing services with users waiting for HTTP responses or workloads holding state in memory that cannot be recovered.

---

**Q8. What command opens an interactive shell in a running Fargate container?**

`aws ecs execute-command --cluster brewbase --task <task-id> --container orders-api --command /bin/bash --interactive`. Requires `--enable-execute-command` on the service, appropriate SSM task role permissions, and the SSM Messages VPC endpoint.

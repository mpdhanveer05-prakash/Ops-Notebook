# L21 Knowledge Check — Hints

**C17-L21 — ECS Fargate: containers in production**

---

**Q1.** One role is for the ECS infrastructure layer (the agent that runs before your code starts). The other is for your application code after it is running. Think: who needs to pull the Docker image — the agent or the app?

**Q2.** `awsvpc` gives each task its own private IP. How does that differ from `bridge` mode where containers share the host's IP? Fargate has no host — so it must give each task its own network interface.

**Q3.** `latest` is a tag, not a version. What happens when you push a new image with the same tag? Can you tell which code is running just by seeing `latest`?

**Q4.** Fargate tasks in a private subnet need to reach several AWS services to boot: ECR (image), S3 (ECR layers are stored here), CloudWatch Logs (logging), and optionally Secrets Manager. Without NAT or VPC endpoints, the task cannot reach any of these.

**Q5.** `minimumHealthyPercent=100` means the total running count never falls below 100% of desired. `maximumPercent=200` means the total can go up to 200% (double) temporarily. For desired=2, what happens during the deployment?

**Q6.** ECS publishes basic service-level metrics by default. Container Insights adds the per-task breakdown. What does "per-task" let you do that "per-service aggregate" does not?

**Q7.** A Fargate Spot task can be terminated with 2 minutes notice. Which Brewbase services can tolerate a 2-minute termination notice? Which cannot?

**Q8.** ECS Exec opens a shell using SSM Session Manager under the hood. The task needs SSM messages permissions and the SSM Messages VPC endpoint. What flag must be on the service for ECS Exec to work?

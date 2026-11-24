# L31 Knowledge Check — Hints

**C17-L31 — Capstone: build the full Brewbase stack**

---

**Q1.** ECR uses two separate endpoints: one for the ECR API (authentication, image manifest) and one for the Docker pull protocol (layer downloads). Docker layers are actually stored in S3. What endpoint does the Docker pull use to download layers in a private subnet?

**Q2.** The ALB health check path (`/health`) may succeed while the actual business endpoint (`/api/orders`) fails. These are two different things. What AWS tool shows you the target's health state, and what shows you the response code for a specific request?

**Q3.** SQS guarantees at-least-once delivery — a message may be delivered more than once if the Lambda fails and visibility timeout expires. What application-level technique ensures that processing a duplicate message is harmless?

**Q4.** Think about which resources are referenced by which: RDS needs a KMS key to encrypt storage. The ECS task definition references a Secrets Manager secret via `secrets.valueFrom`. Secrets Manager needs a KMS key. IAM roles must exist before the resources that assume them. What is the correct creation order?

**Q5.** `Connection refused` means the network path is blocked or the server isn't listening. The ECS task has a security group, and the RDS instance has a security group. What two things could make the connection fail even if the application configuration is correct?

**Q6.** Testing Multi-AZ before a failure means verifying that the standby exists and that the application will reconnect after failover. Where does the application get the RDS endpoint — a DNS name or an IP address? Why does that matter?

**Q7.** `create-db-instance` is asynchronous — it returns immediately while RDS provisions in the background. A subsequent `run-instances` for ECS doesn't wait for RDS. What AWS CLI mechanism can pause a script until RDS is ready?

**Q8.** End-to-end means exercising every hop: ALB → ECS → RDS → SQS → Lambda → DynamoDB. What single synthetic action (not needing any application code) would trigger all of these hops, and how do you verify the downstream hops completed?

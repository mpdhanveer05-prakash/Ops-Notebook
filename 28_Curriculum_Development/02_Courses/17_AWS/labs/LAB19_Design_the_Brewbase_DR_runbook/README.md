# LAB19 — Design the Brewbase DR runbook

**Course:** C17 AWS Cloud Engineering  
**Tier:** browser-based  
**Estimated cost:** Free (console exploration and documentation exercise; no resources created)  
**Estimated time:** ~90 minutes  

## Objective

Explore Route 53 health checks and DNS failover routing in the AWS console, calculate RTO and RPO for each Brewbase component, and produce a written DR runbook for the pilot-light strategy.

## Prerequisites

- AWS account with read-only access to Route 53, RDS, and Auto Scaling
- Completed LAB10 (Route 53) and LAB18 (RDS)

## Part A: Explore Route 53 health checks

1. Open the [Route 53 console](https://console.aws.amazon.com/route53/)
2. Navigate to **Health checks** in the left sidebar
3. Click **Create health check**:
   - Name: `brewbase-primary-alb`
   - What to monitor: **Endpoint**
   - Protocol: **HTTP** (we don't have a real HTTPS endpoint)
   - IP address: (leave blank for now)
   - Domain name: `example.com` (for exploration purposes)
   - Path: `/health`
   - Request interval: **10 seconds** (Fast)
   - Failure threshold: **3**
4. Note the console warning about the Fast health check pricing ($1/month vs $0.50/month for Standard). Do **not** create the health check — click **Cancel**.

**Question A1**: If you set `RequestInterval=10` and `FailureThreshold=3`, and your DNS TTL is 60 seconds, what is the total time before all clients have failed over to the secondary endpoint?

**Answer A1**: 30 seconds (health check detection) + 60 seconds (TTL drain) = **90 seconds total**.

---

5. Navigate to **Hosted zones** and select any existing hosted zone (or note the structure if none exist)
6. Click **Create record** (if you have a hosted zone, otherwise follow along):
   - Record type: **A**
   - Routing policy: **Failover**
   - Failover record type: **Primary**
   - Health check: (the one you would create above)
   - TTL: **60**

**Question A2**: Why should you set the DNS TTL to 60 seconds for a failover record, rather than the default 300 seconds?

**Answer A2**: A higher TTL means clients cache the DNS answer longer. If the DNS record fails over but clients still have the old (primary) address cached, they continue sending requests to the failed primary for up to TTL seconds. A 300-second TTL means up to 300 seconds of additional downtime after Route 53 detects the failure.

---

## Part B: Understand RDS read replica promotion

1. Open the [RDS console](https://console.aws.amazon.com/rds/)
2. Navigate to **Databases** and find any existing Multi-AZ instance (or the `brewbase-pg` instance from LAB18)
3. Note the **Availability zone** (primary) and **Secondary zone** (standby for Multi-AZ)
4. Click **Actions** → observe the **Create read replica** option

**Question B1**: Can you create a read replica in a different AWS region from an RDS PostgreSQL instance? What are the two things you must enable first?

**Answer B1**: Yes. You must enable: (1) **automated backups** (`--backup-retention-period >= 1`) and (2) for cross-region replication using certain features, the source instance must have **enhanced monitoring** or the VPC must allow cross-region networking. The main requirement is that automated backups are enabled on the source instance.

**Question B2**: After promoting a read replica, can it replicate back to the original primary (once the original region recovers)?

**Answer B2**: No. Promotion breaks the replication link. The promoted replica becomes a standalone instance with no knowledge of the original primary. To re-establish replication for failback, you would need to set up a new read replica from the (recovered) original primary, which requires allowing the original primary's data to catch up. In practice, failback is a manual process of migrating data or establishing a new replication relationship.

---

## Part C: Calculate RTO and RPO

Using the Brewbase pilot-light architecture (Section 4 of the L19 lesson), complete the following table:

| Step | Duration | Notes |
|---|---|---|
| Confirm disaster | _____ min | How long to verify the region is truly down? |
| Promote RDS read replica | _____ min | `aws rds wait db-instance-available` |
| Update Secrets Manager endpoint | _____ min | One API call |
| Scale ASG from 0 to 2 | _____ min | EC2 instance launch + ELB health check |
| Smoke test via DR ALB | _____ min | `curl https://brewbase-alb-dr.../health` |
| **Total (sequential)** | _____ min | Sum of above |

**Expected answers**: 5 + 2 + 1 + 5 + 2 = 15 minutes (within the 30-minute RTO target).

**RPO calculation**: The RDS read replica's `ReplicaLag` metric (visible in CloudWatch) represents the worst-case RPO. If `ReplicaLag` peaks at 45 seconds during the highest write load, the RPO is 45 seconds. If it reaches 2 minutes under exceptional load, the RPO is 2 minutes. The Brewbase target RPO is 15 minutes, so as long as the replica lag never exceeds 15 minutes, the target is met.

---

## Part D: Write your DR runbook

Using the solution from L19 Practical Assignment as a reference, write your own version of the Brewbase pilot-light DR runbook. Include:

1. **Trigger criteria**: what must be true before you activate DR (do not activate for a single-AZ failure)
2. **Escalation path**: who to notify and in what order
3. **Step-by-step procedure**: numbered steps with the exact CLI command for each automation step
4. **Verification checks**: how to confirm that each step succeeded
5. **Failback plan**: how to return to ap-south-1 once it recovers

Your runbook should take approximately 2–3 pages of documentation.

---

## Stretch goals (optional)

1. **Automation document**: write a skeleton SSM Automation document (YAML) with steps that mirror the runbook. Use `aws:executeAwsApi` action type for each API call.
2. **Cost comparison**: calculate the monthly cost of the pilot-light DR region vs. upgrading to warm standby (1 `t3.small` always on + `db.t3.micro` read replica always on). Use the AWS Pricing Calculator.
3. **Aurora Global Database**: research Aurora Global Database and explain in 3 sentences how it would change the Brewbase DR strategy. What would the new RPO and RTO be?

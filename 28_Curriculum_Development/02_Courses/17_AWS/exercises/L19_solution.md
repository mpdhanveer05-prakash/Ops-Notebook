# L19 Practical Assignment — Solution

**C17-L19 — HA and DR design patterns**

---

## Task 1: Draw the full Brewbase HA + DR architecture

The architecture spans two regions:

**ap-south-1 (Mumbai — Production)**
- Route 53 → CloudFront + WAF → ALB (internet-facing, public subnets a+b)
- ALB → ASG instances in private subnets (1a and 1b)
- ASG instances → Valkey Primary (1a) with Valkey Replica (1b)
- ASG instances → RDS Primary (1a) with RDS Standby / Multi-AZ (1b)
- RDS Primary → async replication → ap-southeast-1 RDS Read Replica
- S3 assets → CRR → ap-southeast-1 S3 replica

**ap-southeast-1 (Singapore — Pilot Light)**
- Route 53 secondary failover record → ALB (internet-facing, standing by)
- ALB → ASG (0 instances — scales to 2 on failover)
- RDS Read Replica (promotes to primary on failover)
- S3 CRR replica (read-only, always current)
- Secrets Manager replica (always current)

---

## Task 2: RTO and RPO per component

| Component | RTO | RPO | Notes |
|---|---|---|---|
| ALB (HA) | < 1 min | N/A (stateless) | Multi-AZ; Route 53 health check for DR |
| RDS (HA) | ~60 sec | 0 (synchronous standby) | Multi-AZ failover within region |
| RDS (DR) | ~3 min (promote) | 15 sec–2 min (replica lag) | Cross-region read replica |
| ASG (HA) | ~3 min (instance launch) | N/A (stateless) | Replaces failed instance automatically |
| ASG (DR) | ~5 min (scale from 0) | N/A (stateless) | Zero capacity in DR; scale on failover |
| S3 | N/A (always available) | 15 min (CRR lag) | CRR replicas are readable immediately |
| Valkey / ElastiCache | ~1 min (replica promotion) | Seconds (async) | In-region HA only; DR region has no cache |
| Secrets Manager | N/A (replicated) | 0 (synchronous replica) | Replicated to DR region |
| Route 53 | 90 sec total | N/A (config not data) | 30 sec detection + 60 sec TTL |

---

## Task 3: 10-step DR runbook (pilot light → active)

1. **Confirm disaster**: verify that ap-south-1 is confirmed unavailable (not just an AZ failure); check AWS Service Health Dashboard and CloudWatch alarms for the region.
2. **Notify stakeholders**: alert the incident commander and the on-call team. Begin incident log.
3. **Promote the RDS read replica** in ap-southeast-1:
   ```bash
   aws rds promote-read-replica \
     --db-instance-identifier brewbase-pg-replica-dr \
     --region ap-southeast-1 --profile brewbase-dr
   aws rds wait db-instance-available \
     --db-instance-identifier brewbase-pg-replica-dr \
     --region ap-southeast-1 --profile brewbase-dr
   ```
4. **Get the promoted RDS endpoint** and update Secrets Manager in ap-southeast-1:
   ```bash
   NEW_ENDPOINT=$(aws rds describe-db-instances \
     --db-instance-identifier brewbase-pg-replica-dr \
     --region ap-southeast-1 --profile brewbase-dr \
     --query 'DBInstances[0].Endpoint.Address' --output text)
   aws secretsmanager update-secret \
     --secret-id brewbase/prod/db-url \
     --secret-string "{\"host\":\"$NEW_ENDPOINT\",\"port\":5432,\"dbname\":\"brewbase\"}" \
     --region ap-southeast-1 --profile brewbase-dr
   ```
5. **Scale the DR ASG** from 0 to 2:
   ```bash
   aws autoscaling update-auto-scaling-group \
     --auto-scaling-group-name brewbase-asg-dr \
     --min-size 2 --desired-capacity 2 \
     --region ap-southeast-1 --profile brewbase-dr
   ```
6. **Wait for instances to pass ALB health checks** (monitor `healthy_host_count` on the DR target group for 2 minutes).
7. **Verify application health** by hitting the DR ALB endpoint (`https://brewbase-alb-dr.ap-southeast-1.elb.amazonaws.com/health`) and running a smoke test.
8. **Route 53 automatic failover**: if the primary health check has been failing for 30 seconds, Route 53 has already updated DNS to the DR ALB. Confirm with:
   ```bash
   dig brewbase.io
   # Expected: should resolve to the DR ALB's IPs
   ```
9. **Monitor the DR environment**: watch CloudWatch metrics in ap-southeast-1 for elevated CPU (from handling all traffic at reduced capacity), and scale the ASG further if needed.
10. **Document the incident**: record the time of each step, what worked, and what did not. Update the runbook.

---

## Task 4: Total estimated RTO

| Step | Duration |
|---|---|
| Confirm disaster + notify | 5 min |
| Promote RDS read replica | 2 min |
| Update Secrets Manager | 1 min |
| Scale ASG (command) | 30 sec |
| Wait for instances to reach InService | 3–5 min |
| ALB health check propagation | 1 min |
| Smoke test + verification | 2 min |
| Route 53 DNS failover (runs in parallel) | 90 sec |
| **Total (steps run in sequence)** | **~15–17 min** |

The total estimated RTO is **~17 minutes**, within the Brewbase 30-minute target.

---

## Task 5: Two improvements to reduce RTO below 15 minutes

**Improvement 1: SSM Automation document for steps 3–7**

Automate steps 3–7 in a single SSM Automation document triggered by a CloudWatch alarm (e.g., `brewbase-primary-alb-health-check-failed` alarm evaluating the Route 53 health check). The automation eliminates the human reaction time (5 minutes to confirm + notify + start executing) and runs the steps concurrently where possible. Estimated new RTO: 8–10 minutes.

**Improvement 2: Pre-warm the DR ASG to 1 instance instead of 0**

Running 1 instance in the DR ASG at all times (minimum size = 1) means the ALB health check is already passing before failover. When the disaster occurs, the ASG scales from 1 to 2 (instead of 0 to 2), and the first instance is already handling traffic immediately. The 3–5 minute wait for the first instance is eliminated. The cost of 1 `t3.small` instance running 24/7 is approximately $12/month. Estimated new RTO: 10–12 minutes.

Combined, both improvements would bring the RTO to approximately 8–10 minutes.

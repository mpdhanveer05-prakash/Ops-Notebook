---
id: C17-L19
title: "Designing Brewbase for availability and disaster recovery on AWS"
course: C17
module: C17-M4
lesson_number: 19
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

High Availability (HA) and Disaster Recovery (DR) are related but distinct concerns. HA minimises downtime from component failures within a single region (AZ failure, instance failure, database failover). DR minimises downtime and data loss from a full regional failure (the entire AWS region becomes unavailable).

For Brewbase, HA is built into every component (Multi-AZ RDS, ALB across two AZs, ASG with cross-AZ distribution). DR is a pilot-light strategy in ap-southeast-1 (Singapore): a dormant environment that can be activated within 30 minutes of a Mumbai (ap-south-1) region failure.

This lesson covers the four DR strategies, RTO/RPO targets, Route 53 health-check-based DNS failover, and the tradeoffs between cost and recovery speed.

## 2. Prerequisites

- Completed C17-L10 (Route 53 for DNS failover)
- Completed C17-L16 (ALB as the failover endpoint)
- Completed C17-L18 (RDS read replica for DR promotion)

## 3. Learning objectives

- Define RTO, RPO, and explain how they drive architecture decisions
- Compare the four AWS DR strategies: backup/restore, pilot light, warm standby, multi-site active/active
- Design the Brewbase pilot-light DR strategy with Route 53 health-check failover
- Identify which services require manual intervention and which fail over automatically in a regional disaster

## 4. Conceptual explanation

### RTO and RPO

**RTO (Recovery Time Objective)**: the maximum acceptable downtime from the moment of failure to full service restoration. If a failure happens at 02:00 UTC and the RTO is 1 hour, service must be fully restored by 03:00 UTC.

**RPO (Recovery Point Objective)**: the maximum acceptable data loss, expressed as a time window. If the RPO is 1 hour, the system can tolerate losing up to 1 hour of transactions — the most recent 1 hour of data may not be recoverable.

Shorter RTO and RPO cost more: they require more pre-provisioned resources, faster replication, and more automated failover logic.

**Brewbase targets**: RTO = 30 minutes, RPO = 15 minutes (pilot light in ap-southeast-1 with 15-minute RDS replication lag accepted).

### Four AWS DR strategies

| Strategy | RTO | RPO | Pre-provisioned | Cost |
|---|---|---|---|---|
| Backup & Restore | Hours–Days | Hours | No | Lowest |
| Pilot Light | 10–30 min | Minutes | Minimal (data only) | Low |
| Warm Standby | Minutes | Seconds–minutes | Partial (reduced capacity) | Medium |
| Multi-site Active/Active | Near-zero | Near-zero | Full | Highest |

**Backup & Restore**: take snapshots to another region. On disaster, restore from snapshot. Cheap but slow (restoring an RDS snapshot of 500 GB takes 30+ minutes; then applications must be deployed).

**Pilot Light**: the most critical component (data) is always running and replicated in the DR region. Compute (EC2 ASG) is at zero capacity and scales up only during failover. Applications may need to be deployed or container images must already be in ECR.

**Warm Standby**: a fully functional but reduced-capacity version of production runs in the DR region (e.g., 1 instance instead of 4, smaller RDS instance). Can handle some production traffic immediately; scale up during failover.

**Multi-site Active/Active**: full production capacity runs in both regions simultaneously. Traffic is load-balanced across regions. No failover needed — the remaining region absorbs the load. Required for near-zero RTO and RPO.

### Route 53 health-check-based failover

Route 53 health checks monitor endpoints (HTTP, HTTPS, TCP) at configurable intervals (10 or 30 seconds). When the primary endpoint fails, Route 53 updates DNS to the DR endpoint, completing the failover within the DNS TTL (typically 60 seconds).

**Brewbase failover DNS**:
- Primary record: `brewbase.io` A alias → `brewbase-alb.ap-south-1.elb.amazonaws.com` with Route 53 health check on `GET /health`
- Secondary record (failover): `brewbase.io` A alias → `brewbase-alb-dr.ap-southeast-1.elb.amazonaws.com`
- DNS TTL: 60 seconds
- Health check interval: 10 seconds, threshold: 3 failures (30 seconds to failover)
- After 30 seconds of health check failures + 60 seconds TTL = ~90 seconds for new DNS to propagate to clients

### Brewbase pilot-light components

| Component | Production (ap-south-1) | Pilot light (ap-southeast-1) | Failover action |
|---|---|---|---|
| ASG / EC2 | 2–4 instances | 0 instances | Scale ASG to 2 |
| ALB | Internet-facing, 2 AZs | Internet-facing, 2 AZs | Already running |
| RDS | Primary (Multi-AZ) | Read replica | Promote to standalone |
| S3 assets | Source bucket | CRR replica (read-only) | No action (readable) |
| ECR | ap-south-1 | ap-southeast-1 (replicated) | No action |
| CloudFront | Primary origin = ap-south-1 ALB | Failover origin = ap-southeast-1 ALB | Update distribution |
| Secrets Manager | ap-south-1 | Replicated to ap-southeast-1 | No action |
| Route 53 | Primary record + health check | Secondary (failover) record | Automatic (health check) |

**DR runbook steps** (pilot light → active):
1. Promote the RDS read replica to a standalone instance (1–2 minutes)
2. Update the promoted RDS endpoint in Secrets Manager / Parameter Store
3. Scale the ASG in ap-southeast-1 from 0 to 2 (3–5 minutes to reach InService)
4. Verify ALB health checks pass in ap-southeast-1
5. Route 53 health check detects failure of ap-south-1 endpoint → DNS updates automatically

Total estimated time: ~20 minutes (matches RTO = 30 minutes target).

### Key terms

| Term | Definition |
|---|---|
| RTO | Recovery Time Objective — maximum acceptable downtime |
| RPO | Recovery Point Objective — maximum acceptable data loss |
| Pilot light | A DR strategy where only the data layer runs continuously in the DR region |
| Warm standby | A DR strategy where a reduced-capacity version of production runs in the DR region |
| Active/active | Both regions run full production capacity simultaneously; no failover needed |
| DR runbook | A documented step-by-step procedure for executing a failover |
| Health check | A Route 53 or ALB probe that determines whether an endpoint is healthy |
| DNS failover | A Route 53 routing policy that routes to a secondary record when the primary health check fails |

## 5. Architecture and working principles

```mermaid
%% C17-D10 — Brewbase HA architecture: multi-AZ within ap-south-1
flowchart TD
    CloudFront["CloudFront\n+ WAF"]
    ALB["ALB (internet-facing)\npublic subnets a+b"]
    ASG_A["ASG App Instance\nap-south-1a"]
    ASG_B["ASG App Instance\nap-south-1b"]
    Valkey_P["Valkey Primary\nap-south-1a"]
    Valkey_R["Valkey Replica\nap-south-1b"]
    RDS_P["RDS Primary\nap-south-1a"]
    RDS_S["RDS Standby\n(Multi-AZ)\nap-south-1b"]

    CloudFront --> ALB
    ALB --> ASG_A
    ALB --> ASG_B
    ASG_A --> Valkey_P
    ASG_B --> Valkey_P
    Valkey_P --> Valkey_R
    ASG_A --> RDS_P
    ASG_B --> RDS_P
    RDS_P -->|"sync"| RDS_S
```

```mermaid
%% C17-D11 — Brewbase DR strategy: pilot light in ap-southeast-1
flowchart LR
    Mumbai["ap-south-1 (Mumbai)\nProduction"]
    Singapore["ap-southeast-1 (Singapore)\nPilot Light"]

    P_RDS["RDS Primary\nMulti-AZ"]
    P_S3["S3 Assets"]

    DR_RDS["RDS Read Replica\n→ promote on failover"]
    DR_S3["S3 CRR replica"]
    DR_ASG["ASG: 0→2\non failover"]
    R53["Route 53\nHealth Check\nDNS failover"]

    P_RDS -->|"async 15s lag"| DR_RDS
    P_S3 -->|"CRR"| DR_S3
    Mumbai -->|"health check"| R53
    R53 -->|"failover"| DR_ASG
```

## 6. Real-world engineering examples

**AZ failure (HA scenario — no DR needed)**: AZ ap-south-1a becomes unavailable. The ALB stops routing to App Instance A (which fails its health check). App Instance B (in ap-south-1b) handles all traffic. RDS fails over to its ap-south-1b standby in ~60 seconds. The ASG launches a replacement instance in ap-south-1b. Brewbase experiences ~60 seconds of elevated error rate (during RDS failover) then returns to normal. No DR activation required.

**Regional failure (DR scenario)**: ap-south-1 becomes fully unavailable. The Route 53 health check for `brewbase.io → ap-south-1 ALB` fails after 3 × 10-second intervals (30 seconds). Route 53 updates DNS to point to the ap-southeast-1 ALB (secondary failover record). Clients with TTL-expired cache (60 seconds) start hitting the DR region. The DR runbook is executed: RDS read replica promoted (2 minutes), ASG scaled to 2 (5 minutes), health checks pass (3 minutes). Total downtime for new clients: ~10 minutes; for clients with cached DNS: ~90 seconds.

## 7. Technical demonstration

```bash
# Example: Create a Route 53 health check for the primary ALB
HEALTH_CHECK_ID=$(aws route53 create-health-check \
  --caller-reference "brewbase-primary-$(date +%s)" \
  --health-check-config '{
    "Type": "HTTPS",
    "FullyQualifiedDomainName": "brewbase-alb.ap-south-1.elb.amazonaws.com",
    "ResourcePath": "/health",
    "Port": 443,
    "RequestInterval": 10,
    "FailureThreshold": 3
  }' \
  --query 'HealthCheck.Id' --output text \
  --profile brewbase-lab)
echo "Health Check: $HEALTH_CHECK_ID"

# Example: Promote an RDS read replica to standalone (DR activation step)
# aws rds promote-read-replica \
#   --db-instance-identifier brewbase-pg-replica-dr \
#   --profile brewbase-lab-dr

# Example: Scale up the DR ASG
# aws autoscaling update-auto-scaling-group \
#   --auto-scaling-group-name brewbase-asg-dr \
#   --min-size 2 \
#   --desired-capacity 2 \
#   --profile brewbase-lab-dr

# Check Route 53 health check status
aws route53 get-health-check-status \
  --health-check-id $HEALTH_CHECK_ID \
  --query 'HealthCheckObservations[*].{Region:Region,Status:StatusReport.Status}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB19 — Design and document the Brewbase DR runbook](../labs/LAB19_Design_the_Brewbase_DR_runbook/README.md) for the full instructions.

This is a browser-based lab: students use the AWS console to explore Route 53 health checks, review the DR runbook, and calculate RTO/RPO for different architecture decisions.

## 9. Common mistakes and troubleshooting
- **Confusing HA and DR**: HA handles single-component or single-AZ failures within a region. DR handles full-region failures. A Multi-AZ RDS database provides HA, not DR — if the entire ap-south-1 region fails, Multi-AZ does not help.
- **Assuming RDS read replica lag = RPO**: the actual RPO when you promote a read replica equals the lag at the moment of the disaster, which may be higher than the typical lag under load. During a heavy write burst, lag can exceed 1 minute. Plan for the worst-case lag, not the average.
- **Forgetting to replicate secrets and config**: the Brewbase application requires the RDS endpoint and password to connect. If Secrets Manager is not replicated to the DR region, the DR environment cannot connect to the promoted RDS. Always replicate secrets and SSM parameters to the DR region.
- **Not testing DR**: a DR runbook that has never been tested will fail during an actual disaster. Test DR at least annually with a simulated failover. AWS Fault Injection Simulator (FIS) can automate AZ and region failure simulations.
- **Setting DNS TTL too high**: if the ALB DNS record has a 300-second TTL and the Route 53 health check takes 30 seconds to detect failure, clients with cached DNS will keep sending requests to the failed primary for up to 330 seconds. Set the DNS TTL to 60 seconds for health-check-enabled records.

## 10. Best practices

- **Choose the right DR strategy for your RTO/RPO budget**: a pilot light that meets an RTO of 30 minutes costs significantly less than a warm standby (RTO 5 minutes) or active/active (RTO near-zero). Do not over-engineer DR; choose the cheapest strategy that meets your SLA.
- **Automate the DR runbook**: manual runbooks introduce human error under pressure. Use AWS Systems Manager Automation documents to automate each step (promote RDS, scale ASG, update Secrets Manager), triggered by a CloudWatch alarm or a manual SSM execution.
- **Use cross-region Secrets Manager replication**: enable automatic replication to the DR region in Secrets Manager. When the DR environment needs secrets (database endpoints, API keys), they are already available without manual copying.
- **Document and test failback**: DR runbooks almost always cover failover (production to DR). Failback (DR back to production after the region recovers) is equally important and more complex. Test failback, including data synchronisation from the DR region back to production.
- **Tag all DR resources**: use a consistent tag (`DR: true`, `DRRegion: ap-southeast-1`) on all pilot-light resources. This makes it easy to identify what is running in the DR region and automate cost reporting for DR infrastructure.

## 11. Knowledge check

1. **What is the difference between RTO and RPO?**

<details><summary>Answer</summary>
RTO (Recovery Time Objective) is the maximum acceptable time for a system to be unavailable after a failure — it measures downtime. RPO (Recovery Point Objective) is the maximum acceptable amount of data loss, expressed as a time window — it measures how much data can be lost. A system with RTO=1hr means it can be offline for up to 1 hour. A system with RPO=15min means it can tolerate losing up to 15 minutes of transactions. These two metrics drive architecture choices: shorter RTO requires more automation and pre-provisioned resources; shorter RPO requires more frequent or synchronous replication.
</details>

2. **What is the difference between a pilot-light and warm-standby DR strategy?**

<details><summary>Answer</summary>
Pilot light: only the minimum critical components (typically just the data layer — RDS read replica, S3 CRR) run in the DR region. Compute (EC2/ECS) is at zero capacity and must be provisioned during failover. RTO: 10–30 minutes. Warm standby: a reduced-capacity but fully functional version of the application runs in the DR region (e.g., 1 instance of each service, minimum-size RDS). It can handle some production traffic immediately on failover, then scale up. RTO: minutes. The warm standby is faster but costs more (more resources running continuously in the DR region).
</details>

3. **Why can't Multi-AZ RDS serve as a DR solution for a full AWS region failure?**

<details><summary>Answer</summary>
Multi-AZ places the primary and standby in different Availability Zones within the same AWS region. If the entire region (all AZs) fails, both the primary and standby are unavailable. Multi-AZ protects against AZ-level failures (one AZ goes down) and hardware failures within an AZ. For regional DR, you need a cross-region solution: an RDS read replica in a second region that can be promoted to standalone, or Aurora Global Database for near-zero RPO across regions.
</details>

4. **A Route 53 health check has `RequestInterval=10` and `FailureThreshold=3`. The DNS record has TTL=60. How long does the full DNS failover take?**

<details><summary>Answer</summary>
Route 53 declares the endpoint unhealthy after 3 × 10-second check intervals = 30 seconds of consecutive failures. After marking the primary as unhealthy, Route 53 updates the DNS answer to the secondary record. Clients that already have the DNS response cached (up to TTL=60 seconds) continue sending requests to the failed primary for up to 60 more seconds. So the total time from first failure to all clients reaching the DR region is approximately 30 (health check) + 60 (TTL drain) = 90 seconds for existing clients; new DNS lookups resolve to the DR region after ~30 seconds.
</details>

5. **In the Brewbase pilot-light strategy, which components require manual intervention during a failover, and which fail over automatically?**

<details><summary>Answer</summary>
Automatic: Route 53 DNS failover (when the primary health check fails). No automatic action needed: S3 CRR replica (already readable), Secrets Manager replica (already accessible), CloudFront (needs an origin update but can serve cached content). Manual (via runbook): (1) Promote the RDS read replica (`aws rds promote-read-replica`) — 1–2 minutes. (2) Update the promoted RDS endpoint in Secrets Manager / Parameter Store. (3) Scale the DR ASG from 0 to 2 (`aws autoscaling update-auto-scaling-group`) — 3–5 minutes. (4) Verify ALB health checks pass. The goal of DR automation is to make all these steps automatic via Systems Manager Automation.
</details>

6. **What is the worst-case RPO of a pilot-light strategy with an RDS read replica?**

<details><summary>Answer</summary>
The worst-case RPO equals the maximum replication lag at the moment of the disaster. If the typical `ReplicaLag` is 5 seconds but under heavy write load it reaches 2 minutes, the worst-case RPO is 2 minutes. During a disaster, all transactions written to the primary in the last 2 minutes (the lag) are not on the read replica and are lost when the replica is promoted. For sensitive workloads requiring a strict RPO (< 1 second), use Aurora Global Database (synchronous cross-region write replication) instead of an RDS read replica.
</details>

7. **What is an Aurora Global Database, and how does it differ from an RDS cross-region read replica for DR?**

<details><summary>Answer</summary>
Aurora Global Database uses Aurora's storage-layer replication to replicate to up to 5 secondary regions with a typical replication lag of < 1 second (RPO ≈ 1 second). Failover (using the managed planned/unplanned failover features) takes < 1 minute. In contrast, an RDS cross-region read replica uses PostgreSQL's logical or physical replication, with typical lag of 5–60 seconds and promotion taking 1–2 minutes. Aurora Global Database provides dramatically better RPO and RTO than a standard RDS read replica, but only works with Aurora (MySQL-compatible or PostgreSQL-compatible), not standard RDS PostgreSQL.
</details>

8. **Why should you automate the DR runbook with Systems Manager Automation rather than relying on a manual procedure?**

<details><summary>Answer</summary>
Manual procedures fail during disasters for predictable reasons: (1) the person executing the runbook is under pressure, making errors more likely; (2) steps are skipped or executed out of order; (3) the person who wrote the runbook may not be available; (4) manual steps take longer than automated ones, increasing RTO. SSM Automation documents execute steps programmatically and in a fixed order, with built-in error handling. They can be triggered by CloudWatch alarms (for fully automated failover) or executed manually by any engineer with SSM permissions (for semi-automated failover). The result is consistent, repeatable, and faster than any manual procedure.
</details>

## 12. Practical assignment

1. Draw (on paper or in a diagramming tool) the full Brewbase HA + DR architecture across two regions
2. Identify the RTO and RPO for each component in your architecture (ALB, RDS, S3, ECR, Secrets Manager)
3. Write a 10-step DR runbook for the Brewbase pilot-light failover
4. Calculate the total estimated RTO based on each step's duration
5. Identify two improvements that would reduce the RTO below 15 minutes

## 13. Lesson summary

- RTO is downtime tolerance; RPO is data loss tolerance — both drive architecture and cost
- Pilot light is the most cost-effective DR strategy for Brewbase: data replicates continuously, compute is at zero capacity until failover
- Multi-AZ RDS provides HA within a region; a cross-region read replica provides DR
- Route 53 health-check-based failover is automatic, but DNS TTL means full client migration takes up to 90 seconds
- Automate the DR runbook with SSM Automation documents to minimise human error and RTO

## 14. Further learning

- [AWS Well-Architected — Reliability Pillar](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/) — HA and DR best practices
- [Disaster Recovery Options in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-options-in-the-cloud.html) — AWS whitepaper on the four DR strategies
- [Route 53 Health Checks](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-failover.html) — Failover routing policy and health check types
- [Aurora Global Database](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-global-database.html) — Sub-second cross-region replication
- [AWS Fault Injection Simulator](https://docs.aws.amazon.com/fis/latest/userguide/) — Simulate AZ and region failures for DR testing

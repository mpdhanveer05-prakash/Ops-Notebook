---
id: C19-L22
title: "Designing Brewbase on Google Cloud for availability and recovery"
course: C19
module: C19-M6
lesson_number: 22
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 120
---

## 1. Lesson introduction

A system that serves users must survive hardware failures, software bugs, and regional outages. This lesson applies the availability and recovery patterns from the foundation courses (C10–C11) specifically to Google Cloud primitives. By the end, you will have a complete availability design for Brewbase: defined SLOs, failure domains, redundancy at each tier, and a documented recovery plan. This lesson is intentionally design-focused — the capstone lab (L23) implements the design.

## 2. Prerequisites

- C10 or equivalent: availability, RPO, RTO, and fault tolerance fundamentals
- C19-L10 completed: Cloud SQL HA
- C19-L13 completed: Cloud Run multi-revision
- C19-L15 completed: GKE regional cluster

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define SLOs and error budgets for the Brewbase ordering service
2. Identify failure domains in Google Cloud (zone, region, global) and map Brewbase components to them
3. Apply redundancy patterns at each tier: load balancer, application, database, and storage
4. Define RPO and RTO for Brewbase and design a recovery strategy that meets them
5. Produce a runbook for the top 3 Brewbase failure scenarios

## 4. Conceptual explanation

### SLOs and error budgets

An **SLO (Service Level Objective)** is an internal reliability target. For Brewbase orders API:

| Metric | SLO | Measurement |
|---|---|---|
| Availability | 99.5% / 30-day window | Fraction of requests that return 2xx |
| Latency p99 | < 500ms | 99th percentile request latency |
| Error rate | < 0.5% | Fraction of requests that return 5xx |

**Error budget:** 99.5% availability allows 0.5% downtime per 30 days = 3.6 hours of downtime per month. If the error budget is exhausted, deployments stop until the budget replenishes.

### Google Cloud failure domains

| Scope | Failure domain | Google SLA |
|---|---|---|
| **Zone** | A single data centre in a region | 99.99% uptime for HA VMs |
| **Region** | A collection of zones (usually 3) | Most services have multi-zone HA |
| **Global** | Google's control plane and backbone | Google manages; Anycast routes around failures |

Design for zone failure (the most common); prepare for region failure (rare but practised); accept global failures as force majeure.

### Brewbase availability by tier

| Tier | Component | Failure domain | Redundancy pattern |
|---|---|---|---|
| **DNS / CDN** | Cloud DNS + Cloud CDN | Global | Anycast; multiple PoPs |
| **Load balancer** | Global external ALB | Global | Anycast VIP; built-in redundancy |
| **Application** | Cloud Run / GKE regional | Regional (multi-zone) | Multiple instances / pods across zones |
| **Database** | Cloud SQL HA | Zonal pair | Automatic failover to standby (~ 60s) |
| **Cache** | Cloud Memorystore (Redis) | Zonal or regional | Standard tier = regional HA |
| **Object storage** | Cloud Storage multi-regional | Multi-regional | 11-nines durability; no additional setup |
| **Message bus** | Pub/Sub | Regional | Replication within region; no setup |

### Recovery objectives for Brewbase

| Scenario | RPO | RTO | Strategy |
|---|---|---|---|
| Cloud SQL zone failure | 0 (HA standby) | ~60s | Automatic Cloud SQL HA failover |
| Cloud SQL region failure | ≤5 min (cross-region replica) | ~30 min (promote + app update) | Manual promotion of cross-region replica |
| Cloud Run region failure | 0 (global LB routes away) | ~5 min (backend health check) | Global LB shifts traffic to another region |
| GKE cluster failure | 0 (stateless pods) | ~5 min (redeploy to DR cluster) | Redeploy application to DR cluster |
| Cloud Storage data corruption | ≤ version retention | Minutes (restore from version) | Versioning + object lock |

### The backup and restore strategy

Brewbase's data persistence is entirely in Cloud SQL. The backup strategy:

1. **Automated daily backups** — PITR enabled with 7-day transaction log retention
2. **Cross-region read replica** — `us-east1`; RPO ≤ 5 minutes (async replication lag)
3. **Weekly Cloud SQL export to Cloud Storage** — logical dump to `brewbase-backups` bucket (Coldline class); tested monthly by restoring to a scratch instance

## 5. Architecture and working principles

```mermaid
%% Brewbase HA architecture
graph TD
    subgraph Global
        DNS[Cloud DNS\nAnycast]
        ALB[Global Application LB]
        CDN[Cloud CDN\nstatic assets]
    end

    subgraph us-central1
        subgraph Zone A
            CR_A[Cloud Run\ninstance a]
            GKE_A[GKE pod\nzone a]
        end
        subgraph Zone B
            CR_B[Cloud Run\ninstance b]
            GKE_B[GKE pod\nzone b]
        end
        SQL_P[Cloud SQL\nPRIMARY zone a]
        SQL_S[Cloud SQL\nSTANDBY zone b]
        REDIS[Memorystore\nStandard tier]
    end

    subgraph us-east1 DR
        SQL_R[Cloud SQL\ncross-region replica]
        GKE_DR[GKE DR cluster\n1-node standby]
    end

    DNS --> ALB
    ALB --> CR_A & CR_B
    CR_A & CR_B --> SQL_P
    SQL_P -.->|sync HA| SQL_S
    SQL_P -->|async| SQL_R
    CR_A & CR_B --> REDIS

    style SQL_P fill:#4285f4,color:#fff
    style SQL_S fill:#fbbc04
    style SQL_R fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The 60-second Cloud SQL failover:** During a zone failure exercise, a Brewbase team deliberately terminated the primary Cloud SQL zone. Within 62 seconds, Cloud SQL promoted the standby in zone B. Application connections to Cloud SQL Auth Proxy recovered automatically after a brief connection error (≤ 10 seconds). The team's RTO was 60 seconds; actual was 62. The error budget cost was 2 seconds.

**The untested DR:** A startup's Cloud SQL cross-region replica had not been tested for 18 months. During an actual us-central1 incident, the DBA began promoting the cross-region replica and discovered replication had silently stopped 3 weeks earlier due to a misconfiguration. The replica was 3 weeks behind. Lesson: test your recovery runbook quarterly; monitor cross-region replication lag.

**The stateless Cloud Run multi-region:** A platform team deployed the Brewbase orders API in both `us-central1` and `us-east1` with the same Global ALB. When a networking issue caused `us-central1` backends to go unhealthy, the ALB automatically shifted 100% of traffic to `us-east1` within the health check interval. The incident was invisible to users. Cloud SQL cross-region replica in `us-east1` handled the read traffic; writes were blocked until the primary recovered.

## 7. Technical demonstration

This lesson is design-focused. The technical implementation is in C19-L23 (capstone). Key design artefacts:

**SLO document (extract):**
```yaml
service: brewbase-orders-api
slos:
  - name: availability
    target: 99.5%
    window: 30d
    good_requests: httpRequests(status_code < 500)
    total_requests: httpRequests()

  - name: latency_p99
    target: 500ms
    window: 30d
    good_requests: httpRequests(latency < 500ms)
    total_requests: httpRequests()

error_budget_policy:
  - condition: budget_remaining < 10%
    action: freeze_deployments
  - condition: budget_remaining < 1%
    action: incident_response
```

**Recovery runbook (Cloud SQL zone failure):**
1. **Detection** — Cloud Monitoring alert: `cloudsql.googleapis.com/database/state` changes from `RUNNABLE`
2. **Assessment** — verify `gcloud sql instances describe brewbase-db --format="value(state)"` returns `RUNNABLE` after failover (automatic)
3. **Impact** — application connection errors for ≤ 60 seconds; Cloud SQL Auth Proxy reconnects
4. **Recovery** — no manual action needed for zone failure with HA enabled
5. **Verification** — verify `gcloud sql instances describe` shows new zone; check application error rate returns to baseline
6. **Post-incident** — document failover time; verify replica lag returns to normal

## 8. Hands-on lab

This lesson is design-focused. The hands-on work is in C19-L23.

**Design exercise:** Produce a one-page availability design document for Brewbase covering:
1. SLOs for the orders API (availability, latency, error rate)
2. Failure domain mapping for each component
3. RPO/RTO table for the top 5 failure scenarios
4. Recovery runbook for Cloud SQL zone failure and Cloud Run region failure

Peer review the design against the reference design provided in the lab materials.

## 9. Common design mistakes

| Mistake | Consequence | Better approach |
|---|---|---|
| HA without testing | Failover fails during a real incident | Test failover quarterly; automate the test |
| Cross-region replica without monitoring lag | Replica falls behind; RPO violated | Alert on replication lag > 5 minutes |
| Cloud Run without global LB | Region failure = outage | Use Global ALB; deploy to two regions |
| SLO without error budget policy | SLOs are aspirational, not operational | Define what changes when the error budget is depleted |
| RPO defined but not tested | Restore time unknown | Restore from backup to a scratch instance monthly; measure actual RTO |

## 10. Best practices

1. **Define SLOs before designing redundancy** — SLOs determine how much redundancy is needed; 99.5% needs zone-level HA; 99.99% requires multi-region.
2. **Test recovery runbooks quarterly** — untested runbooks have unknown defects; a chaos engineering exercise before a real incident is worth the disruption.
3. **Alert on replication lag, not just replication status** — a replica that is "connected" but 2 hours behind has an RPO of 2 hours, not the stated 5 minutes.
4. **Measure actual RTO during failover tests** — the design may say 60 seconds; the application reconnection logic may add 3 minutes.
5. **Document failure scenarios in a runbook, not just architecture diagrams** — during an incident, the team reads step-by-step instructions, not diagrams.

## 11. Knowledge check

1. An error budget of 0.5% per 30 days equals approximately:
   a) 30 minutes of allowed downtime
   b) 3.6 hours of allowed downtime
   c) 14.4 hours of allowed downtime
   d) 1 day of allowed downtime

2. Cloud SQL HA provides:
   a) Replication to a different region for disaster recovery
   b) Automatic failover to a standby instance in another zone within the same region
   c) Read scaling via a read replica
   d) PITR without additional configuration

3. The RPO for a Cloud SQL instance with a cross-region replica is:
   a) Zero — synchronous replication guarantees no data loss
   b) Equal to the asynchronous replication lag — typically seconds to minutes
   c) Equal to the daily backup retention period
   d) Not applicable — cross-region replicas are for read scaling, not disaster recovery

4. Using a Global Application Load Balancer with backends in two regions provides:
   a) Lower latency by routing to the nearest region
   b) Automatic traffic failover when health checks detect backends in one region are unhealthy
   c) Both a and b
   d) Neither — a Global ALB uses Anycast only for performance, not for failover

**Answers:** 1-b, 2-b, 3-b, 4-c

## 12. Practical assignment

1. Write a **chaos engineering experiment specification** for Brewbase: define the hypothesis, the injection method (kill a Cloud SQL zone, terminate all Cloud Run instances in one region), the observation metrics, and the rollback plan.
2. Calculate the **cost of HA** for Brewbase: compare the monthly cost of a Cloud SQL Standard HA instance vs. a non-HA instance; calculate the cost of a Cloud Run multi-region deployment (assume 2 regions with identical traffic split).
3. Create a **business continuity decision matrix** for Brewbase: for each failure scenario (zone, region, multi-region), define the customer impact, financial impact, and minimum recovery time needed to avoid SLA breach.

## 13. Lesson summary

Availability design starts with defining SLOs and error budgets — these determine how much redundancy and automation are needed. Google Cloud failure domains are zone, region, and global; design for zone failure, prepare for region failure. Brewbase achieves zone HA through Cloud SQL HA (automatic failover in ~60s), regional HA through Cloud Run multi-instance and GKE multi-zone pods, and multi-region HA through Global ALB routing and cross-region Cloud SQL replicas. RPO and RTO must be tested, not assumed; alert on replication lag and test recovery runbooks quarterly.

## 14. Further learning

- [Google Cloud SRE book](https://sre.google/sre-book/) — SLOs, error budgets, and reliability engineering principles
- [Cloud SQL high availability](https://cloud.google.com/sql/docs/postgres/high-availability) — HA configuration and failover behaviour
- [Cloud Run multi-region deployment](https://cloud.google.com/run/docs/multiple-regions) — patterns and global LB integration
- [Disaster recovery planning guide](https://cloud.google.com/architecture/dr-scenarios-planning-guide) — RPO/RTO scenario matrix for Google Cloud services
- [Reliability workbook](https://sre.google/workbook/) — practical SRE patterns for real systems

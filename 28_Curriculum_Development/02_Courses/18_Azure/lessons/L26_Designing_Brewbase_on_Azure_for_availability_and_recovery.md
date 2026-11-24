---
id: C18-L26
title: "Designing Brewbase on Azure for availability and recovery"
course: C18
module: C18-M6
lesson_number: 26
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

Brewbase needs to survive an availability zone failure without manual intervention, and recover from a full region failure within one hour with no more than five minutes of data loss. This lesson maps every Brewbase component to its zone-redundant Azure counterpart, designs the DR topology using region pairs, prices the architecture in the Azure Pricing Calculator, and reviews the design against the Azure Well-Architected Framework. The deliverable is an Architecture Decision Record, not a deployed environment.

## 2. Prerequisites

- Completed L19 (AKS), L14 (PostgreSQL HA), L09 (Load Balancer and Application Gateway)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Map each Brewbase component to a zone-redundant Azure service
2. Calculate composite availability for a multi-tier application
3. Select a DR pattern (geo-redundant storage, PostgreSQL geo-restore, SQL failover groups, Azure Site Recovery) based on RTO and RPO
4. Price the architecture using the Azure Pricing Calculator
5. Review the design against the Azure Well-Architected Framework and write an ADR

## 4. Conceptual explanation

### Zone redundancy per Brewbase component

| Component | Zone-redundant option |
|---|---|
| Brewbase frontend (React) | App Service Premium v3 with zone redundancy (3 instances minimum) |
| inventory-api (.NET) | App Service Premium v3 zone-redundant |
| orders-api (Node.js) | Container Apps with zone redundancy (min 3 replicas) |
| Brewbase worker (Python) | Container Apps Job with zone-redundant environment |
| PostgreSQL | Azure Database for PostgreSQL Flexible Server, zone-redundant HA |
| Redis cache | Azure Managed Redis (standard or higher with zone redundancy) |
| Storage | Zone-redundant storage (ZRS) |
| Ingress | Application Gateway v2 zone-redundant, or Front Door (global) |
| VNet / subnets | Subnets span all zones in a region automatically |

### Composite availability

```
99.99% (App Service) × 99.99% (PostgreSQL ZRS HA) × 99.99% (Container Apps) ≈ 99.97%
Expected downtime: ~2.6 hours/year
```

A single point of failure at 99.9 % availability can dominate the composite SLA.

### DR patterns

| Pattern | Use case | RTO | RPO |
|---|---|---|---|
| **Geo-redundant storage (GRS)** | Static assets, backups | Hours | Minutes |
| **PostgreSQL geo-restore** | Warm standby; create new server in secondary region | 1-2 hours | 1-5 min (last backup) |
| **PostgreSQL geo-replica** | Faster failover; promote replica | Minutes | Seconds |
| **Azure SQL failover groups** | Automatic failover with connection string redirection | Minutes | Seconds |
| **Azure Site Recovery (ASR)** | VM-based workloads; replicate disks between regions | 15-60 min | Minutes |
| **Front Door** | Global traffic routing; failover to secondary region in seconds | Seconds | Depends on data tier |

Brewbase DR target: RTO 1 hour, RPO 5 minutes → PostgreSQL geo-replica + Front Door.

### Azure Well-Architected Framework pillars

1. **Reliability** — zone-redundant components, health probes, circuit breakers
2. **Security** — private endpoints, managed identities, Defender for Cloud
3. **Cost Optimisation** — right-sizing, autoscale, reserved instances
4. **Operational Excellence** — IaC (Bicep), CI/CD, runbooks
5. **Performance Efficiency** — CDN for static assets, PgBouncer, caching

See also diagram [C18-D12](../diagrams/C18-D12_Brewbase_zone-redundant_reference_architecture_on_Azure.md).

## 5. Architecture and working principles

```mermaid
%% C18-D12 — Brewbase zone-redundant reference architecture on Azure
graph TD
    Internet[Internet] --> FD[Azure Front Door\nGlobal WAF]
    FD -->|primary| APGW1[Application Gateway v2\nZone-redundant\neastus]
    FD -->|DR failover| APGW2[Application Gateway v2\neastus2]
    APGW1 --> ACS1[App Service P2v3\nzone-redundant 3 instances]
    ACS1 --> PG1[PostgreSQL Flexible Server\nZone-redundant HA\neastus]
    PG1 -->|async geo-replica| PG2[PostgreSQL read replica\neastus2]
    PG1 --> KV1[Key Vault\nGRS]
    Storage1[Storage ZRS\neastus] -->|GRS| Storage2[Storage LRS\neastus2]
```

## 6. Real-world engineering examples

**Missing health probe causes zone failure to degrade to outage:** A team deployed App Service with zone redundancy but kept the default health check path as `/`. When the inventory-api's `/readyz` endpoint checked the database and failed, the app was flagged as unhealthy. Without a proper health check, the zone failure would not have been caught and the bad instance would have continued serving traffic.

**DR test reveals broken geo-replica:** A company had a PostgreSQL geo-replica configured for DR. When they ran their annual DR test and tried to promote the replica, it had been lagging for 3 weeks (a WAL issue). The promotion took 4 hours instead of minutes. Regular DR tests — at least quarterly — are the only way to know the DR works.

**Brewbase context:** The reference architecture uses Front Door for global routing, zone-redundant App Service and Container Apps in `eastus`, zone-redundant HA PostgreSQL, and a geo-replica in `eastus2`. The DR plan promotes the geo-replica and updates the connection string in Key Vault.

## 7. Technical demonstration

This is a design lesson; no Azure resources are created. The lab uses the Azure Pricing Calculator.

```bash
# AVAILABILITY CALCULATION (reference only; not an Azure CLI command)
# Composite availability = product of each component's SLA
# App Service P2v3 zone-redundant: 99.99%
# Container Apps: 99.95%
# PostgreSQL Flexible Server ZRS HA: 99.99%
# ZRS storage: 99.99%
# Application Gateway v2 zone-redundant: 99.95%
# Composite (approximate): 99.99 * 99.95 * 99.99 * 99.99 * 99.95 ≈ 99.88%
# That is ~10.6 hours/year expected downtime for the full stack

# Check current SLA for each service at:
# https://azure.microsoft.com/en-us/support/legal/sla/

# PRICING CALCULATOR
# Navigate to https://azure.microsoft.com/en-us/pricing/calculator/
# Add:
# - App Service P2v3 (Linux) x3, East US
# - Container Apps 2 vCPU 4 GB, 100k requests/day, min 3 replicas
# - PostgreSQL Flexible Server Standard_D4s_v3, 100 GB storage, ZRS HA
# - Azure Front Door Standard
# - Application Gateway v2 (Medium, 2 capacity units)
# - Private endpoint x2
# - Log Analytics 5 GB/day, 30-day retention
# - Key Vault 10k operations/month

# WELL-ARCHITECTED FRAMEWORK ASSESSMENT
# Navigate to: https://learn.microsoft.com/en-us/assessments/azure-architecture-review/
# Or use the provided checklist template in the lab
```

## 8. Hands-on lab

See [labs/LAB26_Design_and_price_the_Brewbase_Azure_reference_architecture/README.md](../labs/LAB26_Design_and_price_the_Brewbase_Azure_reference_architecture/README.md).

**Goal:** Map the Brewbase architecture to zone-redundant Azure services, calculate composite availability, price the primary region and warm-standby secondary in the Azure Pricing Calculator, and complete a Well-Architected assessment or the provided template.

**Success criteria:**
- Design passes the reliability checklist (zone-redundant components checked, health probes on all services)
- Pricing estimate lists the top 5 cost drivers with assumptions
- ADR for the DR pattern choice (geo-replica vs geo-restore) with RTO/RPO justification

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Zone redundancy enabled but only 1 replica | Zone failure causes outage | Zone-redundant App Service and Container Apps need at least 3 instances |
| Geo-replica lag not monitored | DR test reveals replica is hours behind | Monitor `replication_lag` via Azure Monitor; alert if lag > 60 seconds |
| Pricing Calculator uses wrong region | Cost estimate is wrong | Confirm the region is `East US`, not `East US 2` or `West US` |
| Front Door not tested | DR failover takes longer than expected | Configure health probes on Front Door origin groups and test failover |
| ADR missing trade-offs | Decision lacks rationale | An ADR must state alternatives considered and why each was rejected |

## 10. Best practices

1. **Calculate composite availability, then set SLA targets** — a 99.9 % component SLA in a 5-tier stack gives ~99.5 % composite; this is roughly 44 hours of downtime per year.
2. **Test DR quarterly** — promote a PostgreSQL geo-replica, update the connection string, and confirm the app connects to the secondary; then promote back; a DR plan never tested is a DR plan that will fail.
3. **Zone redundancy requires minimum 3 instances** — for App Service and Container Apps, 1 or 2 instances with zone redundancy still have a single zone as a risk; 3 instances spread one per zone.
4. **Use Front Door for multi-region, not Traffic Manager** — Front Door operates at the application layer with WAF; Traffic Manager is DNS-based and cannot do SSL offload.
5. **Write ADRs for every architectural decision** — the choice between geo-restore and geo-replica, or between Application Gateway and Front Door, must be recorded with the rationale for future engineers.

## 11. Knowledge check

1. Zone-redundant HA in PostgreSQL Flexible Server means the standby is:
   a) In a separate region  b) In a different availability zone within the same region  c) A read replica  d) A PITR backup in the same zone

2. Composite availability for a 3-tier application where each tier has 99.99 % SLA is approximately:
   a) 99.99 %  b) 99.97 %  c) 99.5 %  d) 99.9 %

3. Azure Front Door differs from Application Gateway in that:
   a) Front Door is regional; Application Gateway is global  b) Front Door is a global layer 7 service with WAF; Application Gateway is regional  c) Front Door does not support WAF  d) Application Gateway supports multi-region failover

4. The Azure Well-Architected Framework pillar most concerned with incident response and IaC is:
   a) Reliability  b) Cost Optimisation  c) Operational Excellence  d) Performance Efficiency

**Answers:** 1-b, 2-b, 3-b, 4-c

## 12. Practical assignment

1. Use the Azure Architecture Center's reference architecture for a web application and compare it to the Brewbase design. List three differences and explain whether each difference is justified for Brewbase's scale.
2. Calculate the monthly cost savings of moving Brewbase's production PostgreSQL from pay-as-you-go to a 1-year reserved capacity. Include the break-even analysis.
3. Write an Architecture Decision Record for the choice between Azure Cache for Redis and running Valkey on Container Apps for Brewbase's session cache.

## 13. Lesson summary

A zone-redundant Brewbase architecture maps every stateful component to its ZRS or zone-redundant HA Azure counterpart. Composite availability is the product of each tier's SLA; a single-tier 99.9 % SLA limits the whole stack. DR patterns range from geo-restore (1-2 hour RTO, low cost) to geo-replica with Front Door failover (minutes RTO, higher cost). The Azure Pricing Calculator provides a cost estimate; the top 5 cost drivers for Brewbase are Application Gateway, Container Apps replicas, PostgreSQL, Log Analytics ingestion, and Front Door. The Well-Architected Framework review identifies remaining risks. All decisions are recorded as ADRs.

## 14. Further learning

- [Azure Architecture Center — web application reference architecture](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/app-service-web-app/scalable-web-app)
- [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/)
- [Azure Pricing Calculator](https://azure.microsoft.com/en-us/pricing/calculator/)
- [Azure availability zones](https://learn.microsoft.com/en-us/azure/reliability/availability-zones-overview)

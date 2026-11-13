# Brief: Brewbase production on a cloud (capstone package)

Brewbase is growing from the single VM (C16-LAB12 and the review in C16-LAB26) to many shops. You are the architect. Produce a **vendor-neutral architecture package** for the production environment, using the same pieces and names as the course.

## Requirements (all invented for this exercise)

| Topic | Requirement |
|---|---|
| Traffic | 150,000 orders per month now; plan for 3x within a year; morning, lunch and weekend peaks |
| Components | `web`, `orders-api`, `inventory-api`, `worker`, PostgreSQL, cache, queue (see the Reference Application) |
| Availability | Target 99.9 percent per month for order placement (about 43.8 minutes of downtime in a 730-hour month) |
| Zone failure | Must survive the loss of one availability zone without manual work |
| Disaster recovery | Loss of the whole region: RTO 4 hours, RPO 1 hour |
| Security | No database or queue reachable from the internet; no shared accounts; MFA for every human; secrets never in code |
| Monitoring | Know about an outage before a shop does; alerts have owners and runbooks |
| Cost | Budget alerts from day one; tags `app`, `env`, `owner`; estimate in one provider's calculator or, for this lab, in invented Examplecloud prices (`../LAB24.../files/prices_examplecloud.json`) |
| Data residency | Customer data stays in one country (assume India) |
| Portability | Prefer open components (containers, PostgreSQL, Valkey) so the design can move |

## Deliverables (files under `package/`)

| File | Content |
|---|---|
| `architecture.md` | Three Mermaid diagrams under headings that contain the words Network, Application and Data flow |
| `cidr_plan.csv` | `name,cidr,tier,zone`; one row `tier=vpc` and subnets for tiers public, app and data in at least two zones |
| `identity.csv` | `principal,type,role,permissions,mfa`; humans (MFA yes), workloads (no wildcard or admin), a break-glass account |
| `availability.json` | Components with availability and copies, composite, downtime minutes per 730-hour month, target, `meets_target` |
| `dr_plan.json` | `strategy, rto_minutes, rpo_minutes, backup_interval_minutes, restore_time_estimate_minutes, restore_test_frequency_days, backup_location` |
| `monitoring.csv` | `signal,type,threshold,severity,notify,runbook`; at least 6 alerts, covering availability, errors, latency, disk, backup age and cost |
| `cost_estimate.csv` | `item,provider,region,quantity,unit,unit_price,monthly` plus a `total` row; one provider; includes NAT, load balancer, public IP, snapshots or backups, logs and cross-zone traffic |
| `review.csv` | `id,pillar,finding,severity,owner,action`; all six pillars, at least 8 findings |
| `provider_mapping.csv` | `building_block,aws,azure,gcp`; at least 10 blocks (compute, network, load balancer, database, object storage, identity, secrets, monitoring, logging, cost, and more) |
| `provider_choice.md` | At least 80 words: first-cloud choice for a stated career goal and employer type, mentioning region, trade-offs and what would change your mind |

Cloud service names change; take them from each provider's current documentation and say so in a note.

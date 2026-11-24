---
lesson: C18-L26
type: solution
---

# L26 Solution — Availability and recovery design for Brewbase

## Composite availability calculation

| Component | SLA | Serial availability |
|-----------|-----|-------------------|
| App Service (zone-redundant) | 99.99% | 99.99% |
| PostgreSQL Flexible Server ZR-HA | 99.99% | 99.98% |
| Azure Cache for Redis Standard | 99.9% | 99.88% |

Formula: 0.9999 × 0.9999 × 0.999 ≈ 0.9988 (99.88%)

## ADR: PostgreSQL DR strategy

```markdown
# ADR-001: PostgreSQL disaster recovery strategy

## Context
Brewbase requires < 15-minute RTO and < 5-minute RPO for the production database.
Zone-redundant HA covers single-zone failures but not full-region failures.

## Decision
Deploy a read replica in `westus2`. On regional failure, promote the replica
and update the DNS alias record to point to the promoted server.
Accept the cost of a continuously running replica (~$0.15/vCore/hour).

## Consequences
- RPO: 1–2 minutes (replication lag).
- RTO: 5–10 minutes (promotion + DNS TTL).
- Cost: approximately $200/month for the replica tier.
- Developers must not write to the replica; application must respect read-only
  connection strings during failover mode.
```

## Brewbase zone resilience test

```bash
# Identify zone-1 VMSS instances
az vmss list-instances \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --query "[?zones[0]=='1'].{id:id,name:name}" -o table

# Deallocate all zone-1 instances to simulate zone failure
ZONE1_IDS=$(az vmss list-instances \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --query "[?zones[0]=='1'].instanceId" -o tsv | tr '\n' ' ')

az vmss deallocate \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --instance-ids $ZONE1_IDS

# Measure error rate during zone outage (target: < 1% failed requests)
# az monitor metrics list ... (HTTP 5xx / total requests)

# Restore zone-1 instances
az vmss start \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-web-vmss \
  --instance-ids $ZONE1_IDS
```

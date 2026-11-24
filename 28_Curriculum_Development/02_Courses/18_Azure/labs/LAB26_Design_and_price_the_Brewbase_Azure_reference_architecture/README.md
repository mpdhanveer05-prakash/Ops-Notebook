# LAB26 — Design and price the Brewbase Azure reference architecture

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L26  
**Tier:** browser  
**Estimated time:** 90 minutes

## Objective

Using the Azure Pricing Calculator, produce a monthly cost estimate for the production Brewbase zone-redundant architecture. Write a one-page Architecture Decision Record (ADR) for the most significant trade-off you made. Present the design to a peer and receive a 10-minute challenge review.

## Prerequisites

- Completed all C18-M1 through C18-M5 labs
- Access to the Azure Pricing Calculator (free, no account required)

## Deliverables

1. Azure Pricing Calculator export (shared link or CSV)
2. ADR document (see template below)
3. Architecture diagram (from lesson C18-D12 or drawn in diagrams.net)

## Steps

### 1. Open the Azure Pricing Calculator

Navigate to https://azure.microsoft.com/en-us/pricing/calculator/

Add the following services and configure them for zone-redundant production:

| Service | Configuration |
|---------|---------------|
| Azure App Service | Premium P1v3, 2 instances |
| Azure Container Apps | 2 vCPU / 4 GiB, min 2 replicas |
| Azure Functions | Flex Consumption (estimate 10M executions/month) |
| Azure Database for PostgreSQL | D4s v3, Zone-Redundant HA, 128 GB |
| Azure Cache for Redis | Standard C2 |
| Azure Service Bus | Standard, 10M operations/month |
| Azure Container Registry | Standard |
| Azure Storage | ZRS, 100 GB |
| Azure Load Balancer | Standard, 2 rules |
| Azure Bastion | Standard SKU |
| Log Analytics workspace | 5 GB/day |
| Application Insights | Included in Log Analytics |

### 2. Export the estimate

Click "Export" and save as CSV or note the shared estimate URL.

### 3. Write an Architecture Decision Record

Use this template:

```markdown
# ADR-001: [Decision title]

## Status
Accepted

## Context
[What problem are we solving? What constraints exist?]

## Decision
[What did we decide to do?]

## Consequences
Positive:
- [benefit 1]
- [benefit 2]

Negative:
- [trade-off 1]
- [trade-off 2]
```

Suggested topics for your ADR:
- Why zone-redundant over region-redundant (cost vs. availability)
- Why Container Apps instead of AKS for the orders API
- Why Standard Cache for Redis instead of Premium (VNet injection trade-off)

### 4. Peer challenge review

Present your design for 10 minutes. The reviewer should challenge:
- "What happens if zone 2 fails and there is a primary in zone 2?"
- "Why is the monthly estimate lower/higher than you expected?"
- "Which service has the most significant impact on the total cost?"

## Verification

- Pricing estimate exported and total monthly cost recorded
- ADR covers context, decision, and consequences
- Peer challenge review completed

## Clean up

No Azure resources deployed — no clean up required.

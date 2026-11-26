---
id: C27-L05
title: "Showback, chargeback and shared costs"
course: C27
module: C27-M2
lesson_number: 5
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 100
---

## 1. Lesson introduction

Tagging tells you what a resource costs and who owns it. Showback and chargeback tell teams what they owe — or at least what they're responsible for. Shared infrastructure (the EKS cluster, the central logging stack, the monitoring system) costs money but doesn't belong to any single team. How you allocate that shared cost determines whether the billing feels fair and whether teams have an incentive to optimise. This lesson covers showback and chargeback mechanics, shared cost allocation methods, and the reconciliation process that closes the books at month end.

## 2. Prerequisites

- C27-L04: Tagging and labelling strategy and enforcement
- Understanding of billing data (C27-L02)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Distinguish showback from chargeback and choose the appropriate model for a given organisation
2. Implement three shared cost allocation methods (proportional, even, fixed) and explain when each is appropriate
3. Write SQL queries that produce a team-level cost report reconciling direct and shared costs
4. Identify and handle the unallocated cost category in monthly reconciliation

## 4. Conceptual explanation

### Showback vs. chargeback

**Showback:** Teams see their allocated cloud cost but are not financially accountable — it doesn't affect their budget or P&L. Purpose: awareness, education, cultural change. Teams know what they spend; finance pays the bill centrally.

**Chargeback:** Allocated cost is transferred from the central technology budget to individual team or product P&L lines. Teams are financially accountable; they must budget for their cloud spend. Purpose: accountability, economic incentives to optimise.

**When to use each:**

| Situation | Recommendation |
|---|---|
| Organisation has no cost culture; first FinOps initiative | Start with showback — build awareness before accountability |
| Teams cannot control their spend (no provisioning authority) | Showback only — chargeback without control creates resentment |
| Teams own their infrastructure decisions | Chargeback — creates incentive to optimise |
| Startup / early-stage | Showback — overhead of chargeback exceeds benefit |
| Mature engineering org with per-team P&L | Chargeback — aligns cloud cost with business value |

**Common mistake:** Implementing chargeback before teams have visibility into their costs and control over their infrastructure. Teams charged for costs they can't see or control will resist FinOps.

### Direct vs. shared cost

**Direct cost:** Clearly attributable to a single team or service.
- Example: EC2 instances tagged `team=orders` running the orders-api service
- Example: RDS cluster tagged `service=payment-db`
- Allocation: 100% to the owner team

**Shared cost:** Infrastructure used by multiple teams with no clean per-team split.
- Central EKS cluster (all teams' workloads run on shared nodes)
- Monitoring stack (Prometheus, Grafana, Loki)
- Central logging (Kafka + Elasticsearch for all application logs)
- Load balancer (serves all services)
- NAT gateway (all pods use it for egress)

Shared costs in a typical cloud-native organisation: 20-40% of total cloud spend.

### Shared cost allocation methods

**Method 1: Proportional (recommended as default)**

Allocate shared cost in proportion to each team's direct cost.

```
Team A direct cost: $4,000
Team B direct cost: $1,000
Total direct cost: $5,000

Shared cost: $1,000

Team A shared allocation: $1,000 × (4,000 / 5,000) = $800
Team B shared allocation: $1,000 × (1,000 / 5,000) = $200
```

**When appropriate:** Shared infrastructure usage scales roughly with team size and activity. Teams with more direct spend tend to generate more log volume, more network traffic, more cluster resource usage.

**When not appropriate:** A small team running a single high-traffic service (e.g., authentication service with 1M req/s) consumes disproportionate shared network/compute resources but has low direct cost.

**Method 2: Even split**

Divide shared cost equally among teams regardless of direct spend.

```
Shared cost: $1,000
4 teams → $250 each
```

**When appropriate:** Shared infrastructure provides equal value to all teams regardless of size (e.g., a central security scanning service, a secrets management service).

**When not appropriate:** Teams are very different in size — a 2-person team is charged the same as a 50-person team.

**Method 3: Fixed allocation**

Pre-agreed percentage allocation defined by contract between teams and finance.

```
Team A: 50% of shared costs
Team B: 25%
Team C: 25%
```

**When appropriate:** Teams have negotiated their share based on a business agreement (e.g., a shared platform team that agreed to charge each product team a fixed rate per month).

**When not appropriate:** Actual usage diverges significantly from the agreed percentages; creates disputes.

### SQL: producing a team cost report

```python
import duckdb

conn = duckdb.connect()

# Step 1: Compute direct cost per team
direct_cost_query = """
    SELECT
        COALESCE(Tags_team, 'unallocated') AS team,
        SUM(EffectiveCost) AS direct_cost
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND Tags_environment = 'production'
      AND Tags_team IS NOT NULL  -- direct cost rows have a team tag
    GROUP BY Tags_team
"""

# Step 2: Identify shared cost (tagged team='shared' or specific shared services)
shared_cost_query = """
    SELECT SUM(EffectiveCost) AS shared_cost
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND (Tags_team = 'shared' OR Tags_team IS NULL)
      AND Tags_environment = 'production'
"""

direct_df = conn.execute(direct_cost_query).df()
shared_total = conn.execute(shared_cost_query).fetchone()[0]
total_direct = direct_df['direct_cost'].sum()

# Step 3: Apply proportional allocation
direct_df['shared_allocation'] = direct_df['direct_cost'] / total_direct * shared_total
direct_df['total_allocated_cost'] = direct_df['direct_cost'] + direct_df['shared_allocation']

print(direct_df.to_string(index=False))
print(f"\nShared cost total: ${shared_total:,.2f}")
print(f"Allocated shared: ${direct_df['shared_allocation'].sum():,.2f}")
```

### Handling unallocated cost

Even with strong tagging enforcement, some cost is unallocated:
- Pre-tagging legacy resources
- Cloud provider charges without resource tags (e.g., data transfer has no resource tag)
- Support plan charges

**Options for unallocated cost:**
1. **Absorb centrally** — finance team absorbs it; not charged to any team; appropriate for small percentages (< 5%)
2. **Spread proportionally** — allocated to teams in proportion to direct cost (same as shared cost method 1)
3. **Show separately** — report unallocated as a separate line; engineering team owns reducing it

**Rule of thumb:** Report unallocated cost separately until tag coverage exceeds 95%. Once coverage is high, spread proportionally with a note in the report.

### Month-end reconciliation

A month-end reconciliation verifies that the sum of team allocations equals the cloud provider invoice.

```python
# Reconciliation check (not executed — reference)
def reconcile_month(year: int, month: int, invoice_total: float) -> dict:
    conn = duckdb.connect()

    # Sum all allocated cost
    allocated = conn.execute(f"""
        SELECT SUM(EffectiveCost) AS total
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
          AND YEAR(BillingPeriodStart) = {year}
          AND MONTH(BillingPeriodStart) = {month}
    """).fetchone()[0]

    # Tax is separate from EffectiveCost
    tax = conn.execute(f"""
        SELECT COALESCE(SUM(BilledCost), 0) AS total
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Tax'
          AND YEAR(BillingPeriodStart) = {year}
          AND MONTH(BillingPeriodStart) = {month}
    """).fetchone()[0]

    # Credits reduce the invoice
    credits = conn.execute(f"""
        SELECT COALESCE(SUM(BilledCost), 0) AS total
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Credit'
          AND YEAR(BillingPeriodStart) = {year}
          AND MONTH(BillingPeriodStart) = {month}
    """).fetchone()[0]

    reconciled_total = allocated + tax + credits
    variance = abs(reconciled_total - invoice_total)
    variance_pct = variance / invoice_total * 100

    return {
        "allocated_usage": allocated,
        "tax": tax,
        "credits": credits,
        "reconciled_total": reconciled_total,
        "invoice_total": invoice_total,
        "variance": variance,
        "variance_pct": variance_pct,
        "reconciled": variance_pct < 1.0,  # < 1% variance is acceptable
    }
```

## 5. Architecture and working principles

```mermaid
graph TD
    BILLING["FOCUS billing export"]
    DIRECT["Direct cost\n(tagged by team)"]
    SHARED["Shared cost\n(platform, logging, monitoring)"]
    UNALLOC["Unallocated cost\n(untagged)"]
    ALLOC["Allocation engine\n(Python + DuckDB)"]
    REPORT["Team cost reports\n(showback / chargeback)"]
    FINANCE["Finance reconciliation\n(vs. invoice)"]

    BILLING --> DIRECT
    BILLING --> SHARED
    BILLING --> UNALLOC
    DIRECT --> ALLOC
    SHARED -->|"proportional split"| ALLOC
    UNALLOC -->|"separate line or spread"| ALLOC
    ALLOC --> REPORT
    ALLOC --> FINANCE

    style ALLOC fill:#e65100,color:#fff
    style FINANCE fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Intercom's showback journey:** Intercom (customer messaging platform) published their FinOps story. They started with zero cost visibility and introduced showback first — weekly Slack messages to each engineering team showing their cloud cost. No budget impact. Teams were surprised: several discovered they were running test environments at production scale 24/7. After 3 months of showback awareness, they moved to soft chargeback (teams set their own cloud budgets with guidance from FinOps). Cost per customer dropped 30% in 6 months. The lesson: showback creates the awareness that motivates the behaviour change that chargeback then locks in.

**The platform team fairness problem:** Brewbase's platform team runs the central EKS cluster, Prometheus stack, and Kafka cluster. At $45,000/month, the platform cost is 30% of total cloud spend. The first allocation approach — split platform cost evenly among 4 product teams ($11,250 each) — caused the analytics team to complain: they had the smallest workload but paid the same as the orders team. Switching to proportional allocation (each team pays their % of direct cost) resolved the dispute. The analytics team's allocation dropped from $11,250 to $4,500 (10% of direct cost). Fair allocation requires alignment with actual consumption patterns.

## 7. Knowledge check

1. Chargeback is NOT recommended when teams lack control over their infrastructure because:

   a) Finance systems cannot process chargebacks from engineering teams
   b) If a team is charged for costs they cannot control or reduce, chargeback creates resentment rather than incentive; a development team that shares a platform cluster has no control over the cluster's instance type or reserved capacity choices — holding them financially accountable for the cluster cost punishes them for decisions they did not make and cannot change; the prerequisite for effective chargeback is that the team can actually reduce the cost being charged to them: if they can rightsize their workloads, turn off non-production environments, choose cheaper services — chargeback works; if they cannot, it does not
   c) Chargeback requires legal agreements between teams that are expensive to maintain
   d) Cloud providers only support chargeback through enterprise support contracts

2. The proportional shared cost allocation method is preferred over even split because:

   a) Even split is more complex to implement in SQL
   b) Proportional allocation creates a natural incentive: teams that optimise their direct spend (reduce waste, rightsize instances) automatically pay less shared cost; under even split, a team that reduces their direct spend from $10,000 to $5,000 still pays the same shared cost as before; under proportional allocation, their shared cost also decreases because their proportion of total direct spend decreased; this alignment between direct optimisation effort and shared cost reduction reinforces FinOps behaviour; even split is appropriate only when shared infrastructure provides equal value regardless of team size
   c) Proportional allocation is required by the FOCUS specification for shared costs
   d) Cloud providers calculate shared costs proportionally, so the billing data already reflects this

3. Month-end reconciliation verifies that:

   a) The sum of team allocations equals the sum of team budgets
   b) The sum of all allocated cost (direct + shared + unallocated) plus tax minus credits equals the cloud provider invoice; without reconciliation, it is unknown whether the allocation model has gaps — missing line items, duplicate allocations, or incorrect ChargeCategory filters; a 1% variance on a $100,000/month bill is $1,000/month of cost that is allocated to the wrong team or not allocated at all; the reconciliation must match within 1% to close the books; common reconciliation failures: Purchase rows counted in both EffectiveCost and BilledCost; credits not subtracted; enterprise discount adjustments missing
   c) All team allocations match the agreed-upon percentages from the previous month
   d) Shared cost does not exceed 25% of total cloud spend

4. Unallocated cost (untagged resources) should be:

   a) Charged to the finance team since they own cost governance
   b) Reported separately as "unallocated" until tag coverage exceeds 95%, then spread proportionally; keeping unallocated cost visible creates pressure on engineering teams to tag their resources — if unallocated cost is hidden by absorbing it centrally, the tagging problem never gets fixed; reporting it separately makes the amount visible to leadership; once tagging coverage is high (95%+), the remaining unallocated cost (platform-level charges, data transfer without resource tags) can be spread proportionally without materially distorting team allocations; absorbing it centrally forever is the worst option — it hides a governance problem
   c) Divided equally among all teams since it cannot be attributed to any team
   d) Excluded from all team reports since it cannot be allocated

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Implement all three shared cost allocation methods (proportional, even, fixed) in Python using DuckDB queries against the sample FOCUS data from L03. For a team with the following direct costs — Platform: $12,000, Orders: $8,000, Payments: $5,000, Analytics: $3,000 — and shared costs of $7,000: calculate each team's total allocated cost under all three methods. Which method results in the lowest variance per team?
2. Write a complete month-end reconciliation script that: (a) loads a FOCUS Parquet store; (b) sums EffectiveCost for ChargeCategory = 'Usage'; (c) sums BilledCost for ChargeCategory = 'Tax' and 'Credit'; (d) compares the total to an input invoice amount; (e) flags any variance > 1%; (f) prints a reconciliation report showing each component.
3. Research how Datadog handles internal showback for their engineering teams (Datadog has published blog posts about their FinOps practice). What allocation method do they use for shared Kubernetes costs? How do they handle the problem of "noisy neighbour" workloads that consume disproportionate shared resources?

## 9. Lesson summary

Showback makes teams aware of their cloud cost without financial accountability; chargeback makes them financially responsible. Start with showback; introduce chargeback only when teams have both visibility and control. Shared infrastructure (20-40% of cloud spend) must be allocated using a defined method: proportional (scales with team activity, recommended default), even split (equal value to all teams), or fixed (pre-agreed percentages). Month-end reconciliation verifies that allocated cost plus tax minus credits equals the cloud invoice within 1%. Report unallocated cost separately to maintain pressure on tag coverage improvement.

## 10. Further learning

- [FinOps Foundation: Cost Allocation](https://www.finops.org/framework/capabilities/cost-allocation/)
- [Intercom's FinOps journey (Intercom Engineering Blog)](https://www.intercom.com/blog/engineering/)
- [AWS Cost and Usage Report shared cost allocation guide](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/con-bill-blended-rates.html)

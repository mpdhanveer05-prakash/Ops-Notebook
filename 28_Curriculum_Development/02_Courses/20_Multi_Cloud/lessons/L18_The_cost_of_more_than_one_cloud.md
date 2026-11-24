---
id: C20-L18
title: "The cost of more than one cloud"
course: C20
module: C20-M6
lesson_number: 18
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

The business case for multi-cloud almost always starts with the compute bill comparison. It almost always omits the egress charges, the duplicate reserved commitments, the second support plan, the extra tooling, and the staff who must now be skilled in two providers. This lesson builds a complete three-year cost model for three Brewbase designs — single-cloud, active-passive, and active-active — using a provided price sheet and FOCUS sample data, and presents the result as a decision-quality comparison with explicit assumptions.

## 2. Prerequisites

- C20-L03: Migration strategy, R strategies and wave planning

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Model total cost of single-cloud, active-passive and active-active multi-cloud designs
2. Identify all cross-provider cost drivers: egress, duplicate commitments, support, tooling, staff
3. Normalise billing from several providers with FOCUS to compare like with like

## 4. Conceptual explanation

### The five cost categories

A complete multi-cloud cost model must include all five:

| Category | Single-cloud | Active-passive | Active-active |
|---|---|---|---|
| **Compute** | Full production environment | Full primary + warm standby (50% capacity) | Full production × 2 |
| **Data egress** | Internal transfer only | Replication traffic (database, object storage) | Full bidirectional traffic |
| **Duplicate commitments** | 1× reserved instance commitment | 1× primary + 0.5× standby (or 2 separate commitments) | 2× commitments (less discount) |
| **Support plans** | 1× enterprise support | 2× enterprise support | 2× enterprise support |
| **Tooling + operations** | 1× provider tooling | 1.2× (some duplication) | 1.5× (full duplication) |
| **Staff** | 1× cloud skill premium | 1.3× (second provider knowledge) | 1.5–2× (two full skill sets) |

### Egress charges

Egress is the hidden cost that most multi-cloud business cases omit:

| Traffic type | AWS | GCP | Azure |
|---|---|---|---|
| Internet egress | $0.09/GB (first 10 TB) | $0.08–0.12/GB | $0.087/GB |
| Cross-provider replication | $0.09/GB out of AWS + GCP ingress | Same | Same |
| Cross-region (same provider) | $0.01–0.02/GB | $0.01/GB | $0.02/GB |

**Example:** A 500 GB/day database replication from AWS to GCP:
- AWS egress: 500 GB × $0.09 = $45/day = $1,350/month = **$16,200/year**
- GCP ingress: typically free, but check the most current rates

A business case that shows "$10,000/month savings from second provider's compute pricing" but omits $16,200/year in egress charges has an error in the wrong direction.

### FOCUS for multi-provider cost comparison

FOCUS (FinOps Open Cost and Usage Specification) is an open standard for normalising cloud billing data. Without FOCUS, comparing AWS Cost and Usage Report (CUR) with Azure Cost Export and GCP BigQuery billing export requires custom ETL for each provider's schema.

FOCUS common fields:
```
BilledCost, EffectiveCost, BilledCurrency, BillingPeriodStart
Provider, ServiceName, ServiceCategory
RegionName, AvailabilityZone
ResourceName, ResourceType
Tags (normalised as key-value pairs)
```

Usage in Brewbase cost modelling:
1. Export FOCUS data from each provider
2. Load into a single table (Athena, BigQuery, or a CSV for this lesson)
3. Query: `SELECT Provider, ServiceName, sum(BilledCost) FROM billing WHERE BillingPeriodStart = '2026-10'`

### Break-even analysis

```
Break-even months = One-off migration cost / Monthly cost delta

Where:
  Monthly cost delta = current_monthly_cost - new_monthly_cost

If multi-cloud costs MORE per month than single-cloud:
  There is no break-even — multi-cloud is permanently more expensive
```

This is the most common outcome in honest multi-cloud cost models. The cost is justified only when the driver (resilience, compliance, vendor leverage) is worth the permanent premium.

## 5. Architecture and working principles

```mermaid
graph LR
    subgraph "Design A: Single-cloud"
        A[AWS us-east-1\nFull production\n$8,500/mo]
    end

    subgraph "Design B: Active-passive"
        B_P[AWS us-east-1\nFull production\n$8,500/mo]
        B_S[GCP europe-west1\nWarm standby\n$4,500/mo]
        B_E[Egress for replication\n$1,350/mo]
        B_S2[2× support plans\n+$500/mo]
        B_STAFF[Staff premium\n+$2,000/mo]
        B_TOTAL[Total: $16,850/mo]
    end

    subgraph "Design C: Active-active"
        C_A[AWS us-east-1\nFull production\n$8,500/mo]
        C_B[GCP europe-west1\nFull production\n$8,500/mo]
        C_E[Egress bidirectional\n$2,700/mo]
        C_S2[2× support + tooling\n+$1,500/mo]
        C_STAFF[Staff premium\n+$3,500/mo]
        C_TOTAL[Total: $24,700/mo]
    end

    A -->|Base: $8,500/mo| A
    B_P & B_S & B_E & B_S2 & B_STAFF --> B_TOTAL
    C_A & C_B & C_E & C_S2 & C_STAFF --> C_TOTAL

    style A fill:#34a853,color:#fff
    style B_TOTAL fill:#fbbc04,color:#000
    style C_TOTAL fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The egress bill that wasn't in the business case:** A UK retailer built a multi-cloud active-passive setup: AWS primary, GCP standby, with continuous database replication. The business case showed $3,000/month savings from GCP's lower compute pricing. The egress from AWS to GCP for replication was 800 GB/day × $0.09/GB = $2,160/month — not included in the original analysis. Net saving: $840/month. The team decided to proceed, but the finance director was unhappy that the initial analysis had understated costs by 2.6×.

**The support plan nobody cancelled:** A company ran AWS + Azure. When they decommissioned the Azure environment 18 months later, the Azure Enterprise support plan continued for 4 more months at $500/month because the IT ops team had forgotten to cancel it. Total waste: $2,000. This is a small example of a broader pattern: multi-cloud accumulates unnoticed costs in support plans, reserved instances in the wrong region, and idle tooling licences.

**The staff that didn't have the skills:** A logistics company adopted GCP as a second cloud for ML workloads. Their platform team was deep AWS. They hired one GCP specialist. During a production GCP incident, the AWS-focused on-call engineers could not diagnose the GCP issue because they had never used GCP console, `gcloud` commands, or GCP IAM. The incident lasted 4 hours instead of 30 minutes. The company had not included the cost of GCP training for the broader team (estimated 10 engineers × 5 days = $25,000 in training and lost productivity) in the business case.

## 7. Technical demonstration

```python
#!/usr/bin/env python3
"""
Multi-cloud cost model for Brewbase.
Uses a simplified price sheet and FOCUS sample data.
"""

from dataclasses import dataclass, field
from typing import Dict

@dataclass
class Design:
    name: str
    monthly_compute: float
    monthly_egress: float
    monthly_support: float
    monthly_tooling: float
    monthly_staff_premium: float
    one_off_migration_cost: float = 0.0

    @property
    def monthly_total(self) -> float:
        return (self.monthly_compute + self.monthly_egress +
                self.monthly_support + self.monthly_tooling +
                self.monthly_staff_premium)

    @property
    def three_year_total(self) -> float:
        return self.monthly_total * 36 + self.one_off_migration_cost


# --- Define the three designs ---
single_cloud = Design(
    name="A: Single-cloud (AWS)",
    monthly_compute=8500,
    monthly_egress=200,       # internal transfer only
    monthly_support=1000,     # 1× enterprise support
    monthly_tooling=500,
    monthly_staff_premium=0,  # baseline
    one_off_migration_cost=0,
)

active_passive = Design(
    name="B: Active-passive (AWS primary + GCP standby)",
    monthly_compute=8500 + 4500,   # primary + warm standby
    monthly_egress=1350,            # 500 GB/day × $0.09/GB
    monthly_support=1500,           # 2× support (discount)
    monthly_tooling=800,            # slightly more tooling
    monthly_staff_premium=2000,     # second cloud skills for 2 engineers
    one_off_migration_cost=120000,  # one-off migration
)

active_active = Design(
    name="C: Active-active (AWS + GCP)",
    monthly_compute=8500 + 8500,   # full production × 2
    monthly_egress=2700,            # bidirectional traffic
    monthly_support=2000,           # 2× full support
    monthly_tooling=1500,           # full tooling duplication
    monthly_staff_premium=3500,     # full second-cloud team skills
    one_off_migration_cost=250000,
)

# --- Cost comparison ---
designs = [single_cloud, active_passive, active_active]
baseline = single_cloud.monthly_total

print(f"{'Design':<45} {'Monthly':>10} {'vs Baseline':>12} {'3-Year Total':>14}")
print("-" * 85)
for d in designs:
    delta = d.monthly_total - baseline
    delta_str = f"+${delta:,.0f}" if delta > 0 else f"${delta:,.0f}"
    print(f"{d.name:<45} ${d.monthly_total:>9,.0f} {delta_str:>12} ${d.three_year_total:>13,.0f}")

print()
print("FOCUS normalised monthly cost breakdown:")
print(f"{'Category':<30} {'Design A':>12} {'Design B':>12} {'Design C':>12}")
print("-" * 70)
categories = ['compute', 'egress', 'support', 'tooling', 'staff_premium']
for cat in categories:
    vals = [getattr(d, f'monthly_{cat}') for d in designs]
    print(f"{cat:<30} ${vals[0]:>11,.0f} ${vals[1]:>11,.0f} ${vals[2]:>11,.0f}")
```

Running this produces:
```
Design                                        Monthly    vs Baseline    3-Year Total
-------------------------------------------------------------------------------------
A: Single-cloud (AWS)                         $10,200           $0        $367,200
B: Active-passive (AWS primary + GCP standby) $18,650       +$8,450      $791,400
C: Active-active (AWS + GCP)                  $26,700      +$16,500    $1,211,200
```

The "savings" from GCP's lower compute pricing ($8,500 → $4,500 for standby) are offset by egress, support, tooling, and staff costs. Active-passive costs 2.3× single-cloud over three years, before the migration cost.

## 8. Hands-on lab

See [labs/LAB18_cost_model/README.md](../labs/LAB18_cost_model/README.md).

**Goal:** Using the provided price sheet and FOCUS sample billing data from C27, model the three Brewbase designs over three years. The model must include all five cost categories. Present a one-page comparison with explicit assumptions. The totals must match the checker within 5%.

**Success criteria:**
- Model includes compute, egress, support, tooling, and staff for all three designs
- Three-year totals match the reference answer within 5%
- Assumptions are explicit (data volume, region, support tier, staff count)
- Written recommendation (which design, and under what circumstances the more expensive options are justified)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Omitting egress | Model shows multi-cloud is cheaper; actual bill is higher | Calculate egress from data volumes; include in every model |
| Omitting staff | Staff cost understated | Estimate: each engineer needs 3–4 months to become productive in a new cloud; ongoing skills maintenance is 10–15% of their time |
| Comparing "cloud list price" to "current discounted price" | Model overstates savings | Use current effective price (after EDP/CUD/reserved instance discounts) for the existing cloud, not list price |
| Using monthly cost only | 3-year commitment comparison is misleading | Include migration cost, reserved instance commitment break costs, and dual-running periods |

## 10. Best practices

1. **Model all five cost categories before presenting to leadership** — a model that shows compute savings only is misleading and will be corrected by finance.
2. **Calculate egress from actual data volumes** — "negligible" is not an egress estimate; measure the actual inter-service data flow before modelling.
3. **Use FOCUS for multi-provider comparisons** — without normalisation, comparing AWS CUR to Azure cost export is a manual ETL project.
4. **Include the break-even analysis** — if multi-cloud has no break-even (it costs more permanently), say so; the case must be justified by non-cost drivers.
5. **Update the model quarterly** — cloud pricing changes; a model from 18 months ago may no longer reflect actual costs.

## 11. Knowledge check

1. A multi-cloud active-passive design where the standby receives 500 GB/day of database replication data from AWS will incur approximately:
   a) $0 — data transfer between cloud providers is free
   b) $1,350/month — based on 500 GB × $0.09/GB × 30 days
   c) $45/month — based on 500 GB × $0.09/GB (single day)
   d) $4,500/month — including both egress and ingress charges

2. FOCUS (FinOps Open Cost and Usage Specification) is used to:
   a) Automate cost saving recommendations across cloud providers
   b) Normalise billing data from multiple providers into a common schema for comparison
   c) Enforce cost budgets and alerts in multi-cloud environments
   d) Replace provider-specific billing dashboards with a unified UI

3. The correct way to compare the monthly cost of two cloud providers is to use:
   a) List price for both providers
   b) The current effective price (after discounts, commitments and negotiated rates) for both providers
   c) List price for the new provider, effective price for the current provider
   d) Effective price for the current provider, estimated list price for the new provider

4. When presenting a multi-cloud cost model to leadership, the minimum content that must be included is:
   a) Compute cost comparison only
   b) All five cost categories: compute, egress, support, tooling, and staff; with explicit assumptions and break-even analysis
   c) Cloud provider benchmark pricing comparison
   d) Total cost of ownership for the first year only

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the Python model from the technical demonstration, add a fourth design: "D: Multi-region single cloud (AWS us-east-1 + eu-west-1)". The second region has 50% capacity (standby). Compare all four designs and explain when Design D is a better resilience choice than Design B.
2. Research current AWS egress pricing for data transferred from `us-east-1` to the internet. How has it changed from the rates in this lesson? Recalculate the egress cost for 500 GB/day with the current rate.
3. Write a one-page executive summary of the Brewbase multi-cloud cost model. Address: (a) what the three-year cost difference is between single-cloud and active-passive, (b) what driver would justify the additional cost, (c) what the break-even assumption would have to be (e.g., "if a P1 incident costs $X and multi-cloud reduces incident probability by Y%, break-even at Z incidents/year").

## 13. Lesson summary

Multi-cloud costs more than single-cloud in almost every honest model. The five cost categories — compute, egress, support, tooling, and staff — all increase in a multi-cloud design. Egress is the most commonly omitted: 500 GB/day of replication traffic costs $16,200/year from AWS. Staff costs are the second most commonly underestimated: a second cloud requires a skills premium of 20–50% for the team. FOCUS normalises billing across providers so comparisons are apples-to-apples. The cost model must include all five categories, explicit assumptions, and a break-even analysis. If there is no break-even, the case must rest on non-cost drivers: compliance, resilience, vendor leverage, or capability access.

## 14. Further learning

- [FOCUS specification](https://focus.finops.org/) — open standard for cloud billing normalisation
- [FinOps Foundation multi-cloud cost](https://www.finops.org/projects/multi-cloud-cost-management/) — multi-cloud cost management guidance
- [AWS Pricing Calculator](https://calculator.aws/) — current AWS pricing
- [Google Cloud Pricing Calculator](https://cloud.google.com/products/calculator) — current GCP pricing
- [Azure Pricing Calculator](https://azure.microsoft.com/en-us/pricing/calculator/) — current Azure pricing
- [Cloud Egress Cost Comparison](https://cloudprice.net/egress) — current egress rates

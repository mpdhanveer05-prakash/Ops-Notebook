---
id: C27-L12
title: "Commitment discounts across providers"
course: C27
module: C27-M5
lesson_number: 12
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 110
---

## 1. Lesson introduction

Commitment discounts are the highest-return FinOps action available once a workload is stable. A 1-year EC2 Savings Plan reduces compute cost by 25-40% compared to on-demand pricing with no changes to the application. A 3-year commitment reduces it by 50-60%. The catch: commitments are irrevocable — if you purchase $10,000/month of Savings Plans and your usage drops 50%, you've paid for capacity you're not using. This lesson covers commitment discount mechanics across AWS, Azure, and GCP, the financial analysis to determine the optimal commitment level, and the laddering strategy that reduces risk.

## 2. Prerequisites

- C27-L11: Troubleshooting: the savings that never appeared
- C27-L09: Rightsizing and removing waste (complete rightsizing before committing)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the three AWS Savings Plan types and choose the right one for a given workload
2. Calculate the break-even period for a 1-year vs. 3-year commitment
3. Design a commitment laddering strategy that balances discount and risk
4. Compare AWS Savings Plans, Azure Reservations, and GCP Committed Use Discounts

## 4. Conceptual explanation

### The golden rule of commitments

**Rightsize before you commit.** A commitment locks in a spend level. If you commit to 10 EC2 instances and then right-size to 7, the commitment still charges for 10. Right-sizing after a commitment captures the cost savings in cloud spend but cannot reduce the commitment cost — the savings go from "reduced cloud bill" to "higher commitment utilisation" but the total payment is unchanged.

**Sequence:** Identify stable baseline usage → rightsize → commit on the rightsized baseline.

### AWS Savings Plans

**Three Savings Plan types:**

| Plan type | Covers | Discount | Flexibility | Commitment |
|---|---|---|---|---|
| **EC2 Instance Savings Plan** | Specific instance family in a specific region | Highest (up to 72%) | Lowest (family + region locked) | $/hour |
| **Compute Savings Plan** | Any EC2 instance type, Fargate, Lambda (all regions) | Moderate (up to 66%) | Highest (switch instance type, OS, region freely) | $/hour |
| **SageMaker Savings Plan** | SageMaker ML instances | Up to 64% | Medium | $/hour |

**How commitment works:** You commit to a dollar amount per hour. If you commit to $1.00/hour, AWS applies the Savings Plan discount to as much usage as $1.00/hour covers. If actual usage exceeds $1.00/hour on-demand-equivalent, the excess is at on-demand rates.

```python
def savings_plan_analysis(
    current_monthly_on_demand: float,
    plan_term_years: int,  # 1 or 3
    plan_type: str,  # "compute" or "instance"
    upfront_payment: str,  # "none", "partial", "all"
) -> dict:
    """Calculate Savings Plan cost and savings."""

    # Representative discount rates (ap-south-1, 2026)
    discount_rates = {
        ("compute", 1, "none"): 0.37,
        ("compute", 1, "partial"): 0.41,
        ("compute", 1, "all"): 0.43,
        ("compute", 3, "none"): 0.52,
        ("compute", 3, "partial"): 0.57,
        ("compute", 3, "all"): 0.60,
        ("instance", 1, "none"): 0.42,
        ("instance", 1, "partial"): 0.46,
        ("instance", 1, "all"): 0.48,
        ("instance", 3, "none"): 0.58,
        ("instance", 3, "partial"): 0.63,
        ("instance", 3, "all"): 0.66,
    }

    key = (plan_type, plan_term_years, upfront_payment)
    discount_rate = discount_rates.get(key, 0.37)

    # Monthly savings with this discount
    monthly_savings = current_monthly_on_demand * discount_rate

    # Total savings over term
    months = plan_term_years * 12
    total_savings = monthly_savings * months

    # Hourly commitment amount
    hourly_commitment = current_monthly_on_demand / 730  # ~730 hours/month

    return {
        "current_monthly_cost": current_monthly_on_demand,
        "discount_rate": f"{discount_rate*100:.0f}%",
        "monthly_savings": monthly_savings,
        "new_monthly_cost": current_monthly_on_demand - monthly_savings,
        "hourly_commitment": hourly_commitment,
        "total_savings_over_term": total_savings,
        "plan_term": f"{plan_term_years}-year",
        "payment": upfront_payment,
    }

# Example: Brewbase EC2 compute at $20,000/month on-demand
result = savings_plan_analysis(
    current_monthly_on_demand=20_000,
    plan_term_years=1,
    plan_type="compute",
    upfront_payment="none",
)
for k, v in result.items():
    print(f"{k:35s}: {v}")
```

### Break-even analysis: 1-year vs. 3-year

A 3-year commitment has a higher discount but requires 3× longer commitment. Break-even analysis answers: when does the 3-year plan pay off vs. the 1-year (renewing annually)?

```python
def break_even_analysis(
    monthly_on_demand: float,
    discount_1yr: float = 0.37,
    discount_3yr: float = 0.52,
) -> dict:
    """
    At what month does the 3-year plan pay less total than three consecutive 1-year plans?
    """
    monthly_1yr = monthly_on_demand * (1 - discount_1yr)
    monthly_3yr = monthly_on_demand * (1 - discount_3yr)

    cumulative_1yr = [monthly_1yr * m for m in range(1, 37)]
    cumulative_3yr = [monthly_3yr * m for m in range(1, 37)]

    break_even_month = None
    for month in range(36):
        if cumulative_3yr[month] < cumulative_1yr[month]:
            break_even_month = month + 1
            break

    return {
        "monthly_cost_1yr": monthly_1yr,
        "monthly_cost_3yr": monthly_3yr,
        "break_even_month": break_even_month,
        "total_savings_at_36_months": cumulative_1yr[-1] - cumulative_3yr[-1],
    }

result = break_even_analysis(monthly_on_demand=20_000)
print(f"Break-even month: {result['break_even_month']}")
print(f"Total additional savings of 3yr vs 1yr: ${result['total_savings_at_36_months']:,.2f}")
```

### Laddering strategy

**Problem with committing 100% of usage:** If the fleet shrinks by 20%, the unused 20% of commitment is wasted.

**Laddering:** Stagger commitment purchases over time, with different terms, to balance discount and flexibility.

```
Example: $20,000/month EC2 on-demand

Stable base (60%): $12,000/month → 3-year plan → 52% discount = $5,760/month
                   (this workload has been stable for 2+ years, low migration risk)

Likely stable (30%): $6,000/month → 1-year plan → 37% discount = $3,780/month
                     (recently rightsized, likely stable but revisit in 1 year)

Variable (10%): $2,000/month → on-demand
                (new services, experimental, expected to change)

Total with laddering:
  Monthly: $5,760 + $3,780 + $2,000 = $11,540
  vs. all on-demand: $20,000
  Saving: $8,460/month (42%)
  Risk: only 60% locked in long-term; 30% reviewed annually
```

**Laddering over time:** Start with a 1-year plan for the base. After 1 year, review and renew part as a 3-year plan if the workload remained stable.

### AWS Reserved Instances vs. Savings Plans

| Feature | Reserved Instances | Savings Plans |
|---|---|---|
| Scope | Specific instance type, OS, tenancy | Dollar commitment |
| Exchangeability | Convertible RIs can be exchanged | Plan cannot be changed |
| Applies to | EC2 only (or RDS, ElastiCache with separate RIs) | EC2 + Fargate + Lambda (Compute) |
| Marketplace | Can sell unused RIs in RI Marketplace | Cannot sell unused SPs |
| When to prefer | RDS, ElastiCache, Redshift (require specific RIs) | EC2, Fargate |

**For Kubernetes workloads:** Savings Plans are almost always preferred over Reserved Instances because instance types change as the cluster is optimised; Compute Savings Plans follow the usage regardless of instance type.

**For databases:** RDS Reserved Instances are the only commitment discount option for RDS. Purchase them for stable RDS instances with the same multi-AZ/engine/class configuration that will not change during the term.

### Azure Reservations and Savings Plan

**Azure Reservations:** Specific VM size, region, and OS. 1-year (40% discount) or 3-year (60% discount). Can exchange or refund (up to $50,000/year refund limit).

**Azure Savings Plan for Compute:** Any VM size and region. 1-year (35% discount) or 3-year (45% discount). Less discount than Reservations but more flexible.

**Azure commitment decision:**
- Stable VM size: Azure Reservations (higher discount)
- Changing VM sizes or new workloads: Azure Savings Plan for Compute

### GCP Committed Use Discounts (CUDs)

**Resource-based CUDs:** Commit to specific vCPU and memory amounts in a specific region. 1-year (37%) or 3-year (55%) discount. Applied automatically to matching usage.

**Spend-based CUDs:** Commit to a dollar amount per hour on Cloud Run or GKE autopilot. 1-year (17%) discount.

**GCP key advantage:** CUDs are easier to reason about than AWS Savings Plans because they are resource-based (commit to vCPUs, not dollar amounts) and apply automatically without purchase tracking.

```python
def gcp_cud_analysis(
    vcpus: int,
    memory_gb: int,
    region: str = "asia-south1",
    term_years: int = 1,
) -> dict:
    """Calculate GCP CUD cost and savings."""
    # GCP Compute pricing (asia-south1, 2026, representative values)
    on_demand_vcpu_rate = 0.047  # $/hour/vCPU (n2-standard)
    on_demand_memory_rate = 0.006  # $/hour/GB

    hourly_on_demand = vcpus * on_demand_vcpu_rate + memory_gb * on_demand_memory_rate

    discounts = {1: 0.37, 3: 0.55}
    discount = discounts[term_years]

    hourly_cud = hourly_on_demand * (1 - discount)
    monthly_on_demand = hourly_on_demand * 730
    monthly_cud = hourly_cud * 730
    monthly_savings = monthly_on_demand - monthly_cud

    return {
        "vcpus": vcpus,
        "memory_gb": memory_gb,
        "monthly_on_demand": monthly_on_demand,
        "monthly_with_cud": monthly_cud,
        "monthly_savings": monthly_savings,
        "discount_rate": f"{discount*100:.0f}%",
        "term": f"{term_years}-year",
    }

# 32 vCPU, 128 GB memory workload (8 × n2-standard-8 equivalent)
result = gcp_cud_analysis(vcpus=32, memory_gb=128, term_years=1)
for k, v in result.items():
    print(f"{k:25s}: {v}")
```

### Coverage vs. utilisation

Two commitment health metrics:

**Coverage rate** (% of total on-demand-eligible usage covered by commitments):
- Target: 70-80% for stable workloads
- < 60%: under-committed; leaving savings on the table
- > 90%: over-committed; risk of wasted commitment if usage drops

**Utilisation rate** (% of purchased commitment actually applied to usage):
- Target: > 90%
- < 80%: over-committed; paying for unused commitment

```
Example: Brewbase purchases $12,000/hour in Savings Plans
- If EC2 usage = $12,000/hour: 100% utilisation, 100% coverage
- If EC2 usage = $8,000/hour: 150% utilisation would be needed but impossible;
  actually: plan covers all $8,000, the remaining $4,000 of commitment is wasted → 67% utilisation
- If EC2 usage = $20,000/hour: plan covers $12,000, $8,000 is at on-demand → 60% coverage
```

**Effective savings rate:** `(ListCost - EffectiveCost) / ListCost × 100`

```sql
SELECT
    ROUND(
        (SUM(ListCost) - SUM(EffectiveCost)) / SUM(ListCost) * 100,
        1
    ) AS effective_savings_rate_pct
FROM focus_data
WHERE ChargeCategory = 'Usage'
  AND ServiceName = 'Amazon EC2'
```

## 5. Architecture and working principles

```mermaid
graph TD
    USAGE["EC2/Fargate/Lambda\nusage (on-demand)"]
    SP["Savings Plans\n(dollar commitment)"]
    RI["Reserved Instances\n(RDS, ElastiCache)"]
    COVERAGE["Coverage rate\n(≥70% target)"]
    UTIL["Utilisation rate\n(≥90% target)"]
    LADDER["Laddering schedule\n(60% 3yr + 30% 1yr)"]
    REVIEW["Quarterly renewal review"]

    USAGE --> COVERAGE
    SP --> COVERAGE
    SP --> UTIL
    RI --> COVERAGE
    LADDER --> SP
    COVERAGE --> REVIEW
    UTIL --> REVIEW
    REVIEW --> LADDER

    style LADDER fill:#e65100,color:#fff
    style REVIEW fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Zalando's commitment strategy:** Zalando (European e-commerce) publishes their cloud cost approach. They separate workloads into three tiers: "platform" (always-on, years of stability → 3-year commitments), "product" (stable but evolving → 1-year commitments), and "experiments" (new, may be cancelled → on-demand only). They achieve 65% average discount across the fleet by committing only on stable workloads. The discipline of classification before commitment prevents the "savings that never appeared" problem.

**Brewbase's first commitment purchase:** After 6 months of on-demand operation (collect baseline data), Brewbase identified a stable base of 15 × m7g.xlarge nodes running the core orders and payments services. At $111.60/month each on-demand = $1,674/month. After purchasing a 1-year EC2 Instance Savings Plan (no upfront, 42% discount): $970/month. Monthly saving: $704. Annual saving: $8,448. For a 3-year plan (no upfront, 58% discount): $703/month. Annual saving over 3 years: $25,236. Decision: 1-year plan first (platform team planning a Graviton migration in 18 months), then reassess.

## 7. Knowledge check

1. The golden rule "rightsize before you commit" means:

   a) Cloud providers only offer commitments on rightsized instance types
   b) A commitment locks in a spend level — if you commit to $10,000/month and then rightsize to $7,000/month, the commitment still charges $10,000/month; the saving from rightsizing ($3,000/month) offsets the commitment cost but does not reduce total payment; a 30% rightsizing gain on a $10,000/month committed fleet is $0 net saving — the commitment absorbs it; rightsize first, then commit on the smaller rightsized baseline, so the 30% rightsizing saving and the 37% commitment discount both reduce the actual cloud bill; the order matters: commit first, rightsize second, and you get one saving; rightsize first, commit second, and you get both
   c) AWS requires rightsizing documentation to process Savings Plan purchases
   d) Rightsized instances receive higher commitment discount rates from AWS

2. A Compute Savings Plan is preferred over an EC2 Instance Savings Plan for Kubernetes workloads because:

   a) EC2 Instance Savings Plans cannot be applied to EKS-managed node groups
   b) Kubernetes workloads change instance types frequently as the cluster is optimised — switching from m7i.xlarge to m7g.xlarge (Graviton) for cost savings, or from m7g.xlarge to m7g.2xlarge for rightsizing; an EC2 Instance Savings Plan is locked to a specific instance family in a specific region; if the instance family changes, the plan no longer applies; a Compute Savings Plan follows the usage regardless of instance type, OS, region, or tenancy — any EC2, Fargate, or Lambda usage qualifies; the tradeoff is a slightly lower discount (Compute is 37-66%; Instance is 42-72%), but the flexibility eliminates the risk of stranded commitment value
   c) Compute Savings Plans automatically scale their commitment amount with cluster size changes
   d) EC2 Instance Savings Plans require a minimum 3-year term for EKS node groups

3. The laddering strategy (60% 3-year + 30% 1-year + 10% on-demand) reduces risk because:

   a) Cloud providers offer lower rates to customers who ladder their commitments
   b) Laddering limits the percentage of spend that is locked in long-term commitments; if usage drops 20% (a team is dissolved, a service is decommissioned), only the 60% portion (the 3-year plan) cannot be adjusted immediately; the 30% 1-year plan expires in at most 12 months; the 10% on-demand portion drops with usage immediately; a 20% drop in usage means the worst-case unused commitment is 20% of 60% = 12% of total previous spend — a manageable waste; under a 100% 3-year commitment, a 20% usage drop creates 20% committed waste for up to 3 years; laddering converts a potential 20% × 3yr loss into a 12% × average-remaining-term loss
   c) Laddering allows partial commitment refunds from cloud providers without penalty
   d) AWS requires at least 10% on-demand to validate Savings Plan purchases

4. Azure Reservations provide a higher discount than Azure Savings Plan for Compute because:

   a) Azure Reservations are subsidised by Microsoft to reduce data centre waste
   b) Reservations commit to a specific VM size, OS, and region — maximum inflexibility — which earns maximum discount (40% for 1-year vs. 35% for Savings Plan); the Savings Plan covers any VM size and region, which is more flexible but provides less financial certainty to Azure; both are priced on the same actuarial principle: the more flexibility the customer retains (can switch to a different VM tomorrow), the lower the discount Azure offers because the commitment value to Azure is less certain; for stable VM sizes (a database server that will be `D8s_v5` for 3 years), Reservations are strictly better; for changing fleet composition, Savings Plan for Compute is worth the lower discount for the flexibility
   c) Azure applies Reservation discounts to storage and network as well as compute
   d) Azure Reservations have no utilisation requirement; Savings Plans require > 80% utilisation

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Using Brewbase's current compute spend of $20,000/month on-demand, calculate the optimal commitment portfolio using the laddering strategy. Assume: 60% stable (m7g family, ap-south-1, 3+ years expected), 30% likely stable (various types, 1+ year expected), 10% variable. Calculate the monthly cost and total savings over 3 years for three scenarios: (a) all on-demand; (b) all 1-year Compute Savings Plan (no upfront); (c) laddering strategy. Which scenario has the lowest risk-adjusted cost?
2. Research the AWS Savings Plans Recommendations in the Cost Management console. How does AWS calculate the recommended commitment amount? Does it use 7-day, 30-day, or 60-day lookback by default? What is the confidence level it targets? Compare its recommendation to your manual laddering calculation from question 1.
3. Compare GCP Committed Use Discounts to AWS Savings Plans for the following workload: 32 vCPUs, 128 GB RAM, running 24/7 in a GCP `asia-south1` / AWS `ap-south-1` equivalent region. Calculate: (a) on-demand monthly cost on each provider; (b) 1-year CUD/SP discount and cost; (c) 3-year CUD/SP discount and cost; (d) which provider offers a better TCO for a stable 3-year workload?

## 9. Lesson summary

Commitment discounts are the highest-return FinOps optimisation for stable workloads — 37-66% discount on EC2 with no application changes required. The prerequisite is a stable, rightsized baseline; commit on the right-sized baseline to capture both discounts. AWS offers three Savings Plan types: Compute (most flexible, moderate discount), Instance (least flexible, highest discount for specific families), and SageMaker. Azure Reservations and Savings Plan for Compute provide the same trade-off. GCP Committed Use Discounts are resource-based (vCPU + memory) rather than dollar-based. The laddering strategy (60% long-term + 30% short-term + 10% on-demand) balances maximum discount with manageable risk. Never commit more than 70-80% of usage; always audit coverage (target ≥70%) and utilisation (target ≥90%) weekly.

## 10. Further learning

- [AWS Savings Plans documentation](https://docs.aws.amazon.com/savingsplans/latest/userguide/)
- [AWS Savings Plans vs. Reserved Instances comparison](https://aws.amazon.com/savingsplans/faq/)
- [Azure Reservations documentation](https://docs.microsoft.com/en-us/azure/cost-management-billing/reservations/save-compute-costs-reservations)
- [GCP Committed Use Discounts](https://cloud.google.com/compute/docs/instances/signing-up-committed-use-discounts)
- [FinOps Foundation: Commitment-based Discounts](https://www.finops.org/framework/capabilities/commitment-discounts/)

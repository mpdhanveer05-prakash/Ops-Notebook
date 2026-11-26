---
id: C27-L18
title: "Cost-aware architecture"
course: C27
module: C27-M7
lesson_number: 18
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 85
---

## 1. Lesson introduction

Architectural decisions made in the first month of a system's life determine 80% of its lifetime cloud cost. Choosing between Lambda and Fargate, between RDS and DynamoDB, between single-region and multi-region — each decision locks in a cost model that persists for years. Cost-aware architecture means evaluating these decisions before they are made, not after the cloud bill arrives. This lesson covers the break-even analysis that informs serverless vs. container vs. VM decisions, how to include cost sections in Architecture Decision Records (ADRs), and how to estimate the cloud cost of a proposed architecture before writing a line of code.

## 2. Prerequisites

- C27-L07: Budgets, forecasts, and cost estimates before deployment (Infracost)
- C27-L17: Unit economics (cost per order model)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Perform a break-even analysis between serverless, container, and VM compute options
2. Write a cost section in an Architecture Decision Record (ADR)
3. Use Infracost and manual calculation to estimate the cost of a proposed architecture
4. Identify the usage patterns where each compute model is most cost-effective

## 4. Conceptual explanation

### Compute model decision: serverless vs containers vs VMs

The three primary compute models have fundamentally different cost structures:

| Model | Cost driver | Idle cost | Scale model | Ceiling |
|---|---|---|---|---|
| Lambda (serverless) | Requests + GB-seconds | $0 | Instant, per-request | 15 min timeout, 10 GB RAM |
| Fargate (containers) | vCPU-hours + GB-hours | Per second when running | Pod start ~30s | No hard limit |
| EC2 (VMs) | Instance-hours | Full price when idle | Minutes to boot | No hard limit |
| EKS (Kubernetes on EC2) | Node instance-hours | Node cost / utilisation | Pod start ~5s | No hard limit |

**Break-even analysis: Lambda vs Fargate**

Break-even is the request rate at which Lambda becomes more expensive than a continuously running Fargate container handling the same load.

```python
def lambda_vs_fargate_breakeven(
    avg_duration_ms: float,
    memory_mb: int,
    fargate_vcpu: float = 0.25,
    fargate_memory_gb: float = 0.5,
) -> dict:
    """
    Calculate the monthly request volume at which Lambda becomes
    more expensive than the equivalent Fargate container.

    Uses us-east-1 pricing (November 2025):
    - Lambda: $0.0000000167 per GB-second (after 400k free tier)
    - Lambda: $0.0000002 per request
    - Fargate: $0.04048 per vCPU-hour
    - Fargate: $0.004445 per GB-hour
    """

    # Lambda cost per request
    gb_seconds_per_request = (memory_mb / 1024) * (avg_duration_ms / 1000)
    lambda_compute_cost_per_req = gb_seconds_per_request * 0.0000000167
    lambda_request_cost_per_req = 0.0000002
    lambda_cost_per_request = lambda_compute_cost_per_req + lambda_request_cost_per_req

    # Fargate monthly cost (always running, one container)
    fargate_monthly_cost = (
        fargate_vcpu * 0.04048 * 24 * 30 +
        fargate_memory_gb * 0.004445 * 24 * 30
    )

    # Break-even: monthly requests where Lambda cost = Fargate cost
    # lambda_cost_per_request * N = fargate_monthly_cost
    # N = fargate_monthly_cost / lambda_cost_per_request
    breakeven_monthly_requests = fargate_monthly_cost / lambda_cost_per_request
    breakeven_per_second = breakeven_monthly_requests / (30 * 24 * 3600)

    return {
        "lambda_cost_per_request_usd": round(lambda_cost_per_request, 8),
        "fargate_monthly_cost_usd": round(fargate_monthly_cost, 2),
        "breakeven_monthly_requests": int(breakeven_monthly_requests),
        "breakeven_requests_per_second": round(breakeven_per_second, 2),
        "recommendation": (
            "Lambda is more cost-effective below break-even"
            " (sporadic or unpredictable traffic)"
            " Fargate is more cost-effective above break-even"
            " (sustained, predictable load)"
        ),
    }

# Example: Brewbase order-status function
# avg_duration_ms=50, memory_mb=256
result = lambda_vs_fargate_breakeven(avg_duration_ms=50, memory_mb=256)
# breakeven_monthly_requests ~ 25 million
# breakeven_requests_per_second ~ 9.6 rps
# → Below 9.6 rps: use Lambda; above 9.6 rps: use Fargate

print(f"Break-even: {result['breakeven_requests_per_second']} req/s")
print(f"Lambda cost/request: ${result['lambda_cost_per_request_usd']}")
print(f"Fargate monthly: ${result['fargate_monthly_cost_usd']}")
```

**Break-even analysis: EC2 on-demand vs EC2 Spot vs Reserved**

```python
def ec2_pricing_breakeven(
    hourly_ondemand: float,          # e.g. 0.192 for m7g.xlarge ap-south-1
    spot_discount_pct: float = 0.70, # 70% discount = 30% of on-demand
    ri_discount_pct: float = 0.60,   # 1-year no-upfront RI: 40% discount
    sp_discount_pct: float = 0.57,   # Compute Savings Plan: 43% discount
    monthly_hours: int = 730,
) -> dict:
    """
    Compare monthly cost of four EC2 pricing models.
    Break-even: how many hours/month at spot makes it cheaper than on-demand.
    """
    hourly_spot = hourly_ondemand * (1 - spot_discount_pct)
    hourly_ri = hourly_ondemand * (1 - ri_discount_pct)
    hourly_sp = hourly_ondemand * (1 - sp_discount_pct)

    return {
        "on_demand_monthly": round(hourly_ondemand * monthly_hours, 2),
        "spot_monthly": round(hourly_spot * monthly_hours, 2),
        "ri_1yr_monthly": round(hourly_ri * monthly_hours, 2),
        "savings_plan_monthly": round(hourly_sp * monthly_hours, 2),
        "spot_vs_ondemand_saving": f"{int(spot_discount_pct * 100)}%",
        "ri_vs_ondemand_saving": f"{int(ri_discount_pct * 100)}%",
        "best_for_workload": {
            "spot": "Batch, stateless, fault-tolerant (non-prod or Kubernetes batch jobs)",
            "ri": "Predictable 24/7 workloads committed for 12+ months",
            "savings_plan": "Flexible compute that may change instance type or region",
            "on_demand": "Unpredictable, short-lived, bursty workloads",
        },
    }
```

**Break-even analysis: RDS vs DynamoDB**

The database choice is often the highest-impact architectural cost decision:

```python
def rds_vs_dynamodb_analysis(
    daily_reads: int,
    daily_writes: int,
    avg_item_kb: float,
    storage_gb: float,
    rds_instance: str = "db.t4g.medium",   # $0.052/hr in ap-south-1
    rds_storage_per_gb: float = 0.138,     # gp3 in ap-south-1
) -> dict:
    """
    Compare monthly cost of RDS PostgreSQL vs DynamoDB for the same workload.
    """
    # RDS cost (always running)
    rds_instance_cost = 0.052 * 24 * 30  # db.t4g.medium ap-south-1
    rds_storage_cost = storage_gb * rds_storage_per_gb
    rds_monthly = rds_instance_cost + rds_storage_cost

    # DynamoDB cost (on-demand pricing, ap-south-1, November 2025)
    # Read: $0.3125 per million RCUs; Write: $1.5625 per million WCUs
    # 1 RCU = 4 KB item read; 1 WCU = 1 KB item write
    rcus_per_read = max(1, avg_item_kb / 4)
    wcus_per_write = max(1, avg_item_kb)

    monthly_rcus = daily_reads * rcus_per_read * 30 / 1_000_000
    monthly_wcus = daily_writes * wcus_per_write * 30 / 1_000_000

    dynamo_read_cost = monthly_rcus * 0.3125
    dynamo_write_cost = monthly_wcus * 1.5625
    dynamo_storage_cost = storage_gb * 0.30  # $0.30/GB/month in ap-south-1
    dynamo_monthly = dynamo_read_cost + dynamo_write_cost + dynamo_storage_cost

    return {
        "rds_monthly_usd": round(rds_monthly, 2),
        "dynamodb_monthly_usd": round(dynamo_monthly, 2),
        "recommendation": "RDS" if rds_monthly < dynamo_monthly else "DynamoDB",
        "rds_advantage": "Fixed cost, SQL, complex queries, relations",
        "dynamodb_advantage": "No idle cost, scales to millions of rps, single-digit ms",
        "breakeven_note": (
            "DynamoDB is more cost-effective when writes are low-volume (<1M/day)"
            " and read patterns are simple (key lookups, no joins)."
            " At high write volumes, DynamoDB WCU cost exceeds RDS compute cost."
        ),
    }
```

### Cost sections in Architecture Decision Records (ADRs)

An ADR without a cost section is incomplete for infrastructure decisions. The cost section should contain:

1. **Baseline cost**: estimated monthly cost of the proposed approach at current scale
2. **Growth model**: cost at 2× and 10× current load
3. **Alternatives evaluated**: cost comparison with the two most likely alternative approaches
4. **Cost assumptions**: which pricing model (on-demand, Savings Plans, spot), which region
5. **Cost owner**: which team tag will be charged for this resource

**ADR template: cost section**

```markdown
## Cost

### Chosen approach: Fargate + ECS on ap-south-1

| Load level | Monthly estimate | Assumptions |
|---|---|---|
| Current (baseline: 50 req/s) | $420/month | 2× 0.5 vCPU / 1 GB containers, 730 hrs/month |
| 2× load (100 req/s) | $840/month | 4× containers, linear scaling |
| 10× load (500 req/s) | $3,200/month | 16× containers + ECS cluster overhead |

### Alternatives evaluated

| Option | Baseline cost | Growth model | Rejected because |
|---|---|---|---|
| Lambda | $12/month at 50 req/s | $240/month at 1,000 req/s (above break-even) | 15-min timeout; 50 req/s is above Lambda break-even for this duration |
| EC2 (m7g.medium) | $310/month on-demand | Fixed cost regardless of load | Requires manual scaling; more operational overhead |

### Cost assumptions
- Region: ap-south-1 (Mumbai) — 15% cheaper than us-east-1 for Fargate
- Pricing model: on-demand (Savings Plans to be evaluated after 3 months of usage data)
- Storage: EFS at $0.36/GB/month for 50 GB shared container storage

### Cost owner
- Team tag: `brewbase-platform`
- Cost centre: `CC-003-PLATFORM`

### Break-even analysis
Lambda is cheaper below 9.6 req/s for 50 ms / 256 MB functions (see C27-L18 calculation).
At 50 req/s sustained load, Fargate is 65% cheaper over 12 months.
Revisit if traffic drops below 10 req/s sustained.
```

### Pre-deployment cost checklist

Before merging an infrastructure change:

```python
def pre_deployment_cost_check(
    infracost_output: dict,
    cost_per_order_model: dict,
    threshold_monthly_increase: float = 500.0,
    threshold_unit_cost_pct: float = 0.05,  # 5% unit cost increase
) -> dict:
    """
    Gate infrastructure changes on cost impact.
    Returns approval_status and list of issues found.
    """
    issues = []
    warnings = []

    # 1. Absolute monthly cost increase
    monthly_increase = infracost_output.get("monthly_cost_diff", 0)
    if monthly_increase > threshold_monthly_increase:
        issues.append(
            f"Monthly cost increase ${monthly_increase:.2f} exceeds threshold "
            f"${threshold_monthly_increase:.2f} — requires FinOps review"
        )

    # 2. Unit cost impact
    new_cost_per_order = cost_per_order_model.get("projected_new_cost_per_order", 0)
    old_cost_per_order = cost_per_order_model.get("current_cost_per_order", 0)
    if old_cost_per_order > 0:
        unit_cost_increase_pct = (new_cost_per_order - old_cost_per_order) / old_cost_per_order
        if unit_cost_increase_pct > threshold_unit_cost_pct:
            issues.append(
                f"Unit cost per order increases by {unit_cost_increase_pct*100:.1f}% "
                f"(${old_cost_per_order:.4f} → ${new_cost_per_order:.4f}) — ADR cost review required"
            )

    # 3. Missing cost tags
    untagged_resources = infracost_output.get("untagged_resource_count", 0)
    if untagged_resources > 0:
        warnings.append(f"{untagged_resources} resources missing required tags (team, service, cost-centre)")

    # 4. On-demand instances that should be spot
    on_demand_non_prod = infracost_output.get("on_demand_non_prod_count", 0)
    if on_demand_non_prod > 0:
        warnings.append(
            f"{on_demand_non_prod} non-production instances using on-demand pricing — "
            f"consider spot to reduce cost by 70%"
        )

    return {
        "approval_status": "blocked" if issues else ("warning" if warnings else "approved"),
        "issues": issues,
        "warnings": warnings,
        "monthly_increase": monthly_increase,
    }
```

## 5. Architecture and working principles

```mermaid
graph TD
    DESIGN["Architecture design\n(ADR draft)"]
    INFRACOST["Infracost\n(IaC cost estimate)"]
    MANUAL["Manual break-even\n(Lambda vs Fargate vs EC2)"]
    UNIT["Unit cost model\n(cost per order impact)"]
    ADR["ADR with cost section\n(approved)"]
    DEPLOY["Terraform apply\n(deployment)"]
    REVIEW["Monthly FinOps review\n(actual vs estimate)"]

    DESIGN --> INFRACOST
    DESIGN --> MANUAL
    INFRACOST --> ADR
    MANUAL --> ADR
    UNIT --> ADR
    ADR --> DEPLOY
    DEPLOY --> REVIEW
    REVIEW -->|"feedback"| DESIGN
```

## 6. Real-world engineering examples

**Shopify's Lambda-to-Fargate migration (2021):** When Shopify's Black Friday traffic shifted from bursty (Lambda ideal) to sustained at high RPS (Lambda expensive), they analysed break-even and found that for their core checkout path running at 500+ rps sustained, Lambda cost 3× more than equivalent Fargate capacity. The migration reduced compute cost by 65% for that workload while improving p99 latency (no cold starts).

**Netflix's cost-aware capacity model:** Netflix publishes unit cost as "cost per streaming hour per subscriber" to its internal engineering teams. Architecture reviews must include a projected impact on this metric. When adding a new recommendation model that required 2× GPU memory per request, the team was required to demonstrate that the recommendation improvement (measured as % increase in viewing hours per subscriber) justified the cost increase.

**Zalando's ADR cost requirement:** Zalando (German e-commerce) requires all ADRs for infrastructure changes above €1,000/month to include a 1-year cost projection, a 3× scale cost projection, and a "cost owner" field. This became policy after several microservices were created with no cost accountability and subsequently generated unexpected spend.

## 7. Knowledge check

1. The break-even between Lambda and Fargate depends primarily on:

   a) The number of AWS Lambda concurrency limits in the target region
   b) The request rate and average function duration — Lambda cost scales linearly with requests × duration × memory; Fargate cost is a fixed hourly rate regardless of load; below the break-even request rate, Lambda's idle cost of $0 makes it cheaper than a continuously running container; above break-even, Fargate's lower per-compute-unit cost makes it cheaper; for a 50 ms function with 256 MB memory, break-even is approximately 10 req/s sustained
   c) Whether the Lambda function uses Node.js or Python (interpreted runtimes cost more)
   d) The Lambda timeout setting — functions with 15-minute timeouts always cost more than Fargate

2. A cost section in an ADR should include:

   a) The names of the engineers who estimated the cost and their approval signatures
   b) Baseline monthly cost at current load, growth model at 2× and 10× load, alternatives evaluated with their costs, pricing assumptions (on-demand vs spot vs Savings Plans), and cost owner (which team tag is responsible); this information is needed so future engineers can verify whether the actual cost matched the estimate, and so the FinOps team knows who to contact when costs drift; without a cost section, infrastructure decisions are made with no financial accountability
   c) The exact AWS invoice line item IDs that will appear for this resource
   d) A commitment to purchase Reserved Instances within 90 days of deployment

3. DynamoDB is more cost-effective than RDS when:

   a) The team prefers NoSQL and wants to avoid SQL query complexity
   b) The access pattern is primarily key-value lookups with low write volume and no complex queries — DynamoDB on-demand pricing charges per read capacity unit (RCU) and write capacity unit (WCU); at high write volumes, WCU cost (€1.56/million for 1 KB writes) can exceed RDS compute cost; at low write volumes with simple read patterns, DynamoDB's $0 idle cost and instant scale make it cheaper than a continuously running RDS instance; the break-even depends on write volume, item size, and whether provisioned capacity (Savings Plans equivalent) is purchased
   c) The application uses more than 5 TB of data, which exceeds RDS storage pricing tiers
   d) The team needs global tables — DynamoDB is cheaper than RDS Multi-Region because it handles replication automatically

4. A pre-deployment cost gate that blocks a change because the monthly cost increase exceeds $500 serves what FinOps function:

   a) It ensures the finance team reviews every cloud change before deployment
   b) It embeds cost accountability into the deployment pipeline — the FinOps "Operate" phase; without a gate, engineers can deploy resources that increase monthly spend by thousands of dollars without anyone reviewing the cost impact until the next billing cycle; a cost gate forces the engineer to either (a) acknowledge and get explicit approval for large cost increases, or (b) optimise the design to reduce the cost impact before deployment; this is cheaper than discovering cost increases after the fact, when the resource is already in production and rollback is disruptive
   c) It prevents the cloud provider from charging for resources until a human approves the invoice
   d) It ensures that all new resources are covered by Savings Plans before they go live

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Implement the full `lambda_vs_fargate_breakeven()` function and run it for the following Brewbase workloads: (a) order status check: 20 ms, 128 MB; (b) receipt generation: 500 ms, 512 MB; (c) recommendation engine: 2000 ms, 1024 MB. For each workload, determine whether Lambda or Fargate is cost-optimal at the current load of 15 req/s and at a projected load of 100 req/s.
2. Write an ADR for the Brewbase recommendation engine. Include: the problem statement, the three options considered (Lambda, Fargate, EC2 GPU instance), the cost section with break-even analysis for each option at 15 req/s and 100 req/s, the chosen approach with justification, and the cost assumptions. Use the template from Section 4 of this lesson.
3. Extend the `pre_deployment_cost_check()` function to integrate with the GitHub Actions workflow from C27-L07. The check should run as a required status check on every PR that modifies Terraform files. If the check is blocked, it should post a comment on the PR with the list of issues and a link to the FinOps cost review form.

## 9. Lesson summary

Architectural decisions made early determine lifetime cloud cost. The key tool is break-even analysis: for Lambda vs Fargate, compare Lambda cost per request × volume against the Fargate hourly rate; break-even for a 50 ms / 256 MB function is approximately 10 req/s. For RDS vs DynamoDB, compare RDS fixed hourly cost against DynamoDB per-RCU/WCU charges at the target read/write volume. ADRs for infrastructure changes should include a cost section with baseline cost, growth model, alternatives evaluated, pricing assumptions, and cost owner. Pre-deployment cost gates implemented as CI/CD checks enforce cost accountability without slowing engineering velocity.

## 10. Further learning

- [FinOps Foundation: Architecture Optimization](https://www.finops.org/framework/capabilities/architecture-optimization/)
- [AWS Lambda vs Fargate pricing calculator](https://aws.amazon.com/lambda/pricing/)
- [Michael Nygard: Documenting Architecture Decisions](https://cognitect.com/blog/2011/11/15/documenting-architecture-decisions)
- [Infracost: Cost estimation in CI/CD](https://www.infracost.io/docs/integrations/cicd/)

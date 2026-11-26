---
id: C27-L07
title: "Budgets, forecasts and cost estimates before deployment"
course: C27
module: C27-M3
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: lab
estimated_minutes: 110
---

## 1. Lesson introduction

A FinOps practice that only looks backward — reviewing last month's bill — catches problems too late. Forward-looking FinOps answers: How much will we spend next month? Is this new feature going to cost $50 or $50,000 per month? Should engineering approve this architecture before it goes to production? This lesson covers three forward-looking tools: trend-based forecasting for near-term budget projections, driver-based forecasting for new initiatives, and Infracost for shift-left cost estimation in pull requests.

## 2. Prerequisites

- C27-L03: A FOCUS cost data pipeline and dashboard
- Familiarity with Terraform HCL (for Infracost)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Forecast next month's cloud spend using trend and driver-based methods
2. Configure Infracost to estimate the cost of a Terraform change before merge
3. Set AWS/Azure/GCP budget alerts and interpret alert firing criteria
4. Distinguish leading indicators (cost per request) from lagging indicators (monthly bill)

## 4. Conceptual explanation

### Types of forecasting

**Trend-based forecasting:** Project forward from historical cost data. Assumes current growth rate continues. Appropriate for: steady-state services with predictable growth.

**Driver-based forecasting:** Project cost from business drivers (orders per day, registered users, DAU). Appropriate for: new services, expected step-changes in traffic, pre-launch estimates.

**Bottom-up estimation:** Sum the cost of each infrastructure component. Appropriate for: new architecture design, pre-deployment cost review.

### Trend-based forecasting with DuckDB

```python
import duckdb
import pandas as pd
import numpy as np

conn = duckdb.connect()

# Step 1: Get weekly cost trend (13 weeks)
weekly_cost = conn.execute("""
    SELECT
        DATE_TRUNC('week', ChargePeriodStart) AS week,
        SUM(EffectiveCost) AS cost
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
    GROUP BY week
    ORDER BY week
""").df()

# Step 2: Fit a linear trend
weeks = np.arange(len(weekly_cost))
costs = weekly_cost['cost'].values

# Linear regression: cost = a + b * week_number
coeffs = np.polyfit(weeks, costs, 1)
slope, intercept = coeffs

# Step 3: Forecast next 4 weeks
forecast_weeks = np.arange(len(weeks), len(weeks) + 4)
forecast_costs = slope * forecast_weeks + intercept

print(f"Current weekly cost: ${costs[-1]:,.2f}")
print(f"Weekly growth rate: ${slope:,.2f}/week ({slope/costs[-1]*100:.1f}%)")
print(f"4-week forecast: ${forecast_costs[-1]:,.2f}/week")
print(f"Monthly projection: ${forecast_costs.mean() * 4.3:,.2f}")
```

### Driver-based forecasting

For Brewbase's order-driven cost model:

```python
def estimate_cost_for_order_volume(
    daily_orders: int,
    cost_per_order: float = 0.012,  # from L17 unit economics
) -> dict:
    """
    Estimate monthly cloud cost given expected order volume.

    Components:
    - Compute: scales with order processing throughput
    - Database: scales with order writes + queries
    - Kafka: scales with event volume (5 events per order)
    - Storage: scales with order records retained
    - Network: scales with order confirmation notifications
    """
    monthly_orders = daily_orders * 30

    return {
        "daily_orders": daily_orders,
        "monthly_orders": monthly_orders,
        "compute_cost": monthly_orders * 0.0045,     # EC2 + EKS nodegroup
        "database_cost": monthly_orders * 0.0020,    # RDS PostgreSQL
        "messaging_cost": monthly_orders * 0.0012,   # Kafka (5 events/order)
        "storage_cost": monthly_orders * 0.0005,     # S3 order records
        "network_cost": monthly_orders * 0.0008,     # CloudFront + NAT
        "platform_cost_share": monthly_orders * 0.0030,  # shared cluster
        "total_monthly_cost": monthly_orders * cost_per_order,
    }

# Example: Projecting cost for Diwali peak (5× normal volume)
normal_volume = 50_000  # orders/day
diwali_volume = 250_000  # orders/day peak week

normal_forecast = estimate_cost_for_order_volume(normal_volume)
diwali_forecast = estimate_cost_for_order_volume(diwali_volume)

print(f"Normal month cost: ${normal_forecast['total_monthly_cost']:,.2f}")
print(f"Diwali peak month cost: ${diwali_forecast['total_monthly_cost']:,.2f}")
print(f"Cost increase: ${diwali_forecast['total_monthly_cost'] - normal_forecast['total_monthly_cost']:,.2f}")
```

### Infracost: shift-left cost estimation

Infracost is an open-source CLI that reads Terraform plans and estimates the monthly cost before deployment.

**Installation and usage (not executed — reference):**
```bash
# Install Infracost CLI
# choco install infracost  (Windows)
# brew install infracost   (macOS)
# Or download binary from infracost.io

# Authenticate (get free API key from infracost.io)
# infracost auth login

# Generate a Terraform plan
# terraform plan -out=plan.tfplan
# terraform show -json plan.tfplan > plan.json

# Estimate cost
# infracost breakdown --path plan.json
```

**Sample Infracost output:**
```
Project: brewbase/orders-api

Name                                   Quantity  Unit           Monthly Cost
aws_instance.orders_api
 ├─ Instance usage (Linux, on-demand, m7g.xlarge)  730  hours        $139.50
 └─ root_block_device
    └─ Storage (general purpose SSD, gp3)   100  GB-months     $8.00

aws_db_instance.orders_db
 ├─ Database instance (db.r7g.large, Multi-AZ)   730  hours     $280.00
 └─ Storage (general purpose SSD, gp3)           500  GB-months   $60.00

aws_elasticsearch_domain.search (Elasticsearch 8.x)
 └─ Instance usage (m6g.large.search, 3 nodes)   2190  hours    $367.50

Monthly cost                                                       $855.00
```

**Infracost in GitHub Actions CI:**
```yaml
# .github/workflows/infracost.yml
name: Infracost

on:
  pull_request:
    paths:
      - '**.tf'
      - '**.tfvars'

jobs:
  infracost:
    name: Infracost
    runs-on: ubuntu-latest
    permissions:
      contents: read
      pull-requests: write

    steps:
      - name: Checkout base branch
        uses: actions/checkout@v4
        with:
          ref: ${{ github.event.pull_request.base.ref }}

      - name: Infracost for base branch
        uses: infracost/actions/setup@v3
        with:
          api-key: ${{ secrets.INFRACOST_API_KEY }}

      - run: |
          infracost breakdown --path . \
            --format json \
            --out-file /tmp/infracost-base.json

      - name: Checkout PR branch
        uses: actions/checkout@v4

      - name: Infracost diff
        run: |
          infracost diff --path . \
            --format json \
            --compare-to /tmp/infracost-base.json \
            --out-file /tmp/infracost-diff.json

      - name: Post Infracost comment
        uses: infracost/actions/comment@v3
        with:
          path: /tmp/infracost-diff.json
          behavior: update
```

**Sample PR comment from Infracost:**
```
## Infracost estimate

| Service | Current | Proposed | Change |
|---------|---------|----------|--------|
| EC2 m7g.xlarge | $139.50 | $279.00 | +$139.50 (+100%) |
| RDS db.r7g.large | $280.00 | $280.00 | $0.00 |

**Total: $419.50/mo → $559.00/mo (+$139.50/mo, +33%)**

Triggered by: switching from 1 to 2 EC2 instances for HA
```

Engineers see the cost impact of their infrastructure change before merging.

### Budget alerts

AWS Budget alert (Terraform):
```hcl
resource "aws_budgets_budget" "brewbase_monthly" {
  name         = "brewbase-monthly-budget"
  budget_type  = "COST"
  limit_amount = "50000"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  cost_filter {
    name   = "TagKeyValue"
    values = ["team$orders"]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = ["finops@brewbase.io"]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "FORECASTED"  # alerts when forecast exceeds budget
    notification_type          = "FORECASTED"
    subscriber_email_addresses = ["finops@brewbase.io", "eng-leads@brewbase.io"]
  }
}
```

**Alert types:**
- **ACTUAL threshold**: alerts when spend-to-date exceeds X% of budget
- **FORECASTED threshold**: alerts when AWS projects the full-month spend will exceed budget; fires earlier than actual alert (around day 15-20 instead of day 24+)

### Leading vs. lagging indicators

| Indicator type | Example | Why useful |
|---|---|---|
| **Lagging** | Monthly cloud bill | Shows what happened; too late to act |
| **Leading** | Cost per order (this week) | Shows trend before month ends; actionable |
| **Leading** | P50 CPU utilisation of EC2 fleet | Rising utilisation → may need more capacity → cost will grow |
| **Leading** | Kafka consumer lag | High lag → consumer scaling event → compute cost spike coming |

**Cost per order** is the premier leading indicator for Brewbase:
```python
def weekly_cost_per_order(conn, year: int, week: int) -> float:
    """Return cost per order for the given week."""
    weekly_cost = conn.execute(f"""
        SELECT SUM(EffectiveCost)
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
          AND YEAR(ChargePeriodStart) = {year}
          AND WEEK(ChargePeriodStart) = {week}
    """).fetchone()[0]

    # Order volume from application metrics database (separate query)
    weekly_orders = get_order_count_from_metrics(year, week)

    return weekly_cost / weekly_orders if weekly_orders > 0 else 0
```

If cost-per-order is rising (cost grows faster than orders), something is wrong in the efficiency of the system — investigate before month end.

## 5. Architecture and working principles

```mermaid
graph TD
    FOCUS["FOCUS billing export\n(historical)"]
    TREND["Trend forecast\n(linear regression)"]
    DRIVER["Driver forecast\n(orders/day × unit cost)"]
    INFRA["Terraform plan"]
    INFRACOST["Infracost\n(pre-deployment estimate)"]
    BUDGET["AWS Budget\n(actual + forecast alerts)"]
    DASH["Grafana dashboard\n(leading indicators)"]
    REVIEW["Weekly FinOps review\n(forward-looking)"]

    FOCUS --> TREND
    FOCUS --> DRIVER
    INFRA --> INFRACOST
    TREND --> REVIEW
    DRIVER --> REVIEW
    INFRACOST -->|"PR comment"| REVIEW
    BUDGET -->|"alert email"| REVIEW
    DASH -->|"cost per order"| REVIEW

    style INFRACOST fill:#e65100,color:#fff
    style REVIEW fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Monzo's pre-deployment cost review:** Every architectural proposal at Monzo includes a "Cost" section in the design document. For any change estimated to cost more than £1,000/month, a FinOps practitioner reviews the proposal before it is approved. This "cost of doing business" review prevented a proposed logging architecture that would have cost £45,000/month more than the existing system — the engineer had not accounted for data transfer costs between availability zones.

**The Infracost surprise:** A Brewbase engineer opened a PR to add an Elasticsearch cluster for menu search. Infracost commented: `+$367.50/month`. The engineer had expected $50/month (assumed Elasticsearch was free for small clusters). Investigation: the engineer had not accounted for dedicated master nodes (required for clusters with ≥ 5 data nodes). The PR was revised to use OpenSearch Serverless (pay-per-query), which estimated at $12/month for the expected query volume. Without Infracost in the PR pipeline, the $367.50/month cluster would have been deployed and discovered on the next month's bill.

## 7. Knowledge check

1. Infracost should be integrated into the CI/CD pipeline at the pull request stage because:

   a) Cloud provider APIs require Terraform plans to be validated by Infracost before deployment
   b) The cost of an infrastructure change is a design property, like performance or security — it should be known and reviewed before the change is merged, not discovered after it has been running for a month; at the PR stage, the engineer is already thinking about the change and can easily revise it; after deployment, changing instance types or removing resources requires another change, which may be delayed; the PR stage is also when peers review the change — Infracost makes cost part of the code review conversation; the tradeoff is that Infracost estimates are based on on-demand prices (not discounted rates) and may not reflect existing commitment coverage
   c) Infracost automatically applies commitment discounts to Terraform resources
   d) Terraform apply cannot be executed without an Infracost approval gate

2. Forecasted budget alerts fire earlier than actual threshold alerts because:

   a) AWS calculates forecasts faster than it processes actual billing data
   b) A forecasted alert fires when AWS's model projects that full-month spend will exceed budget — this calculation runs daily from around day 10 onward; for example, if spend through day 15 is 55% of budget but growing at a rate that projects to 115% by month end, a 100% forecasted alert fires on day 15; an actual 100% alert fires on the day spend crosses the budget (day 25-28 in this example); the forecasted alert gives 10-13 more days to act — enough time to pause non-critical workloads or negotiate a budget increase; the tradeoff is false positives — variable spend (year-end load test) can trigger a forecasted alert that never materialises into an actual overage
   c) Forecasted alerts use real-time pricing while actual alerts use monthly averaged prices
   d) AWS fires forecasted alerts immediately when any single day's spend exceeds the daily average

3. Cost-per-order is a leading indicator (vs. monthly bill as a lagging indicator) because:

   a) Cost-per-order is calculated in real time; monthly bills take 30 days to finalise
   b) If cost-per-order is rising (cost grows faster than orders), it signals an efficiency problem NOW, while there is still time to investigate and correct before month end; a rising monthly bill tells you efficiency degraded but provides no early warning; cost-per-order on day 10 of the month already tells you if the month will be more expensive than forecast per unit of business value; examples of what cost-per-order detects early: a new code deployment that introduced excessive database queries; a caching layer that stopped working; a data processing job that is reprocessing old data; all of these would only appear in the monthly bill on day 30
   c) Monthly cloud bills are estimates; cost-per-order uses actual transaction data
   d) Cloud providers calculate cost-per-order natively; monthly bills are derived

4. Driver-based forecasting is used instead of trend-based forecasting when:

   a) Historical billing data is unavailable (e.g., first month of a new account)
   b) The service being forecast will experience a step-change that historical trends cannot predict — trend-based forecasting assumes the future resembles the past; a 5× traffic increase for Diwali, a new feature launch, a major customer acquisition, or a migration from on-premises to cloud are all events where historical weekly growth rates are irrelevant; driver-based forecasting uses a known business driver (orders/day, users, requests) and a known unit cost (cost per order) to project cost from a projected volume; the accuracy depends on the accuracy of the volume forecast and the stability of the unit cost; both methods should be used together when possible — trend confirms the baseline, driver projects the event impact
   c) The engineering team wants to include infrastructure costs in product pricing
   d) Cloud providers require driver-based forecasts for Reserved Instance purchase decisions

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Using the sample FOCUS data from L03, implement the trend-based forecast using linear regression. Plot the last 13 weeks of weekly cost and the 4-week forecast. Calculate the 90% confidence interval for the forecast. What assumptions does linear regression make that may not hold for cloud spending?
2. Configure Infracost for a Terraform project. Create a Terraform configuration that provisions an EC2 instance and an RDS instance. Run `infracost breakdown` and examine the output. Modify the instance type from `m7g.xlarge` to `c7g.2xlarge` and run `infracost diff` to see the cost impact.
3. Design a budget alert hierarchy for Brewbase with four levels: (a) 70% of monthly budget — engineering team lead notified by Slack; (b) 90% of monthly budget — FinOps team and engineering director notified; (c) 100% forecasted — CFO notified; (d) 100% actual — automatic shutdown of all development workloads via Cloud Custodian. Write the Terraform for the first three budget alerts and explain the logic for the fourth level (shutdown policy).

## 9. Lesson summary

Forward-looking FinOps uses three tools: trend-based forecasting (project historical weekly growth rates 4 weeks ahead), driver-based forecasting (project cost from business volume × unit cost), and Infracost (estimate Terraform change cost at PR time). Budget alerts provide real-time early warning: set actual alerts at 80% and forecasted alerts at 100% to maximise response time. Leading indicators (cost per order, cost per active user) are more actionable than lagging indicators (monthly bill) because they fire while there is still time to act. Infracost in the CI pipeline makes cost a code review concern, not a month-end surprise.

## 10. Further learning

- [Infracost documentation](https://www.infracost.io/docs/)
- [Infracost GitHub Actions integration](https://github.com/infracost/actions)
- [AWS Budget alert types](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-create.html)
- [Cloud cost forecasting methods — FinOps Foundation](https://www.finops.org/framework/capabilities/forecasting/)

---
id: C27-L17
title: "Unit economics: cost per order"
course: C27
module: C27-M7
lesson_number: 17
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 85
---

## 1. Lesson introduction

Saying "our cloud bill is $50,000/month" is not a business metric — it is an accounting line. Saying "each order costs us $0.47 in cloud infrastructure" is a business metric. Unit economics translates cloud spending into the language of the business: cost per order, cost per active user, cost per API call, cost per gigabyte processed. When unit economics are healthy, cloud spend grows proportionally with the business. When they are unhealthy, cloud spend grows faster than the business — a signal of architectural waste or under-optimisation. This lesson builds the Brewbase cost-per-order model: from raw billing data to a Grafana dashboard that shows the metric live.

## 2. Prerequisites

- C27-L02: Reading a cloud bill (FOCUS schema, BilledCost, EffectiveCost)
- C27-L05: Showback and chargeback (cost allocation)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define the difference between fully loaded cost and marginal cost per unit
2. Build a cost-per-order model from FOCUS billing data and business metrics
3. Identify the warning signs that unit economics are deteriorating
4. Create a Grafana panel showing cost per order as a time-series metric

## 4. Conceptual explanation

### Fully loaded cost vs marginal cost

**Fully loaded cost per unit** = total infrastructure cost / total units produced

This includes:
- Compute: EC2, EKS nodes
- Storage: S3, RDS, EBS
- Network: data transfer, NAT gateway
- Shared services: observability, CI/CD, security tooling
- Reserved capacity: amortised cost of Savings Plans and Reserved Instances
- Support: AWS Support plan cost

**Marginal cost per unit** = variable infrastructure cost added by one additional unit

This includes only:
- CPU and memory consumed by the order processing request
- Database reads/writes for the order
- S3 PUT/GET for order assets
- SQS/Kafka message for the order event
- Outbound data transfer for the order response

The difference matters for pricing decisions. Fully loaded cost per order tells you the minimum order revenue required to stay profitable. Marginal cost per order tells you the minimum revenue at which one more order is profitable at the margin.

### The Brewbase cost-per-order model

Brewbase is a coffee-subscription SaaS. The business unit of value is an **order** (a bag of beans shipped to a subscriber). The FinOps goal: measure how much infrastructure cost each order consumes.

**Step 1: Pull daily infrastructure cost by team tag**

```python
import duckdb
import pandas as pd
from datetime import date, timedelta

PARQUET_PATH = "s3://brewbase-billing/focus/year={y}/month={m}/*.parquet"

def get_daily_cost_by_team(start_date: date, end_date: date) -> pd.DataFrame:
    """Return daily EffectiveCost per team from FOCUS Parquet files."""
    con = duckdb.connect()

    # Hive-partitioned FOCUS Parquet files (not executed — reference)
    query = """
    SELECT
        ChargeDate::DATE AS charge_date,
        COALESCE(Tags['team'], 'untagged') AS team,
        SUM(EffectiveCost) AS effective_cost
    FROM read_parquet(
        's3://brewbase-billing/focus/**/*.parquet',
        hive_partitioning=true
    )
    WHERE ChargeDate::DATE BETWEEN ? AND ?
      AND ChargeCategory = 'Usage'
    GROUP BY 1, 2
    ORDER BY 1, 3 DESC
    """
    return con.execute(query, [start_date, end_date]).df()
```

**Step 2: Pull order counts from the application database**

Order counts come from the operational database, not from billing. The FinOps pipeline joins them:

```python
import psycopg2  # production database connector

def get_daily_order_counts(start_date: date, end_date: date) -> pd.DataFrame:
    """Return daily order counts from the operational database."""

    # In practice, this may be a read replica or a data warehouse query
    # For this example, we query the application DB directly
    # (not executed — reference)
    query = """
    SELECT
        completed_at::DATE AS order_date,
        COUNT(*) AS orders_completed,
        COUNT(DISTINCT customer_id) AS active_customers
    FROM orders
    WHERE completed_at::DATE BETWEEN %(start)s AND %(end)s
      AND status = 'completed'
    GROUP BY 1
    ORDER BY 1
    """

    # Return sample data for illustration
    dates = pd.date_range(start_date, end_date)
    return pd.DataFrame({
        "order_date": dates,
        "orders_completed": [1200 + i * 10 for i in range(len(dates))],
        "active_customers": [800 + i * 5 for i in range(len(dates))],
    })
```

**Step 3: Compute cost per order**

```python
def compute_cost_per_order(
    start_date: date,
    end_date: date,
    allocated_teams: list[str] | None = None,
) -> pd.DataFrame:
    """
    Compute daily fully-loaded cost per order.

    allocated_teams: if set, only include cost from these teams.
    If None, include all teams (fully loaded cost).
    """
    cost_df = get_daily_cost_by_team(start_date, end_date)
    orders_df = get_daily_order_counts(start_date, end_date)

    if allocated_teams:
        cost_df = cost_df[cost_df["team"].isin(allocated_teams)]

    daily_total = (
        cost_df
        .groupby("charge_date")["effective_cost"]
        .sum()
        .reset_index()
        .rename(columns={"charge_date": "date", "effective_cost": "total_cost"})
    )

    merged = daily_total.merge(
        orders_df.rename(columns={"order_date": "date"}),
        on="date",
        how="inner",
    )

    merged["cost_per_order"] = merged["total_cost"] / merged["orders_completed"]
    merged["cost_per_active_customer"] = merged["total_cost"] / merged["active_customers"]

    return merged[["date", "total_cost", "orders_completed", "cost_per_order",
                   "active_customers", "cost_per_active_customer"]]
```

**Step 4: Detect unit cost deterioration**

```python
def detect_unit_cost_deterioration(df: pd.DataFrame) -> dict:
    """
    Flag if cost per order is growing faster than order volume.
    Returns a summary of the trend.
    """
    import numpy as np

    if len(df) < 7:
        return {"status": "insufficient_data", "days": len(df)}

    days = np.arange(len(df))

    # Fit linear trend to log(cost_per_order)
    log_cost = np.log(df["cost_per_order"].clip(lower=1e-6))
    log_orders = np.log(df["orders_completed"].clip(lower=1))

    cost_slope = np.polyfit(days, log_cost, 1)[0]   # daily % change in cost per order
    order_slope = np.polyfit(days, log_orders, 1)[0] # daily % change in order volume

    # If cost per order is growing > 1% faster per week than order volume
    weekly_cost_growth = cost_slope * 7 * 100
    weekly_order_growth = order_slope * 7 * 100
    excess_growth = weekly_cost_growth - weekly_order_growth

    status = "healthy"
    if excess_growth > 1.0:
        status = "warning"       # cost growing slightly faster
    if excess_growth > 5.0:
        status = "critical"      # cost growing much faster than orders

    return {
        "status": status,
        "weekly_cost_per_order_growth_pct": round(weekly_cost_growth, 2),
        "weekly_order_volume_growth_pct": round(weekly_order_growth, 2),
        "excess_growth_pct": round(excess_growth, 2),
        "latest_cost_per_order": round(df["cost_per_order"].iloc[-1], 4),
        "baseline_cost_per_order": round(df["cost_per_order"].iloc[0], 4),
    }
```

### Grafana dashboard: cost per order

The cost-per-order metric should be visible alongside the business health dashboard — not buried in a finance report.

**Exporting the metric to Prometheus**

```python
from prometheus_client import Gauge, start_http_server
import time

COST_PER_ORDER = Gauge(
    "brewbase_cost_per_order_dollars",
    "Fully loaded cloud infrastructure cost per completed order",
    ["window"],
)

COST_PER_ACTIVE_CUSTOMER = Gauge(
    "brewbase_cost_per_active_customer_dollars",
    "Fully loaded cloud infrastructure cost per active customer per day",
    ["window"],
)

def update_metrics():
    """Compute and publish unit economics metrics to Prometheus."""
    today = date.today()
    df_7d = compute_cost_per_order(today - timedelta(days=7), today)
    df_30d = compute_cost_per_order(today - timedelta(days=30), today)

    if len(df_7d) > 0:
        # 7-day rolling average
        avg_7d = df_7d["cost_per_order"].mean()
        COST_PER_ORDER.labels(window="7d").set(avg_7d)
        COST_PER_ACTIVE_CUSTOMER.labels(window="7d").set(
            df_7d["cost_per_active_customer"].mean()
        )

    if len(df_30d) > 0:
        # 30-day rolling average
        avg_30d = df_30d["cost_per_order"].mean()
        COST_PER_ORDER.labels(window="30d").set(avg_30d)
        COST_PER_ACTIVE_CUSTOMER.labels(window="30d").set(
            df_30d["cost_per_active_customer"].mean()
        )

# (not executed — reference)
# start_http_server(8000)
# while True:
#     update_metrics()
#     time.sleep(3600)  # Update hourly
```

**Grafana panel configuration (JSON):**

```json
{
  "title": "Cost per order (fully loaded)",
  "type": "timeseries",
  "fieldConfig": {
    "defaults": {
      "unit": "currencyUSD",
      "decimals": 4,
      "thresholds": {
        "mode": "absolute",
        "steps": [
          { "color": "green", "value": null },
          { "color": "yellow", "value": 0.5 },
          { "color": "red", "value": 0.75 }
        ]
      }
    }
  },
  "targets": [
    {
      "expr": "brewbase_cost_per_order_dollars{window=\"7d\"}",
      "legendFormat": "7-day avg cost/order"
    },
    {
      "expr": "brewbase_cost_per_order_dollars{window=\"30d\"}",
      "legendFormat": "30-day avg cost/order"
    }
  ]
}
```

### Unit economics benchmarks

Healthy unit economics for a SaaS with Brewbase's profile:

| Metric | Healthy range | Warning threshold | Action required |
|---|---|---|---|
| Fully loaded cost per order | < $0.50 | $0.50-$0.75 | > $0.75 |
| Cost growth vs order volume growth | < 5% excess/week | 5-10% excess/week | > 10% excess/week |
| Infrastructure as % of gross margin | < 25% | 25-40% | > 40% |
| Cost per active customer per day | < $0.10 | $0.10-$0.20 | > $0.20 |

### Leading indicators of unit cost deterioration

| Signal | What it indicates |
|---|---|
| cost_per_order rising while orders flat | Fixed costs growing (new services, over-provisioned nodes) |
| cost_per_order spiking on weekends | Batch jobs running on on-demand instead of spot |
| cost_per_active_customer rising but orders/customer flat | Per-customer overhead growing (more API calls, more storage) |
| Shared infra cost > 30% of total | Shared platform cost not allocated to business units |
| Data transfer cost growing faster than orders | Cross-AZ calls increasing with scale |

## 5. Architecture and working principles

```mermaid
graph LR
    FOCUS["FOCUS Parquet\n(S3 billing data)"]
    ORDERS["Order DB\n(PostgreSQL read replica)"]
    PIPELINE["FinOps pipeline\n(Python + DuckDB)"]
    PROM["Prometheus\n(cost/order gauge)"]
    GRAFANA["Grafana\n(unit economics dashboard)"]
    ALERTS["Alert Manager\n(cost regression alert)"]

    FOCUS -->|"EffectiveCost by team"| PIPELINE
    ORDERS -->|"daily order count"| PIPELINE
    PIPELINE -->|"metrics endpoint :8000"| PROM
    PROM -->|"scrape"| GRAFANA
    PROM -->|"alert rule"| ALERTS
```

## 6. Real-world engineering examples

**Monzo (UK digital bank):** Monzo tracks "cost per active account per day" across all cloud services. When this metric rises — say, from £0.08 to £0.12 — they trigger a cost review to identify which service changed its per-account behaviour. The metric is on the same dashboard as the number of daily active users, so it is visible to engineering leadership alongside the business metric it represents.

**Shopify:** At Shopify, the unit metric is "cost per GMV dollar" (Gross Merchandise Value). When a service change increases per-GMV cost by more than 10%, a FinOps review is required before the change is deployed to production. This embeds cost awareness in the deployment process.

**Brewbase hypothetical:** Brewbase's cost-per-order was $0.38 in January. By March, it had drifted to $0.61 — a 60% increase with only 15% order volume growth. Investigation revealed two causes: (1) a new recommendation engine running on oversized EC2 instances; (2) RDS Multi-AZ cross-region replication added for a compliance requirement that generated significant data transfer charges. By rightsizing the recommendation engine nodes and moving to Regional replication instead of cross-region, cost-per-order returned to $0.42.

## 7. Knowledge check

1. The difference between fully loaded cost per order and marginal cost per order is:

   a) Fully loaded cost uses BilledCost while marginal cost uses EffectiveCost from the FOCUS schema
   b) Fully loaded cost includes all infrastructure expenses (compute, storage, network, shared services, amortised commitments) divided by order volume, while marginal cost includes only the variable infrastructure consumed by one additional order; fully loaded cost per order is the minimum revenue needed per order to stay profitable overall, while marginal cost per order is the floor below which each incremental order loses money on direct costs alone
   c) Marginal cost includes Support plan fees while fully loaded cost excludes them
   d) Fully loaded cost is measured in BilledCost while marginal cost is measured in CPU hours

2. When cost per order rises faster than order volume, the most likely root cause is:

   a) The FOCUS pipeline is double-counting storage costs by including both BilledCost and EffectiveCost
   b) Fixed infrastructure costs are growing — either new services were added, existing services were over-provisioned, or shared platform cost grew without a corresponding increase in throughput; a healthy architecture shows cost per order that is flat or declining as order volume grows (economies of scale); the inverse pattern — cost growing faster than orders — indicates that new cost was added without proportional order value, or that per-order variable cost increased (more API calls, more DB queries, larger payloads)
   c) The order count query is incorrect and counting refunded orders as completed
   d) AWS Savings Plans coverage dropped below the target, causing all compute to run on more expensive on-demand pricing

3. Exporting cost-per-order as a Prometheus gauge (rather than a finance report) is valuable because:

   a) Prometheus compresses billing data more efficiently than Excel or CSV reports
   b) Prometheus puts the cost metric on the same observability platform as latency, error rate, and throughput; engineers who already watch Grafana dashboards will see cost regressions alongside performance regressions, without needing to open a separate billing portal; alert rules on the cost gauge can fire the same way as latency alerts — meaning a cost spike triggers an on-call notification, not a monthly finance review; this is the FinOps "Operate" phase: treating cost like any other operational metric
   c) Prometheus retains billing data for longer than AWS Cost Explorer's 12-month limit
   d) Prometheus aggregates multi-cloud billing data that the FOCUS pipeline cannot join

4. A healthy unit economics trend shows:

   a) Cost per order rising in line with inflation each quarter
   b) Cost per order flat or declining as order volume grows — this is the signature of a scalable architecture; fixed costs (control plane, observability, security tooling) are amortised across more units as the business grows; variable costs (per-order compute, DB reads) stay constant or decrease through caching and query optimisation; if cost per order rises when volume rises, the architecture is not achieving economies of scale — often caused by services that scale linearly with requests rather than handling increased load efficiently, or by shared costs growing with new features rather than with throughput
   c) Infrastructure cost growing at the same rate as headcount
   d) Cost per order increasing when the product adds new features

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Implement the full `compute_cost_per_order()` function using a local DuckDB instance with the sample FOCUS data generator from C27-L03. Generate 90 days of sample data, inject a "cost regression" event at day 60 (increase the compute cost by 30% while keeping order volume flat), and verify that `detect_unit_cost_deterioration()` correctly flags the regression as "critical".
2. Add a third unit metric: "cost per gigabyte of coffee-bean data processed" (a data-pipeline metric relevant to the Brewbase subscription recommendation engine). Extend the pipeline to pull S3 and Glue costs by the `service=recommendation` tag and divide by the total gigabytes processed per day (from CloudWatch metrics). Export this as a second Prometheus gauge: `brewbase_cost_per_gb_processed_dollars`.
3. Design a cost-per-order alert rule for Prometheus that fires when the 7-day rolling average cost per order exceeds the 30-day rolling average by more than 20%. Write the PromQL expression and the Alertmanager YAML routing rule that sends the alert to the `#finops` Slack channel.

## 9. Lesson summary

Unit economics convert the cloud bill into a business metric. Cost per order (fully loaded) = total infrastructure cost / total orders, including compute, storage, network, and shared services. Marginal cost per order excludes fixed costs and shows the floor for per-order profitability. A healthy architecture shows flat or declining cost per order as volume grows; rising cost per order against flat volume is a signal of unallocated fixed cost growth. Publishing cost-per-order as a Prometheus gauge integrates it with the engineering observability stack, enabling alert rules and Grafana dashboards alongside latency and error rate metrics.

## 10. Further learning

- [FinOps Foundation: Unit Economics](https://www.finops.org/framework/capabilities/unit-economics/)
- [Prometheus Python client](https://github.com/prometheus/client_python)
- [Grafana: Time series panel](https://grafana.com/docs/grafana/latest/panels-visualizations/visualizations/time-series/)
- [AWS Cost and Usage Report: cost allocation](https://docs.aws.amazon.com/cur/latest/userguide/cost-categories.html)

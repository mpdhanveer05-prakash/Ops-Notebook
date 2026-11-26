---
id: C27-L02
title: "Reading a cloud bill"
course: C27
module: C27-M1
lesson_number: 2
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 100
---

## 1. Lesson introduction

A cloud bill is not a simple invoice — it is a dataset. AWS produces a Cost and Usage Report (CUR) with hundreds of columns. Azure exports usage details in CSV. GCP publishes billing data to BigQuery. Without a systematic framework for reading these exports, engineers see a large number and cannot act on it. This lesson teaches the FOCUS (FinOps Open Cost and Usage Specification) standard — a normalised billing data schema that works across all cloud providers — and shows how to query billing data using DuckDB for fast, local analysis.

## 2. Prerequisites

- C27-L01: Why cloud cost is an engineering problem
- Familiarity with SQL (SELECT, GROUP BY, WHERE)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the five FOCUS cost columns and distinguish BilledCost, EffectiveCost, ListCost, and AmortisedCost
2. Identify the key FOCUS dimensions (ChargeCategory, ServiceName, ResourceId, Tags, CommitmentDiscountId)
3. Query a FOCUS billing export using DuckDB to find top cost drivers
4. Distinguish between common cost query mistakes: mixing cost types, counting resources vs. cost

## 4. Conceptual explanation

### Why billing data is complex

Cloud providers meter every resource at a granular level:
- An EC2 instance generates separate line items for: compute (per second), EBS storage (per GB-month), EBS I/O operations (per million), data transfer out (per GB), NAT gateway data processing (per GB), Elastic IP address (per hour when unattached)
- A single RDS instance generates line items for: instance compute, storage, backup storage, multi-AZ standby compute, I/O throughput
- A CloudFront distribution generates separate line items per edge region

A production AWS account with 50 services can generate 1-5 million billing line items per month. Reading the billing console is insufficient for analysis.

### FOCUS: The FinOps Open Cost and Usage Specification

The FinOps Foundation publishes FOCUS — a schema that normalises billing data across AWS, Azure, and GCP so the same SQL query works on any provider's billing export (once converted to FOCUS format).

**Key FOCUS columns:**

| Column | Type | Description |
|---|---|---|
| `BillingPeriodStart` | TIMESTAMP | Start of the billing month |
| `BilledCost` | DECIMAL | What appears on the invoice; includes negotiated discounts; excludes commitment amortisation |
| `EffectiveCost` | DECIMAL | BilledCost + amortised portion of upfront commitments (Savings Plans, Reserved Instances); represents true economic cost |
| `ListCost` | DECIMAL | On-demand price with no discounts; the "rack rate" |
| `AmortisedCost` | DECIMAL | Upfront commitment fees spread evenly across the usage period |
| `ChargeCategory` | VARCHAR | `Usage`, `Tax`, `Purchase`, `Adjustment`, `Credit` |
| `ChargeSubcategory` | VARCHAR | For `Purchase`: `On-Demand`, `Reserved`, `Spot`, `Savings Plan` |
| `ServiceName` | VARCHAR | `Amazon EC2`, `Amazon S3`, `Amazon RDS`, etc. |
| `ServiceCategory` | VARCHAR | `Compute`, `Storage`, `Networking`, `Database`, etc. |
| `ResourceId` | VARCHAR | ARN / resource ID |
| `ResourceName` | VARCHAR | Human-readable name |
| `RegionId` | VARCHAR | `us-east-1`, `ap-south-1`, etc. |
| `AvailabilityZone` | VARCHAR | `us-east-1a`, etc. |
| `Tags` | MAP(VARCHAR, VARCHAR) | Resource tags (key-value pairs) |
| `CommitmentDiscountId` | VARCHAR | ID of the Savings Plan or Reserved Instance; NULL for on-demand |
| `CommitmentDiscountType` | VARCHAR | `Savings Plan`, `Reserved Instance`, `Committed Use Discount` |
| `UsageUnit` | VARCHAR | `Hrs`, `GB`, `Requests`, `GB-Mo` |
| `UsageQuantity` | DECIMAL | Amount consumed in `UsageUnit` |

### Cost types: which column to use when?

**ListCost** — use to calculate potential savings; it is the price without any discounts; `ListCost - EffectiveCost` = total savings from all discounts.

**BilledCost** — use to match the invoice; what you actually owe this month; does not include the amortised value of upfront commitments.

**EffectiveCost** — use for comparing teams' or services' true cost; includes commitment amortisation; best for internal allocation. If a team purchased a 1-year Reserved Instance with $12,000 upfront, BilledCost in month 1 is $12,000, but EffectiveCost is $1,000/month — the economically correct number for monthly reporting.

**AmortisedCost** — specifically for commitment discount analysis; shows how much of each month's cost was paid upfront via commitments.

**Common mistake:** Mixing BilledCost and EffectiveCost in the same query. If you SUM(BilledCost) across all months for a resource with an upfront Reserved Instance, you get a spike in the purchase month and $0 in subsequent months — the resource looks free. Always choose one cost type per report and label it clearly.

### FOCUS ChargeCategory values

| ChargeCategory | When to include/exclude |
|---|---|
| `Usage` | Always include for resource cost analysis |
| `Tax` | Exclude when comparing engineering teams (tax is not an engineering decision) |
| `Purchase` | Include only when analysing commitment purchases; exclude from monthly spend reports to avoid double-counting (the amortised value appears in `EffectiveCost`) |
| `Adjustment` | Credits, Enterprise Discount Program adjustments; include when reconciling the invoice |
| `Credit` | Usage credit promotions; exclude from baseline cost analysis (credits are temporary) |

### Reading a bill with DuckDB

DuckDB is an embedded analytical database — it runs locally, reads Parquet and CSV files, and executes SQL against them in seconds. No server required.

```python
# Install: pip install duckdb (not executed — reference)
import duckdb

# Load FOCUS billing export (Parquet file from billing export pipeline)
conn = duckdb.connect()

# Top 10 services by EffectiveCost this month
conn.execute("""
    SELECT
        ServiceName,
        ServiceCategory,
        SUM(EffectiveCost) AS total_effective_cost,
        SUM(ListCost)      AS total_list_cost,
        SUM(ListCost) - SUM(EffectiveCost) AS total_savings,
        COUNT(DISTINCT ResourceId) AS resource_count
    FROM read_parquet('focus_export_2026_10.parquet')
    WHERE ChargeCategory = 'Usage'
      AND YEAR(BillingPeriodStart) = 2026
      AND MONTH(BillingPeriodStart) = 10
    GROUP BY ServiceName, ServiceCategory
    ORDER BY total_effective_cost DESC
    LIMIT 10
""").df()
```

```python
# Top 10 resources (instances, buckets, etc.) by cost
conn.execute("""
    SELECT
        ResourceId,
        ResourceName,
        ServiceName,
        RegionId,
        SUM(EffectiveCost) AS total_cost,
        SUM(UsageQuantity) AS total_usage,
        MIN(UsageUnit) AS usage_unit
    FROM read_parquet('focus_export_2026_10.parquet')
    WHERE ChargeCategory = 'Usage'
      AND ResourceId IS NOT NULL
    GROUP BY ResourceId, ResourceName, ServiceName, RegionId
    ORDER BY total_cost DESC
    LIMIT 10
""").df()
```

```python
# Cost by team (using the 'team' tag)
conn.execute("""
    SELECT
        Tags['team'] AS team,
        SUM(EffectiveCost) AS total_cost
    FROM read_parquet('focus_export_2026_10.parquet')
    WHERE ChargeCategory = 'Usage'
      AND Tags['team'] IS NOT NULL
    GROUP BY Tags['team']
    ORDER BY total_cost DESC
""").df()
```

```python
# Untagged cost (cost not allocated to any team)
conn.execute("""
    SELECT
        ServiceName,
        SUM(EffectiveCost) AS untagged_cost
    FROM read_parquet('focus_export_2026_10.parquet')
    WHERE ChargeCategory = 'Usage'
      AND (Tags['team'] IS NULL OR Tags['team'] = '')
    GROUP BY ServiceName
    ORDER BY untagged_cost DESC
""").df()
```

### AWS CUR vs Azure Export vs GCP Billing Export vs FOCUS

Before FOCUS, each provider had its own schema:

| Provider | Export | Key columns |
|---|---|---|
| AWS | CUR 2.0 | `lineItem/BlendedCost`, `lineItem/UnblendedCost`, `lineItem/UsageAmount`, `lineItem/ProductCode` |
| Azure | Cost Management export | `CostInBilling`, `Quantity`, `UnitPrice`, `MeterCategory`, `ResourceGroup` |
| GCP | BigQuery billing export | `cost`, `credits`, `service.description`, `sku.description`, `labels` |
| FOCUS | Any provider | `EffectiveCost`, `BilledCost`, `ServiceName`, `Tags`, `ChargeCategory` |

Multi-cloud organisations query FOCUS instead of maintaining three separate SQL dialects.

## 5. Architecture and working principles

```mermaid
graph LR
    AWS["AWS CUR 2.0\n(S3 Parquet)"]
    AZURE["Azure Cost Export\n(Azure Blob CSV)"]
    GCP["GCP Billing Export\n(BigQuery)"]
    TRANSFORM["FOCUS transformation\n(dbt or custom ETL)"]
    FOCUS_STORE["FOCUS Parquet files\n(S3 or local)"]
    DUCKDB["DuckDB\n(local queries)"]
    GRAFANA["Grafana\n(dashboards)"]

    AWS --> TRANSFORM
    AZURE --> TRANSFORM
    GCP --> TRANSFORM
    TRANSFORM --> FOCUS_STORE
    FOCUS_STORE --> DUCKDB
    FOCUS_STORE --> GRAFANA
```

## 6. Real-world engineering examples

**The EffectiveCost confusion at Brewbase:** Brewbase's finance team compared two engineering teams' cloud costs for Q4. Team A's cost looked $24,000 lower than Team B's because Team A had purchased a 3-year Reserved Instance with a $24,000 upfront payment in Q1. BilledCost showed Team A's January spike but near-zero subsequent months. After switching to EffectiveCost (which amortises the upfront payment at $667/month), both teams' costs were comparable. The lesson: always use EffectiveCost for internal allocation; use BilledCost only when reconciling invoices.

**The untagged cost discovery:** When Brewbase exported their AWS CUR and queried untagged `EffectiveCost`, they found 34% of their total bill was untagged — no `team` or `service` label. The largest offender was S3 — 47 buckets created over 3 years with no tagging. Without tagging, 34% of cost cannot be allocated to any team. First FinOps action: mandate tagging of all existing S3 buckets and add a Service Control Policy preventing creation of untagged resources.

## 7. Knowledge check

1. The difference between BilledCost and EffectiveCost is:

   a) BilledCost excludes tax; EffectiveCost includes it
   b) BilledCost reflects what appears on the monthly invoice — the actual cash paid, including upfront commitment purchases in the month they occur and nothing in subsequent months; EffectiveCost amortises upfront commitment payments across the commitment period — a $12,000 annual Reserved Instance upfront payment shows as $1,000/month in EffectiveCost; for internal showback and cost allocation, EffectiveCost is always correct because it represents the true economic cost of each month's usage; BilledCost is used only to match the invoice
   c) EffectiveCost always equals ListCost minus all discounts
   d) BilledCost is the cost before enterprise discount adjustments; EffectiveCost is after

2. The FOCUS `ChargeCategory = 'Purchase'` rows should be excluded from monthly spend reports because:

   a) Purchase rows represent tax charges that are not engineering-controllable
   b) A commitment purchase (Reserved Instance or Savings Plan) is a one-time cost event in the month of purchase; including Purchase rows in monthly spend summaries causes a spike in the purchase month and makes that month look 2-3× more expensive; the actual cost of the commitment is already represented in subsequent months' EffectiveCost (as amortised charges on Usage rows); including both the Purchase row and the amortised Usage rows counts the same commitment twice; for monthly reporting, filter ChargeCategory = 'Usage' and use EffectiveCost
   c) Purchase rows do not contain ResourceId and cannot be allocated to teams
   d) Purchase rows are only generated by AWS; Azure and GCP do not emit them

3. DuckDB is preferred over a traditional SQL database for local billing analysis because:

   a) DuckDB supports the FOCUS schema natively and validates billing data automatically
   b) DuckDB reads Parquet and CSV files directly without loading them into a database server — a 500MB monthly FOCUS export can be queried in under 2 seconds locally; it embeds in a Python script with `import duckdb` and no server setup; for ad-hoc billing investigation (find the top cost resource, calculate savings rate, identify untagged cost), DuckDB gives answers in seconds that would take 10-30 minutes to set up with a traditional database; the tradeoff is that DuckDB is single-node — for multi-year, multi-cloud billing data exceeding available RAM, a data warehouse (BigQuery, Snowflake) is appropriate
   c) DuckDB can automatically convert AWS CUR to FOCUS format without transformation
   d) Cloud providers export billing data only in Parquet format; DuckDB is the only tool that reads Parquet

4. When 34% of Brewbase's cloud cost is untagged, the correct first action is:

   a) Purchase a third-party cost management tool that uses ML to auto-tag resources
   b) Query the untagged cost by ServiceName to identify the largest untagged services, then mandate retroactive tagging of existing untagged resources (S3 buckets, EC2 instances, RDS clusters) and implement a preventive control — an AWS Service Control Policy or Azure Policy that denies creation of resources without required tags (team, environment, service); without retroactive tagging, the existing 34% untagged cost persists indefinitely; without a preventive control, new untagged resources are created continuously; both are needed
   c) Write an automated script that guesses tags based on resource names
   d) Accept untagged cost as a shared cost and allocate it proportionally to all teams

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Download a sample AWS CUR 2.0 export (available as a sample dataset from the AWS documentation). Using DuckDB, write queries to find: (a) top 5 services by cost; (b) percentage of cost that is untagged (no `resourceTags/user:team` value); (c) the difference between `lineItem/BlendedCost` and `lineItem/UnblendedCost` for a specific resource — explain what this difference represents.
2. The FinOps Foundation publishes the FOCUS specification at focus.finops.org. Read the specification for two columns not covered in this lesson (`SkuId` and `PricingCategory`). What information do they contain? When would you use `PricingCategory` in a billing analysis query?
3. For Brewbase's billing data: write a DuckDB query that produces a weekly cost trend for the past 13 weeks, broken down by ChargeCategory = 'Usage', ServiceCategory (compute, storage, networking), and tag `environment` (production, staging, development). What would you expect the production:staging:development cost ratio to be for a well-governed FinOps organisation?

## 9. Lesson summary

Cloud billing data is a dataset, not a simple invoice. FOCUS (FinOps Open Cost and Usage Specification) normalises billing data from AWS, Azure, and GCP into a common schema with five cost columns (ListCost, BilledCost, EffectiveCost, AmortisedCost), standard dimensions (ChargeCategory, ServiceName, ResourceId, Tags), and consistent semantics. Use EffectiveCost for internal allocation and trend analysis; use BilledCost only for invoice reconciliation; exclude ChargeCategory = 'Purchase' and 'Tax' from engineering cost reports. DuckDB enables fast local analysis of Parquet billing exports without infrastructure. The first query every FinOps practitioner should run: untagged cost percentage — if it exceeds 10%, tagging is the highest priority.

## 10. Further learning

- [FOCUS specification: focus.finops.org](https://focus.finops.org/)
- [AWS Cost and Usage Report 2.0 documentation](https://docs.aws.amazon.com/cur/latest/userguide/what-is-cur.html)
- [DuckDB documentation](https://duckdb.org/docs/)
- [FinOps Open Cost and Usage Specification GitHub](https://github.com/FinOps-Open-Cost-and-Usage-Spec/FOCUS_Spec)

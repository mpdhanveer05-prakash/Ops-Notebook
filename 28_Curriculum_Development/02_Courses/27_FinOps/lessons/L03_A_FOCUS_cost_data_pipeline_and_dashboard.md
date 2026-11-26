---
id: C27-L03
title: "A FOCUS cost-data pipeline and dashboard"
course: C27
module: C27-M1
lesson_number: 3
status: draft
validated_on: null
level: intermediate
type: lab
estimated_minutes: 120
---

## 1. Lesson introduction

A one-off DuckDB query answers an ad-hoc question. A repeating pipeline answers the same question every day, automatically, with fresh data. This lesson builds a complete FOCUS cost data pipeline: export billing data from the cloud provider, normalise it to FOCUS format, load it incrementally into a Parquet store, and visualise it in Grafana. The result is a living cost dashboard that engineers can query without asking the FinOps team.

## 2. Prerequisites

- C27-L02: Reading a cloud bill (FOCUS schema)
- Familiarity with Python and basic SQL
- Docker Compose environment

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure an AWS Cost and Usage Report (CUR 2.0) export to S3
2. Write a Python pipeline that normalises CUR 2.0 to FOCUS format and stores it as Parquet
3. Implement incremental loading so the pipeline processes only new data each run
4. Create a Grafana dashboard that queries the FOCUS Parquet store via a DuckDB data source

## 4. Conceptual explanation

### Pipeline architecture

```
AWS CUR 2.0 (S3) → Python normaliser → FOCUS Parquet (local/S3)
                                                      ↓
                                    Grafana + DuckDB data source
```

Three design decisions drive this architecture:

1. **Parquet over CSV** — columnar storage; 10× compression vs CSV; DuckDB reads it directly; pushes predicate filtering to the file level (only reads the `EffectiveCost` column, not all columns)
2. **Incremental loading** — billing exports are updated daily; reprocessing all historical data each run wastes compute; track the last processed partition (year/month) and only process new data
3. **DuckDB in Grafana** — the Grafana DuckDB plugin (community-supported) allows Grafana to execute SQL directly against Parquet files; zero additional infrastructure; for multi-user organisations, use ClickHouse or BigQuery instead

### CUR 2.0 schema → FOCUS mapping (AWS)

| CUR 2.0 column | FOCUS column | Notes |
|---|---|---|
| `lineItem/UsageStartDate` | `ChargePeriodStart` | Rename |
| `lineItem/UnblendedCost` | `BilledCost` | Unblended = per-resource rate without blended family rate |
| `lineItem/NetUnblendedCost` | `EffectiveCost` | Net = after Enterprise Discount Program |
| `pricing/publicOnDemandCost` | `ListCost` | On-demand price with no discounts |
| `lineItem/LineItemType` | `ChargeCategory` | Map: `Usage` → `Usage`, `Tax` → `Tax`, `RIFee` → `Purchase`, `DiscountedUsage` → `Usage` |
| `lineItem/ProductCode` | `ServiceName` | e.g., `AmazonEC2` → `Amazon EC2` |
| `lineItem/ResourceId` | `ResourceId` | ARN |
| `resourceTags/user:*` | `Tags` | All `resourceTags/user:` prefixed columns → Tags map |

### Incremental loading pattern

```python
import os
import json
from pathlib import Path
from datetime import datetime

STATE_FILE = "pipeline_state.json"

def load_state() -> dict:
    if Path(STATE_FILE).exists():
        with open(STATE_FILE) as f:
            return json.load(f)
    return {"last_processed_partition": None}

def save_state(state: dict):
    with open(STATE_FILE, "w") as f:
        json.dump(state, f)

def get_partitions_to_process(s3_prefix: str, last_processed: str | None) -> list[str]:
    """Return list of S3 partition prefixes newer than last_processed."""
    # In practice: list S3 objects and filter by partition date
    # Partitions are named: year=2026/month=10/
    all_partitions = list_s3_partitions(s3_prefix)
    if last_processed is None:
        return all_partitions
    return [p for p in all_partitions if p > last_processed]
```

### Full pipeline

```python
import duckdb
import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq
from pathlib import Path

FOCUS_SCHEMA = {
    "BillingPeriodStart": "timestamp",
    "ChargePeriodStart": "timestamp",
    "ChargePeriodEnd": "timestamp",
    "BilledCost": "float64",
    "EffectiveCost": "float64",
    "ListCost": "float64",
    "ChargeCategory": "string",
    "ChargeSubcategory": "string",
    "ServiceName": "string",
    "ServiceCategory": "string",
    "ResourceId": "string",
    "ResourceName": "string",
    "RegionId": "string",
    "AvailabilityZone": "string",
    "UsageUnit": "string",
    "UsageQuantity": "float64",
    "CommitmentDiscountId": "string",
    "Tags_team": "string",        # flattened tag
    "Tags_service": "string",     # flattened tag
    "Tags_environment": "string", # flattened tag
}

def normalise_cur_to_focus(cur_df: pd.DataFrame) -> pd.DataFrame:
    """Map AWS CUR 2.0 columns to FOCUS schema."""

    # ChargeCategory mapping
    charge_category_map = {
        "Usage": "Usage",
        "Tax": "Tax",
        "RIFee": "Purchase",
        "DiscountedUsage": "Usage",
        "BundledDiscount": "Adjustment",
        "Credit": "Credit",
        "Refund": "Adjustment",
        "Fee": "Purchase",
        "SavingsPlanCoveredUsage": "Usage",
        "SavingsPlanRecurringFee": "Purchase",
        "SavingsPlanUpfrontFee": "Purchase",
    }

    focus_df = pd.DataFrame()
    focus_df["BillingPeriodStart"] = pd.to_datetime(cur_df["bill/BillingPeriodStartDate"])
    focus_df["ChargePeriodStart"] = pd.to_datetime(cur_df["lineItem/UsageStartDate"])
    focus_df["ChargePeriodEnd"] = pd.to_datetime(cur_df["lineItem/UsageEndDate"])
    focus_df["BilledCost"] = cur_df["lineItem/UnblendedCost"].astype(float)
    focus_df["EffectiveCost"] = cur_df["lineItem/NetUnblendedCost"].fillna(
        cur_df["lineItem/UnblendedCost"]
    ).astype(float)
    focus_df["ListCost"] = cur_df["pricing/publicOnDemandCost"].fillna(0).astype(float)
    focus_df["ChargeCategory"] = cur_df["lineItem/LineItemType"].map(charge_category_map).fillna("Usage")
    focus_df["ServiceName"] = cur_df["lineItem/ProductCode"].str.replace("Amazon", "Amazon ", regex=False)
    focus_df["ResourceId"] = cur_df["lineItem/ResourceId"]
    focus_df["RegionId"] = cur_df["product/region"]
    focus_df["UsageUnit"] = cur_df["pricing/unit"]
    focus_df["UsageQuantity"] = cur_df["lineItem/UsageAmount"].astype(float)

    # Flatten tags
    tag_cols = [c for c in cur_df.columns if c.startswith("resourceTags/user:")]
    for col in tag_cols:
        tag_name = col.replace("resourceTags/user:", "Tags_")
        focus_df[tag_name] = cur_df[col]

    return focus_df

def write_parquet_partition(df: pd.DataFrame, output_dir: str, year: int, month: int):
    """Write FOCUS data as Parquet, partitioned by year/month."""
    partition_dir = Path(output_dir) / f"year={year}" / f"month={month:02d}"
    partition_dir.mkdir(parents=True, exist_ok=True)

    table = pa.Table.from_pandas(df)
    pq.write_table(
        table,
        partition_dir / "data.parquet",
        compression="snappy",
    )
    print(f"Wrote {len(df):,} rows to {partition_dir}")
```

### Grafana dashboard query examples

With the Grafana DuckDB plugin connected to the FOCUS Parquet directory:

```sql
-- Weekly cost trend (last 13 weeks)
SELECT
    DATE_TRUNC('week', ChargePeriodStart) AS week,
    Tags_environment AS environment,
    SUM(EffectiveCost) AS cost
FROM read_parquet('/data/focus/**/*.parquet', hive_partitioning=true)
WHERE ChargeCategory = 'Usage'
  AND ChargePeriodStart >= NOW() - INTERVAL 91 DAYS
GROUP BY week, environment
ORDER BY week
```

```sql
-- Top 10 cost anomalies: week-over-week increase by service
WITH weekly AS (
    SELECT
        DATE_TRUNC('week', ChargePeriodStart) AS week,
        ServiceName,
        SUM(EffectiveCost) AS cost
    FROM read_parquet('/data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
    GROUP BY week, ServiceName
),
comparison AS (
    SELECT
        ServiceName,
        cost AS this_week,
        LAG(cost) OVER (PARTITION BY ServiceName ORDER BY week) AS last_week
    FROM weekly
    WHERE week = DATE_TRUNC('week', NOW()) OR week = DATE_TRUNC('week', NOW()) - INTERVAL 7 DAYS
)
SELECT
    ServiceName,
    this_week,
    last_week,
    this_week - last_week AS delta,
    ROUND((this_week - last_week) / last_week * 100, 1) AS pct_change
FROM comparison
WHERE last_week > 0
ORDER BY delta DESC
LIMIT 10
```

## 5. Architecture and working principles

```mermaid
graph TD
    CUR["AWS CUR 2.0\n(daily export to S3)"]
    LAMBDA["Normaliser\n(Python Lambda / cron job)"]
    PARQUET["FOCUS Parquet\n(S3 or EFS)"]
    DUCKDB_GF["DuckDB plugin\nin Grafana"]
    DASH["Cost dashboard\n(Grafana)"]
    ALERT["Grafana alerts\n(cost spike > 20%)"]
    ENG["Engineering teams"]

    CUR -->|"daily trigger"| LAMBDA
    LAMBDA -->|"normalise + write"| PARQUET
    PARQUET --> DUCKDB_GF
    DUCKDB_GF --> DASH
    DASH --> ALERT
    ALERT -->|"Slack / PagerDuty"| ENG

    style PARQUET fill:#e65100,color:#fff
    style DASH fill:#1565c0,color:#fff
```

## 6. Lab: Building Brewbase's cost pipeline

**Lab C27-LAB03: FOCUS cost data pipeline**

This lab references a local simulation of billing data. No cloud provider account required.

```bash
# Lab setup (not executed — reference)
# docker compose up -d grafana

# Directory structure:
# brewbase-finops/
#   data/
#     focus/
#       year=2026/month=10/data.parquet
#       year=2026/month=11/data.parquet
#   pipeline.py
#   grafana/
#     dashboards/
#       cost_overview.json
```

```python
# Generate sample FOCUS data for local testing (not executed — reference)
# python generate_sample_data.py

import duckdb
import pandas as pd
import numpy as np
from datetime import datetime, timedelta
import pyarrow as pa
import pyarrow.parquet as pq
from pathlib import Path

def generate_sample_focus_data(year: int, month: int, n_rows: int = 100_000):
    """Generate realistic sample FOCUS billing data."""
    rng = np.random.default_rng(seed=year * 100 + month)

    # Date range for the month
    start = datetime(year, month, 1)
    end = start + timedelta(days=30)
    dates = pd.date_range(start, end, periods=n_rows)

    services = {
        "Amazon EC2": ("Compute", 0.40),
        "Amazon S3": ("Storage", 0.12),
        "Amazon RDS": ("Database", 0.18),
        "Amazon CloudFront": ("Networking", 0.08),
        "Amazon ElastiCache": ("Database", 0.07),
        "AWS Lambda": ("Compute", 0.05),
        "Amazon EKS": ("Compute", 0.10),
    }

    service_names = list(services.keys())
    service_weights = [v[1] for v in services.values()]

    chosen_services = rng.choice(service_names, size=n_rows, p=service_weights)
    base_costs = rng.exponential(scale=5.0, size=n_rows)

    teams = ["platform", "orders", "payments", "analytics", None]
    team_weights = [0.25, 0.30, 0.20, 0.15, 0.10]  # 10% untagged

    df = pd.DataFrame({
        "BillingPeriodStart": datetime(year, month, 1),
        "ChargePeriodStart": dates,
        "ChargeCategory": rng.choice(
            ["Usage", "Usage", "Usage", "Tax", "Credit"],
            size=n_rows, p=[0.90, 0.00, 0.00, 0.07, 0.03]  # simplified
        ),
        "ServiceName": chosen_services,
        "ServiceCategory": [services[s][0] for s in chosen_services],
        "EffectiveCost": base_costs,
        "BilledCost": base_costs * rng.uniform(0.95, 1.05, size=n_rows),
        "ListCost": base_costs * rng.uniform(1.1, 1.4, size=n_rows),
        "ResourceId": [f"arn:aws:ec2:ap-south-1:123456789:instance/i-{i:08x}" for i in range(n_rows)],
        "RegionId": rng.choice(["ap-south-1", "us-east-1", "eu-west-1"], size=n_rows),
        "Tags_team": rng.choice(teams, size=n_rows, p=team_weights),
        "Tags_environment": rng.choice(["production", "staging", "development"], size=n_rows, p=[0.70, 0.20, 0.10]),
        "Tags_service": rng.choice(["orders-api", "payment-service", "menu-service", "analytics"], size=n_rows),
        "UsageUnit": "Hrs",
        "UsageQuantity": rng.uniform(0.1, 100, size=n_rows),
    })

    return df

# Write October and November 2026 data
for year, month in [(2026, 10), (2026, 11)]:
    df = generate_sample_focus_data(year, month)
    out_dir = Path(f"data/focus/year={year}/month={month:02d}")
    out_dir.mkdir(parents=True, exist_ok=True)
    pq.write_table(pa.Table.from_pandas(df), out_dir / "data.parquet")
```

```python
# Query the generated data with DuckDB (not executed — reference)
import duckdb

conn = duckdb.connect()

# Total cost by service
result = conn.execute("""
    SELECT
        ServiceName,
        SUM(EffectiveCost) AS total_cost,
        COUNT(*) AS line_items
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
    GROUP BY ServiceName
    ORDER BY total_cost DESC
""").df()

print(result)

# Untagged cost percentage
untagged = conn.execute("""
    SELECT
        ROUND(
            SUM(CASE WHEN Tags_team IS NULL THEN EffectiveCost ELSE 0 END) /
            SUM(EffectiveCost) * 100,
            1
        ) AS untagged_pct
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
""").fetchone()

print(f"Untagged cost: {untagged[0]}%")
```

## 7. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Including Purchase rows in monthly totals | Spike in commitment purchase month | Filter `ChargeCategory = 'Usage'` in all monthly reports |
| Mixing BilledCost and EffectiveCost | Reserved Instance team looks "free" after purchase month | Pick one; label it in the dashboard title |
| Not using Hive partitioning when reading | DuckDB reads all Parquet files even when date filter is applied | Add `hive_partitioning=true` to `read_parquet()` |
| Re-processing all historical data on each run | Pipeline takes 30 minutes; runs every hour | Track `last_processed_partition` in state file; only process new data |
| CUR tags have different cases ("Team" vs "team") | Tag queries return NULLs unexpectedly | Normalise tag keys to lowercase in the FOCUS normaliser |

## 8. Knowledge check

1. The FOCUS pipeline uses Parquet (not CSV) for the output store because:

   a) DuckDB cannot read CSV files
   b) Parquet is a columnar format: when a query reads only `EffectiveCost` and `ServiceName` from a file with 100 columns, Parquet reads only those two columns from disk; a row-based CSV must read all 100 columns to access any two; for billing data with 100+ columns and millions of rows, this reduces query time from seconds to milliseconds; Parquet also compresses 5-10× better than CSV (billing data has many repeated string values); the Hive partitioning pattern (year=2026/month=10/) allows DuckDB to skip entire month directories when the query has a date filter
   c) Cloud providers export billing data only in Parquet format
   d) Parquet is required by the FOCUS specification

2. Incremental loading (tracking `last_processed_partition`) is needed because:

   a) DuckDB cannot process more than one month of billing data at a time
   b) AWS exports updated CUR data daily throughout the billing month as usage is metered and credits are applied; a pipeline that reprocesses all historical data on each run wastes compute time proportional to the number of months of history (a 2-year history means processing 24 months even if only today's data changed); incremental loading processes only new or updated partitions, keeping pipeline runtime constant regardless of history size; the tradeoff is complexity — the pipeline must track state and handle re-processing when corrections arrive (e.g., a retroactive credit that modifies a closed month)
   c) AWS CUR exports only the current month; historical data is not available for re-processing
   d) Incremental loading is a Parquet optimisation that reduces file size

3. Using Hive partitioning (`hive_partitioning=true`) in DuckDB reads means:

   a) DuckDB automatically converts Hive query plans to DuckDB syntax
   b) DuckDB interprets the directory structure `year=2026/month=10/` as partition columns; when a query includes `WHERE year=2026 AND month=10`, DuckDB reads only the files in that directory and skips all others; for a 24-month billing history, a query for a single month reads 1/24th of the data; without `hive_partitioning=true`, DuckDB reads all files in all directories and applies the filter after reading all data, eliminating the performance benefit of partitioning
   c) Hive partitioning replicates billing data to multiple nodes for redundancy
   d) DuckDB uses Hive's cost-based optimiser when `hive_partitioning=true` is set

4. The recommended Grafana dashboard shows weekly cost trend by environment (production, staging, development) because:

   a) Cloud providers bill separately by environment; weekly is the minimum granularity
   b) Weekly granularity smooths out day-of-week patterns (weekend usage drops for staging/development but not production); separating by environment reveals if staging or development costs are growing unexpectedly (a well-governed organisation expects production to be 60-80% of total cost, staging 15-25%, and development 5-15%); if staging exceeds these ratios, it usually indicates non-production environments running at production scale 24/7 instead of being scheduled off on nights and weekends; daily granularity shows noise; monthly granularity is too slow for anomaly detection
   c) Grafana requires weekly aggregation for time-series panels
   d) FOCUS billing data is only available at weekly granularity

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Implement the full pipeline: generate 3 months of sample FOCUS data using the `generate_sample_focus_data` function above. Write the incremental loading logic that tracks the last processed partition in `pipeline_state.json`. Add a new month's data and verify only the new month is processed.
2. Add a Grafana dashboard panel showing untagged cost as a percentage of total cost, with a red threshold alert at 15%. Write the DuckDB SQL for this panel.
3. Extend the FOCUS normaliser to handle GCP billing export format. Research GCP's BigQuery billing export schema (available in GCP documentation). Map three GCP-specific columns (`service.description`, `sku.description`, `labels`) to their FOCUS equivalents. What GCP column maps to FOCUS `EffectiveCost`?

## 10. Lesson summary

A FOCUS cost pipeline converts cloud provider billing exports (AWS CUR, Azure usage details, GCP BigQuery billing) into a normalised Parquet store that any tool can query. The core pattern: export daily, normalise to FOCUS schema, write partitioned Parquet, track state for incremental loading. DuckDB with Hive partitioning reads the Parquet store efficiently without infrastructure. Grafana with a DuckDB plugin provides dashboards and alerts. The two most valuable first queries: top cost by service and untagged cost percentage. The two most common errors: mixing cost types (BilledCost vs. EffectiveCost) and including Purchase rows in monthly totals.

## 11. Further learning

- [DuckDB Parquet documentation](https://duckdb.org/docs/guides/import/parquet_import.html)
- [AWS CUR 2.0 to FOCUS mapping guide — FinOps Foundation](https://focus.finops.org/)
- [Grafana DuckDB plugin](https://grafana.com/grafana/plugins/juaancruz-duckdb-datasource/)
- [Apache Parquet specification](https://parquet.apache.org/docs/)

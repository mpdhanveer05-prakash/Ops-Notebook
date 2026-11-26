---
id: C27-L08
title: "Anomaly detection and cost-spike investigation"
course: C27
module: C27-M3
lesson_number: 8
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 100
---

## 1. Lesson introduction

A cost spike — a sudden, unexpected increase in cloud spend — is one of the most disruptive events in a FinOps practice. Without anomaly detection, it appears on the month-end bill and is too late to fix. With anomaly detection, it appears within 24-48 hours and can be investigated and resolved before it multiplies. This lesson covers statistical anomaly detection methods for cost data, the investigation workflow for a cost spike, and two canonical spike root causes: runaway NAT gateway charges and log ingestion explosions.

## 2. Prerequisites

- C27-L07: Budgets, forecasts and cost estimates before deployment
- C27-L03: A FOCUS cost data pipeline and dashboard

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Implement a rolling median anomaly detector for daily cost data
2. Distinguish anomaly types: spike (single day), trend (sustained growth), and step-change (level shift)
3. Investigate a cost spike from alert to root cause using billing data
4. Identify the top five cost spike patterns in cloud-native systems and their fixes

## 4. Conceptual explanation

### Why rolling median beats rolling average

**Rolling average** anomaly detection: flag a day if its cost > mean(last N days) × threshold. Problem: a single spike day inflates the mean for N subsequent days, causing the anomaly detector to lower its threshold just after the event (the spike makes future comparisons look "normal"). This is the masking problem.

**Rolling median** is resistant to outliers: a spike day does not change the median (the 50th percentile) of the surrounding N days. The median stays stable, so the anomaly threshold stays stable.

```python
import duckdb
import pandas as pd
import numpy as np

def detect_cost_anomalies(
    parquet_path: str,
    lookback_days: int = 14,
    threshold_multiplier: float = 1.5
) -> pd.DataFrame:
    """
    Flag days where cost > median(last N days) × threshold.
    Returns DataFrame of anomaly days with severity.
    """
    conn = duckdb.connect()

    daily_cost = conn.execute(f"""
        SELECT
            DATE_TRUNC('day', ChargePeriodStart) AS day,
            SUM(EffectiveCost) AS cost
        FROM read_parquet('{parquet_path}', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
        GROUP BY day
        ORDER BY day
    """).df()

    # Rolling median using pandas
    daily_cost['rolling_median'] = (
        daily_cost['cost']
        .rolling(window=lookback_days, min_periods=7)
        .median()
    )

    daily_cost['threshold'] = daily_cost['rolling_median'] * threshold_multiplier
    daily_cost['is_anomaly'] = daily_cost['cost'] > daily_cost['threshold']
    daily_cost['severity'] = (
        daily_cost['cost'] / daily_cost['rolling_median'] - 1
    ) * 100  # % above median

    return daily_cost[daily_cost['is_anomaly']].copy()

anomalies = detect_cost_anomalies('data/focus/**/*.parquet')
print(f"Found {len(anomalies)} anomaly days")
print(anomalies[['day', 'cost', 'rolling_median', 'severity']].to_string(index=False))
```

### Anomaly types

**Spike** (one-day anomaly): cost returns to normal the next day.
- Root cause: one-time event (a runaway job, a data migration, a load test)
- Investigation: zoom into the anomaly day and compare service-level cost to the previous day

**Trend** (sustained growth): cost grows week-over-week, each week slightly higher.
- Root cause: organic growth (more users) or gradual drift (log retention period changed from 7 to 30 days)
- Detection: slope of linear regression > expected growth rate

**Step-change** (sudden level shift): cost jumps on a specific day and stays at the new level.
- Root cause: a configuration change (a new service deployed, a replication factor increased, a retention policy changed)
- Detection: compare median(last 7 days) to median(7 days before the step)

```python
def classify_anomaly_type(
    daily_cost: pd.DataFrame,
    anomaly_day: pd.Timestamp
) -> str:
    """Classify an anomaly as spike, trend, or step-change."""
    idx = daily_cost[daily_cost['day'] == anomaly_day].index[0]

    # Look at 7 days after the anomaly
    if idx + 7 >= len(daily_cost):
        return "spike"  # not enough data to classify further

    after_cost = daily_cost.loc[idx+1:idx+7, 'cost'].mean()
    before_cost = daily_cost.loc[idx-7:idx-1, 'cost'].mean()
    anomaly_cost = daily_cost.loc[idx, 'cost']

    if after_cost < anomaly_cost * 0.7 and after_cost < before_cost * 1.2:
        return "spike"
    elif after_cost > before_cost * 1.3:
        return "step-change"
    else:
        return "trend"
```

### Investigation workflow: spike to root cause

**Step 1: Confirm the anomaly**

```python
# Compare anomaly day to same day last week
def compare_to_baseline(conn, anomaly_date: str, baseline_date: str):
    return conn.execute(f"""
        SELECT
            ServiceName,
            SUM(CASE WHEN DATE(ChargePeriodStart) = '{anomaly_date}'
                     THEN EffectiveCost ELSE 0 END) AS anomaly_day_cost,
            SUM(CASE WHEN DATE(ChargePeriodStart) = '{baseline_date}'
                     THEN EffectiveCost ELSE 0 END) AS baseline_cost,
            SUM(CASE WHEN DATE(ChargePeriodStart) = '{anomaly_date}'
                     THEN EffectiveCost ELSE 0 END) -
            SUM(CASE WHEN DATE(ChargePeriodStart) = '{baseline_date}'
                     THEN EffectiveCost ELSE 0 END) AS delta
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
          AND DATE(ChargePeriodStart) IN ('{anomaly_date}', '{baseline_date}')
        GROUP BY ServiceName
        HAVING delta > 10
        ORDER BY delta DESC
    """).df()
```

**Step 2: Drill into the spike service**

Once the service is identified (e.g., "AWS Data Transfer" is $4,200 on the anomaly day vs. $180 normally):

```python
# Drill into usage type within the service
def drill_into_service(conn, service_name: str, anomaly_date: str):
    return conn.execute(f"""
        SELECT
            ResourceId,
            ResourceName,
            UsageUnit,
            SUM(UsageQuantity) AS total_usage,
            SUM(EffectiveCost) AS cost
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
          AND ServiceName = '{service_name}'
          AND DATE(ChargePeriodStart) = '{anomaly_date}'
        GROUP BY ResourceId, ResourceName, UsageUnit
        ORDER BY cost DESC
        LIMIT 20
    """).df()
```

**Step 3: Correlate with deployment events**

After identifying the resource (e.g., NAT gateway `nat-0abc123`), correlate with:
- Git deployment log: what was deployed on the anomaly day?
- CloudTrail: was the NAT gateway configuration changed?
- Application metrics: did request rate increase? Did a new data processing job run?

### Top five cost spike root causes

**1. NAT gateway data processing charges**

**Pattern:** AWS charges $0.045/GB for data processed through NAT gateway, in addition to the hourly charge.

**Spike trigger:** A service starts reading large objects from S3 through the NAT gateway instead of using an S3 VPC endpoint. Example: 100 GB/hour × 24 hours × $0.045 = $108/day → $3,240/month extra.

**Fix:** Create S3 VPC endpoints (free) for the VPC. Traffic to S3 bypasses NAT. Verify by checking NAT gateway data processing metrics in CloudWatch.

```hcl
# S3 VPC Gateway Endpoint (free, eliminates NAT gateway charges for S3)
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.ap-south-1.s3"
  vpc_endpoint_type = "Gateway"

  route_table_ids = [aws_route_table.private.id]
}
```

**2. Log ingestion explosion**

**Pattern:** A logging service (Elasticsearch, OpenSearch, Loki) charges per GB ingested. A debug log level deployed to production multiplies log volume by 10-100×.

**Spike trigger:** An engineer accidentally deployed with `LOG_LEVEL=DEBUG` to production. A service that generated 10 GB/day of logs now generates 850 GB/day.

**Investigation:**
```bash
# Find log volume by service (not executed — reference)
# kubectl logs deployment/orders-api --since=1h | wc -c
# CloudWatch Metrics → Logs → IncomingBytes by log group
```

**Fix:** Log level alert — alert when any production log group ingestion rate exceeds 2× its 7-day average. Auto-deploy fix via GitOps.

**3. Cross-AZ data transfer**

**Pattern:** AWS charges $0.01/GB for data transferred between availability zones within the same region. A service that communicates synchronously across AZs generates unexpected transfer costs.

**Spike trigger:** A Kubernetes deployment was changed from `topologySpreadConstraints` to `nodeAffinity`, allowing all pods to run in one AZ — but their downstream dependencies (Kafka, PostgreSQL) are in another AZ. Every request crosses an AZ boundary.

**Fix:** Restore topology spreading; or use Istio/Linkerd locality-aware routing to prefer same-AZ endpoints.

**4. Runaway batch job**

**Pattern:** An ETL job or machine learning training job that normally runs once weekly is accidentally triggered continuously (cron expression bug, retry loop).

**Spike trigger:** A cron job with expression `* * * * *` (every minute) instead of `0 * * * *` (every hour) processes 60× the expected data volume.

**Fix:** Circuit breaker for batch jobs — fail if the job ran successfully in the last N minutes (idempotency check). Budget alert at 150% daily average with PagerDuty escalation.

**5. Cascading retry storm**

**Pattern:** A downstream service is slow. All upstream services retry with high retry counts. The retried requests all succeed eventually — but the system processed 10× the normal request volume, with proportional cost.

**Spike trigger:** Database slow query caused orders-api p99 latency to spike to 5 seconds. The API gateway had a 30-second timeout with 3 retries. 100% of traffic retried 3 times. Database query cost (RDS I/O) 4× normal. Kafka producer had 10 retry attempts — message duplication caused double-processing of some events.

**Fix:** Retry budget (max 10% of requests), exponential backoff with jitter, circuit breaker. (See C26-L07.)

## 5. Architecture and working principles

```mermaid
graph TD
    FOCUS["FOCUS billing\n(daily export)"]
    DETECT["Anomaly detector\n(rolling median)"]
    ALERT["Slack/PagerDuty alert\n(within 24h)"]
    INVESTIGATE["Investigation queries\n(service → resource)"]
    CORR["Deployment event\ncorrelation"]
    FIX["Fix and verify\n(cost returns to baseline)"]

    FOCUS -->|"daily pipeline"| DETECT
    DETECT -->|"anomaly detected"| ALERT
    ALERT -->|"FinOps on-call"| INVESTIGATE
    INVESTIGATE -->|"root cause"| CORR
    CORR -->|"fix deployed"| FIX
    FIX -->|"cost normalised"| DETECT

    style ALERT fill:#c62828,color:#fff
    style INVESTIGATE fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**Stripe's billing anomaly system:** Stripe (payments company) built a production anomaly detection system for their cloud costs. They use a modified z-score (robust to outliers) with seasonal adjustment (Friday is typically lower spend than Monday). Their alert fires within 4 hours of a cost anomaly (using hourly billing data from AWS). The investigation workflow: automated Jira ticket creation with the anomaly chart attached, assigned to the team owning the highest-delta service. SLA: acknowledge within 1 hour, root cause within 4 hours.

**The Brewbase NAT gateway incident:** On a Tuesday, Brewbase's anomaly detector fired: data transfer cost was $4,200 vs. a $180 median (23× spike). Investigation: the `analytics` service had been updated to process order records directly from DynamoDB instead of from Kafka. The new code read DynamoDB in `ap-south-1` from an EC2 instance in a different VPC — traffic exited through the NAT gateway instead of using the DynamoDB VPC endpoint. 93 GB processed × $0.045 × 1,000 (DynamoDB records per batch) = the $4,200 charge. Fix: add a DynamoDB VPC endpoint. Cost returned to normal within 2 hours of the fix deployment.

## 7. Knowledge check

1. Rolling median is used instead of rolling average for anomaly detection because:

   a) The median is faster to compute than the mean for large billing datasets
   b) The rolling average is distorted by outlier days — a spike on Monday inflates the average for the next N days, raising the anomaly threshold and making Tuesday through Friday appear "normal" even if they are also elevated; the median is the 50th percentile and is not affected by outliers (one spike day does not change the median of a 14-day window); this means the anomaly threshold remains stable and correctly flags subsequent elevated days; this property is called "breakdown point" — the median has a 50% breakdown point (half the data can be outliers before the median is affected); the mean has a 0% breakdown point (one large outlier can arbitrarily inflate it)
   c) AWS billing exports provide data in formats that only support median calculation
   d) Cloud costs follow a lognormal distribution for which the median is the natural central tendency

2. A step-change anomaly differs from a spike in that:

   a) A step-change is always caused by a Terraform infrastructure change; a spike by a code deployment
   b) A spike is a one-day event that returns to baseline the next day; a step-change is a persistent level shift that remains elevated — cost jumps from $5,000/day to $8,000/day on a specific date and stays at $8,000/day; the step-change investigation targets what changed on that specific date (a new service deployed, a replication factor increased, a retention policy changed from 7 to 30 days); a spike investigation targets what ran on that one day (a one-time job, a runaway batch process, a one-off data migration); the classification affects the investigation approach and the urgency — a step-change that persists for 30 days is 30× more expensive than a spike
   c) Step-changes are detected by budget alerts; spikes by anomaly detection
   d) A step-change requires a code rollback; a spike requires infrastructure cleanup

3. The NAT gateway data processing charge becomes a spike root cause when:

   a) NAT gateway bandwidth exceeds the per-AZ limit, triggering overage charges
   b) Traffic that should use a VPC endpoint (which is free for S3 and DynamoDB within the same region) is instead routed through the NAT gateway, which charges $0.045/GB for processed data; a service reading 100 GB/hour from S3 through NAT costs $108/day ($3,240/month) in NAT processing fees alone — the same S3 traffic through a Gateway VPC endpoint is $0; this mistake happens when a new VPC is created without VPC endpoints for common services (S3, DynamoDB, Secrets Manager), or when a service is migrated between VPCs and the endpoint is not carried over; the investigation is straightforward: CloudWatch shows NAT gateway BytesOutToDestination spike
   c) NAT gateway charges increase when multiple EC2 instances share the same NAT gateway
   d) AWS charges additional NAT gateway fees when traffic crosses the 10 Gbps threshold

4. Correlating a cost spike with deployment events is important because:

   a) AWS billing API can automatically link charges to specific deployments
   b) Cost anomalies almost always have a proximate cause in a code or configuration change — a debug log level deployed to production, a new service that reads from S3 through NAT instead of a VPC endpoint, a cron expression bug that fires every minute instead of hourly; without correlating with deployments, the investigation would need to scan millions of billing line items looking for the changed resource without knowing when the change occurred; with deployment correlation (knowing "the anomaly started at 14:30 UTC on Tuesday and three deployments were made between 13:00 and 15:00 UTC"), the investigation narrows to the resources owned by those three deployments, which is a tractable search
   c) Cloud providers only issue refunds for cost spikes that coincide with deployment events
   d) Deployment correlation is required by AWS for billing dispute resolution

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Implement the full anomaly detection pipeline using the sample FOCUS data: (a) compute daily cost with DuckDB; (b) calculate the 14-day rolling median; (c) flag days where cost > 1.5× the rolling median; (d) for flagged days, run the drill-down query to identify the spike service. Add a Pandas test: inject an artificial spike on a specific date and verify the detector fires within 1 day.
2. Research AWS Cost Anomaly Detection (a managed service). How does its anomaly detection algorithm differ from the rolling median approach? What is the minimum time to detection? What is the minimum anomaly threshold (in $)? Compare to the custom DuckDB implementation — when would you use the managed service vs. the custom implementation?
3. Simulate the NAT gateway spike root cause: in a Docker Compose environment with a Python container and MinIO (S3-compatible), write a Python script that reads 1,000 files from MinIO using the MinIO Python SDK. Measure the data volume transferred. Calculate what this would cost on AWS NAT gateway ($0.045/GB). Calculate what it would cost through a VPC endpoint ($0). Explain why VPC endpoints are always the correct architecture for S3 and DynamoDB traffic within the same AWS region.

## 9. Lesson summary

Anomaly detection surfaces cost spikes within 24-48 hours rather than 30 days. Rolling median is more robust than rolling average because it is resistant to outlier distortion. Three anomaly types require different investigation approaches: spikes (one-day events, usually a runaway job or configuration mistake), step-changes (persistent level shifts, usually a new service or policy change), and trends (sustained growth, usually organic or a slow configuration drift). The investigation workflow — confirm the anomaly, compare to baseline, drill into the service, correlate with deployments — identifies root causes in 1-4 hours. The top cost spike root causes in cloud-native systems: NAT gateway data processing (use VPC endpoints), log ingestion explosions (monitor log group bytes ingested), cross-AZ transfer (topology spreading), runaway batch jobs (idempotency + circuit breakers), retry storms (retry budget).

## 10. Further learning

- [AWS Cost Anomaly Detection documentation](https://docs.aws.amazon.com/cost-management/latest/userguide/getting-started-ad.html)
- [NAT gateway data processing cost explained](https://aws.amazon.com/vpc/pricing/)
- [Rolling median algorithm (Pandas)](https://pandas.pydata.org/docs/reference/api/pandas.DataFrame.rolling.html)
- [FinOps Foundation: Anomaly Detection](https://www.finops.org/framework/capabilities/anomaly-management/)

---
id: C19-L18
title: "BigQuery for operations and billing data"
course: C19
module: C19-M5
lesson_number: 18
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

BigQuery is Google Cloud's serverless data warehouse: SQL queries over petabytes, no infrastructure to manage. For Brewbase, BigQuery serves two operational use cases: querying Cloud Logging and Cloud Monitoring exports to understand system behaviour at scale, and querying the Cloud Billing export to analyse and forecast infrastructure costs. This lesson covers creating a dataset, loading data, running SQL queries, understanding BigQuery billing (on-demand vs flat-rate), and exporting Cloud Billing to BigQuery for cost analysis.

## 2. Prerequisites

- C19-L17 completed: Cloud Logging and Cloud Monitoring basics
- SQL familiarity: SELECT, WHERE, GROUP BY, JOIN
- C19-L01 completed: Cloud Billing concepts

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a BigQuery dataset and load data from Cloud Storage
2. Run SQL queries using the BigQuery console and `bq` CLI
3. Explain on-demand vs flat-rate pricing and choose the correct mode for Brewbase
4. Configure Cloud Billing export to BigQuery and query actual spend by service and label
5. Set up a Cloud Logging export (log sink) to BigQuery for log analytics

## 4. Conceptual explanation

### BigQuery data model

| Concept | Description |
|---|---|
| **Project** | Billing and access control unit |
| **Dataset** | Logical container for tables; has a region and IAM policy |
| **Table** | Structured data; schema defined per column |
| **View** | Saved SQL query; no data stored |
| **Partitioned table** | Table split by date or column; reduces scan size and cost |
| **Clustered table** | Rows physically ordered by one or more columns; improves filter performance |

### BigQuery pricing

BigQuery has two compute pricing models:

| Model | Price | Best for |
|---|---|---|
| **On-demand** | Per TB scanned (pay per query) | Variable workloads, ad-hoc analysis |
| **Editions (Standard/Enterprise)** | Per slot-hour (committed capacity) | Consistent, high-volume query loads |

**Always partition and cluster tables** to minimise scanned bytes on on-demand. `SELECT *` on a 10 TB table costs ~$50 per run; `SELECT * WHERE _PARTITIONTIME = CURRENT_DATE()` on a date-partitioned table may scan 1 GB.

### Cloud Billing export to BigQuery

Enable the Cloud Billing export to send daily granular billing data to BigQuery:
- **Standard usage cost export**: service, SKU, project, labels, cost
- **Detailed usage cost export**: resource-level charges (per-VM, per-bucket)

```sql
-- Top 5 services by cost last 30 days
SELECT
  service.description AS service,
  ROUND(SUM(cost), 2) AS total_cost
FROM `billing_dataset.gcp_billing_export_v1_BILLING_ACCOUNT_ID`
WHERE DATE(_PARTITIONTIME) >= DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY)
GROUP BY service
ORDER BY total_cost DESC
LIMIT 5;
```

### Cloud Logging export to BigQuery (log sink)

A **log sink** exports matching log entries to BigQuery, Cloud Storage, or Pub/Sub. BigQuery sinks create a dataset with a table per day per log type. Query across days using wildcard tables (`_TABLE_SUFFIX`).

```sql
-- Count 5xx errors per day for the last 7 days
SELECT
  DATE(timestamp) AS day,
  COUNT(*) AS errors
FROM `logging_dataset.cloudaudit_googleapis_com_data_access_*`
WHERE _TABLE_SUFFIX >= FORMAT_DATE('%Y%m%d', DATE_SUB(CURRENT_DATE(), INTERVAL 7 DAY))
  AND httpRequest.status >= 500
GROUP BY day
ORDER BY day;
```

## 5. Architecture and working principles

```mermaid
%% BigQuery data flows for Brewbase
graph LR
    BILLING[Cloud Billing export] -->|daily| BQ_BILLING[BigQuery dataset\nbilling_analytics]
    LOGGING[Cloud Logging sink] -->|streaming| BQ_LOGS[BigQuery dataset\nlogs_analytics]
    MONITORING[Cloud Monitoring\nmetrics export] -->|export| BQ_METRICS[BigQuery dataset\nmetrics_analytics]

    BQ_BILLING --> COST_DASH[Cost dashboard\nLooker Studio]
    BQ_LOGS --> OP_QUERIES[Operational queries\nerror analysis\nslow query reports]
    BQ_METRICS --> TREND[Metric trend analysis\ncapacity planning]

    style BQ_BILLING fill:#4285f4,color:#fff
    style BQ_LOGS fill:#34a853,color:#fff
    style BQ_METRICS fill:#fbbc04
```

## 6. Real-world engineering examples

**The label cost attribution gap:** A team exported Cloud Billing to BigQuery and found that 40% of costs had no label attached. They queried `WHERE labels IS NULL GROUP BY service` and found the unlabelled costs were from Compute Engine disk snapshots and Cloud SQL storage — both created before labelling conventions were established. Adding labels to existing resources and updating the provisioning scripts brought unlabelled costs to 3%.

**The runaway BigQuery query:** A data analyst ran `SELECT * FROM large_table` on a 5 TB table with no WHERE clause. The on-demand query cost $25 and completed in 8 seconds. The team enabled **query cost controls** per user (maximum bytes billed per query) and required all production queries to use date partitions. They also moved to Enterprise edition flat-rate pricing, reducing predictable daily query costs by 60%.

**The log analytics win:** Instead of using grep over compressed log archives, the platform team exported Cloud Logging to BigQuery. When a customer complained about slow checkouts, a 5-line SQL query across 90 days of logs identified that slow checkouts correlated with requests from a specific CDN PoP. The root cause was an MTU mismatch on a network path that only affected that region.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# --- Enable BigQuery API ---
gcloud services enable bigquery.googleapis.com --project="$PROJECT"

# --- Create a dataset ---
bq --project_id="$PROJECT" mk \
  --dataset \
  --location=US \
  --description="Brewbase operational analytics" \
  brewbase_analytics

# --- Create a sample table and load data ---
bq --project_id="$PROJECT" mk \
  --table \
  brewbase_analytics.order_events \
  order_id:STRING,customer_id:STRING,order_total:FLOAT,status:STRING,created_at:TIMESTAMP

# Load sample data from Cloud Storage (or inline)
cat > /tmp/sample-orders.json <<'EOF'
{"order_id": "ORD-001", "customer_id": "USR-1", "order_total": 42.50, "status": "COMPLETED", "created_at": "2026-11-01T10:00:00Z"}
{"order_id": "ORD-002", "customer_id": "USR-2", "order_total": 15.00, "status": "CANCELLED", "created_at": "2026-11-01T10:05:00Z"}
{"order_id": "ORD-003", "customer_id": "USR-1", "order_total": 88.00, "status": "COMPLETED", "created_at": "2026-11-02T14:30:00Z"}
EOF

bq --project_id="$PROJECT" load \
  --source_format=NEWLINE_DELIMITED_JSON \
  brewbase_analytics.order_events \
  /tmp/sample-orders.json

# --- Run a query ---
bq --project_id="$PROJECT" query \
  --use_legacy_sql=false \
  'SELECT
    status,
    COUNT(*) AS count,
    ROUND(SUM(order_total), 2) AS total_revenue
   FROM `'"$PROJECT"'.brewbase_analytics.order_events`
   GROUP BY status
   ORDER BY count DESC'

# --- Create a date-partitioned table ---
bq --project_id="$PROJECT" mk \
  --table \
  --time_partitioning_type=DAY \
  --time_partitioning_field=created_at \
  --clustering_fields=status,customer_id \
  brewbase_analytics.order_events_partitioned \
  order_id:STRING,customer_id:STRING,order_total:FLOAT,status:STRING,created_at:TIMESTAMP

# --- Create a Cloud Logging export to BigQuery ---
# Requires Logging Admin role on the project
gcloud logging sinks create brewbase-bq-sink \
  bigquery.googleapis.com/projects/"$PROJECT"/datasets/brewbase_analytics \
  --log-filter='resource.type="cloud_run_revision"
   resource.labels.service_name="brewbase-orders-api"' \
  --description="Export Brewbase orders API logs to BigQuery" \
  --project="$PROJECT"

# Grant the sink service account permission to write to BigQuery
SINK_SA=$(gcloud logging sinks describe brewbase-bq-sink \
  --format="value(writerIdentity)" \
  --project="$PROJECT")
bq --project_id="$PROJECT" add-iam-policy-binding \
  --member="$SINK_SA" \
  --role="roles/bigquery.dataEditor" \
  brewbase_analytics

# --- Query billing export (once export is active, usually 24–48 hours) ---
# Replace BILLING_ACCOUNT_ID with your actual billing account ID
# bq --project_id="$PROJECT" query --use_legacy_sql=false "
# SELECT
#   service.description,
#   ROUND(SUM(cost), 2) AS total_cost
# FROM \`$PROJECT.billing_analytics.gcp_billing_export_v1_BILLING_ACCOUNT_ID\`
# WHERE DATE(_PARTITIONTIME) >= DATE_SUB(CURRENT_DATE(), INTERVAL 7 DAY)
# GROUP BY service.description
# ORDER BY total_cost DESC
# LIMIT 10"

# --- Cleanup ---
# bq --project_id="$PROJECT" rm -f -r brewbase_analytics
# gcloud logging sinks delete brewbase-bq-sink --quiet
```

## 8. Hands-on lab

See [labs/LAB18_BigQuery_for_Brewbase_analytics/README.md](../labs/LAB18_BigQuery_for_Brewbase_analytics/README.md).

**Goal:** Create a BigQuery dataset, load sample order events, run three SQL queries (revenue by status, top customers by spend, daily order count), create a partitioned table, and configure a Cloud Logging sink that exports Cloud Run logs to BigQuery. Query the logs table for errors.

**Success criteria:**
- SQL queries return correct results with no syntax errors
- Partitioned table created and queryable with a date filter
- Cloud Logging sink exports logs within 10 minutes
- Dataset deleted at lab end

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| `SELECT *` on large tables | High query cost and slow results | Always add `WHERE _PARTITIONTIME = CURRENT_DATE()` on partitioned tables |
| Wrong billing export table name | Query fails with "table not found" | Billing export table name contains billing account ID; check in BigQuery UI |
| Logging sink SA not granted BigQuery access | Logs not appearing in BigQuery | Grant `roles/bigquery.dataEditor` on the dataset to the sink's writer identity |
| Dataset region mismatch | Log sink cannot write to dataset | Logging sink and BigQuery dataset must be in the same region |
| Stale IAM cache on BigQuery | Grant applied but access denied | Wait up to 60 seconds for IAM to propagate |

## 10. Best practices

1. **Always partition and cluster BigQuery tables** — partition by date, cluster by frequently filtered columns; reduces cost and latency significantly.
2. **Enable column-level security for sensitive data** — BigQuery supports column-level access control via policy tags; use for PII fields.
3. **Use materialized views for repeated expensive queries** — a materialized view is precomputed and incrementally updated; query it instead of re-running the full aggregation.
4. **Monitor the BigQuery cost with the billing export** — query costs can grow quickly; set a project-level BigQuery quota per user to prevent runaway spend.
5. **Keep the billing export dataset in a separate billing project** — prevent the application service accounts from accessing billing data.
6. **Use Looker Studio (or Looker) for recurring dashboards** — BigQuery + Looker Studio is a low-code path to business dashboards without additional infrastructure.

## 11. Knowledge check

1. BigQuery on-demand pricing charges:
   a) Per hour of cluster uptime
   b) Per TB of data scanned by queries
   c) Per row inserted or updated
   d) A fixed monthly fee per dataset

2. A date-partitioned BigQuery table:
   a) Requires all queries to include a date filter
   b) Stores data in date-based partitions, allowing queries with date filters to scan only relevant partitions (reducing cost)
   c) Automatically deletes data older than 365 days
   d) Improves write throughput

3. A Cloud Logging sink:
   a) Exports logs to BigQuery, Cloud Storage, or Pub/Sub based on a filter
   b) Receives log data from Cloud Storage
   c) Is only available for Cloud Run logs
   d) Requires a Cloud Monitoring agent on each VM

4. The billing export to BigQuery:
   a) Shows real-time per-request costs
   b) Shows daily granular costs by service, SKU, project, and labels
   c) Only shows monthly invoice totals
   d) Requires BigQuery Admin to query

**Answers:** 1-b, 2-b, 3-a, 4-b

## 12. Practical assignment

1. Enable the **Cloud Billing detailed usage cost export** and query the resulting table to find the top 3 resources (VMs, buckets, Cloud SQL instances) by cost in the last 7 days.
2. Create a BigQuery **scheduled query** that runs daily at 06:00 UTC, inserts the previous day's order revenue summary from the Cloud Logging sink table into a reporting table, and sends the result to a Pub/Sub topic.
3. Build a **Looker Studio dashboard** connected to the BigQuery billing export dataset, showing daily cost by service, cumulative spend vs budget, and cost by label (project=brewbase).

## 13. Lesson summary

BigQuery is Google Cloud's serverless data warehouse for operational and billing analytics. On-demand pricing charges per TB scanned; always partition by date and cluster by filter columns to control cost. Cloud Billing export to BigQuery provides daily granular cost data queryable by service, SKU, and label — essential for cost attribution. Cloud Logging sinks export matching log entries to BigQuery for log analytics at scale. Create partitioned and clustered tables to minimise query cost. Monitor BigQuery query costs through the billing export; set per-user quotas to prevent runaway spend.

## 14. Further learning

- [BigQuery documentation](https://cloud.google.com/bigquery/docs) — loading data, SQL reference, and storage formats
- [Cloud Billing export to BigQuery](https://cloud.google.com/billing/docs/how-to/export-data-bigquery) — setup and schema reference
- [Cloud Logging export sinks](https://cloud.google.com/logging/docs/export) — sink types, filters, and schema
- [BigQuery pricing](https://cloud.google.com/bigquery/pricing) — on-demand vs editions, storage pricing
- [Partitioned tables](https://cloud.google.com/bigquery/docs/partitioned-tables) — partition types, filters, and partition expiration

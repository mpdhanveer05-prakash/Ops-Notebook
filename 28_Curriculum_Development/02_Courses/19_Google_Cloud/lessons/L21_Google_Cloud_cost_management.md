---
id: C19-L21
title: "Google Cloud cost management"
course: C19
module: C19-M6
lesson_number: 21
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

Google Cloud charges on a pay-as-you-go model: every resource running incurs a charge. Without active cost management, bills grow uncontrollably and engineers are afraid to experiment. This lesson teaches the tools and disciplines that keep Brewbase's cloud costs predictable: budget alerts (which notify but do not enforce), committed use discounts, Spot VMs, billing export analysis, and the organisational habits that prevent cost surprises.

## 2. Prerequisites

- C19-L01 completed: Billing accounts and projects
- C19-L18 completed: BigQuery billing export queries
- C19-L08 completed: Compute Engine (for CUD and Spot VM concepts)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Set a budget with alerting thresholds and explain what it does and does not do
2. Apply committed use discounts (CUDs) for Compute Engine and Cloud SQL
3. Identify Spot VM workloads in Brewbase and calculate potential savings
4. Use the BigQuery billing export to find cost anomalies by service and label
5. Implement organisational cost controls: label enforcement, project-level quotas, and resource cleanup automation

## 4. Conceptual explanation

### The budget is not a cap

A **budget** in Google Cloud sends notifications when spending crosses thresholds (50%, 90%, 100%, etc.) — it **does not stop resource creation**. To enforce a spending limit, you must respond to the Pub/Sub notification yourself: a Cloud Function that disables billing on the project, or simply alerts the team to take action.

**Budget thresholds:** configure multiple thresholds. The first at 50% catches runaway spending early; the last at 120% catches genuine forecasting gaps.

### Committed use discounts (CUDs)

**Committed use discounts** apply to Compute Engine and Cloud SQL when you commit to a specific resource type for 1 or 3 years:

| Resource | 1-year CUD | 3-year CUD |
|---|---|---|
| Compute Engine vCPU | 37% off | 55% off |
| Compute Engine RAM | 37% off | 55% off |
| Cloud SQL | 25% off | 52% off |

CUDs are **flexible**: you commit to a resource type (vCPU, RAM, SQL core) in a region, not to specific instances. Any matching usage in the region uses the commitment, even across different VMs.

**When to buy CUDs:** When you have a stable baseline of Compute Engine or Cloud SQL usage that runs continuously (at least 70% utilisation). Do not buy CUDs for peak-only or experimental workloads.

### Spot VMs

**Spot VMs** (formerly preemptible VMs) are spare compute capacity sold at up to 80–91% discount. They may be reclaimed by Google with 30 seconds notice when capacity is needed.

Spot-suitable Brewbase workloads:
- Batch data processing (nightly report generation)
- CI/CD build workers
- Non-critical dev/test environments
- Stateless Cloud Run jobs (Spot is not an option here; use Spot for GCE only)

Spot-unsuitable workloads:
- Primary database (Cloud SQL HA)
- Production web tier serving live users
- Long-running stateful services

### Cost attribution with labels

Labels are the key mechanism for cost attribution. Every resource should carry:
- `project=brewbase`
- `env=prod/staging/dev/lab`
- `team=platform/api/data`
- `owner=component` (for cleanup targeting)

Query BigQuery billing export for unlabelled resources and enforce labelling at resource creation through a Cloud Build step or organisation policy.

### Cost anomaly detection

The BigQuery billing export enables:
```sql
-- Day-over-day cost change per service
SELECT
  service.description,
  SUM(CASE WHEN DATE(_PARTITIONTIME) = DATE_SUB(CURRENT_DATE(), INTERVAL 1 DAY) THEN cost ELSE 0 END) AS yesterday,
  SUM(CASE WHEN DATE(_PARTITIONTIME) = DATE_SUB(CURRENT_DATE(), INTERVAL 2 DAY) THEN cost ELSE 0 END) AS two_days_ago,
  SAFE_DIVIDE(
    SUM(CASE WHEN DATE(_PARTITIONTIME) = DATE_SUB(CURRENT_DATE(), INTERVAL 1 DAY) THEN cost ELSE 0 END)
    - SUM(CASE WHEN DATE(_PARTITIONTIME) = DATE_SUB(CURRENT_DATE(), INTERVAL 2 DAY) THEN cost ELSE 0 END),
    SUM(CASE WHEN DATE(_PARTITIONTIME) = DATE_SUB(CURRENT_DATE(), INTERVAL 2 DAY) THEN cost ELSE 0 END)
  ) AS pct_change
FROM `billing_dataset.gcp_billing_export_v1_BILLING_ACCOUNT_ID`
WHERE DATE(_PARTITIONTIME) >= DATE_SUB(CURRENT_DATE(), INTERVAL 3 DAY)
GROUP BY service.description
HAVING ABS(pct_change) > 0.20
ORDER BY pct_change DESC;
```

## 5. Architecture and working principles

```mermaid
%% Cost management layers
graph TD
    SPEND[Actual spend] --> BILLING_EXPORT[BigQuery billing export\ndaily granular data]
    BILLING_EXPORT --> ANOMALY[Anomaly detection\nday-over-day query]
    BILLING_EXPORT --> LABEL_AUDIT[Label audit\nunlabelled resource report]

    BUDGET[Budget alerts\n50% / 90% / 100%] -->|Pub/Sub| ALERT_FN[Cloud Run function\nalert the team\nor disable billing]

    CUD[Committed use discounts\nCompute + Cloud SQL] --> COST_REDUCTION[Baseline cost\n37-55% lower]
    SPOT[Spot VMs\nbatch workloads] --> COST_REDUCTION

    style BILLING_EXPORT fill:#4285f4,color:#fff
    style COST_REDUCTION fill:#34a853,color:#fff
    style BUDGET fill:#fbbc04
```

## 6. Real-world engineering examples

**The forgotten Cloud NAT gateway:** A team finished a lab and deleted their VM and Cloud SQL instance but forgot to delete the Cloud NAT gateway. Cloud NAT charges per VM-hour of active mapping and per GB processed. With zero VMs attached, the charge was minimal — but multiplied across 20 developers each running monthly labs, the forgotten gateways accumulated USD 180/month. A weekly BigQuery query on billing export with `service.description = "Cloud Network Address Translation"` and `labels IS NULL` flagged the orphaned resources.

**The CUD sweet spot:** A platform team ran 24×7 baseline of 16 vCPUs and 64 GB RAM on Compute Engine for the production cluster. After 3 months of data showing consistent utilisation above 80%, they purchased a 3-year CUD for 16 vCPU and 64 GB RAM in `us-central1`. The monthly Compute Engine bill dropped from $1,200 to $540 — $660/month savings, $23,760 over the commitment period.

**The runaway Spot VM batch job:** A batch job was written to run 100 Spot VMs in parallel for 10 minutes. Due to a bug, the Spot VMs did not terminate after the job and ran for 72 hours before anyone noticed. Even with the 80% Spot discount, the bill was USD 2,400. The fix: add a `--metadata=shutdown-script` that exits the VM after the job completes, and a Cloud Monitoring alert on `compute.googleapis.com/instance/uptime` for the batch label exceeding 30 minutes.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
BILLING_ACCOUNT=$(gcloud beta billing projects describe "$PROJECT" \
  --format="value(billingAccountName)" | sed 's/billingAccounts\///')

# --- Create a budget with alerts ---
gcloud billing budgets create \
  --billing-account="$BILLING_ACCOUNT" \
  --display-name="Brewbase Labs Budget" \
  --budget-amount=50USD \
  --threshold-rule=percent=0.50 \
  --threshold-rule=percent=0.90 \
  --threshold-rule=percent=1.00 \
  --threshold-rule=percent=1.20

# --- List current committed use discounts ---
gcloud compute commitments list \
  --regions=us-central1 \
  --project="$PROJECT" 2>/dev/null || echo "No commitments found"

# --- Purchase a CUD (example — requires billing account access) ---
# gcloud compute commitments create brewbase-compute-cud \
#   --plan=12-month \
#   --region=us-central1 \
#   --resources=vcpu=4,memory=16GB \
#   --project="$PROJECT"

# --- Launch a Spot VM ---
gcloud compute instances create batch-worker \
  --zone=us-central1-a \
  --machine-type=e2-standard-4 \
  --provisioning-model=SPOT \
  --instance-termination-action=STOP \
  --network=brewbase-vpc \
  --subnet=app-subnet \
  --no-address \
  --service-account="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --scopes=cloud-platform \
  --metadata=shutdown-script='#!/bin/bash
    echo "Batch job complete; shutting down"
    # Job cleanup commands here
  ' \
  --project="$PROJECT"

# Check the Spot VM discount applied
gcloud compute instances describe batch-worker \
  --zone=us-central1-a \
  --format="value(scheduling.provisioningModel,scheduling.instanceTerminationAction)" \
  --project="$PROJECT"

# --- Query billing export for unlabelled resources ---
# (requires billing export configured; this is illustrative)
# bq --project_id="$PROJECT" query --use_legacy_sql=false "
# SELECT
#   service.description,
#   resource.name,
#   ROUND(SUM(cost), 2) AS cost
# FROM \`billing_dataset.gcp_billing_export_v1_${BILLING_ACCOUNT//[-]/}\`
# WHERE DATE(_PARTITIONTIME) >= DATE_SUB(CURRENT_DATE(), INTERVAL 7 DAY)
#   AND (labels IS NULL OR ARRAY_LENGTH(labels) = 0)
# GROUP BY service.description, resource.name
# HAVING cost > 1
# ORDER BY cost DESC
# LIMIT 20"

# --- Label all unlabelled resources (Compute Engine example) ---
gcloud compute instances list \
  --filter="NOT labels.project:*" \
  --format="value(name,zone)" \
  --project="$PROJECT" | \
  while read NAME ZONE; do
    echo "Unlabelled VM: $NAME in $ZONE"
    # gcloud compute instances add-labels "$NAME" --zone="$ZONE" \
    #   --labels="project=brewbase,env=lab,owner=c19-l21" --project="$PROJECT"
  done

# --- Cleanup ---
# gcloud compute instances delete batch-worker --zone=us-central1-a --quiet
```

## 8. Hands-on lab

See [labs/LAB21_Brewbase_cost_management/README.md](../labs/LAB21_Brewbase_cost_management/README.md).

**Goal:** Create a budget with four threshold alerts; query the BigQuery billing export (or a sample dataset) to find the top 5 services by cost and any unlabelled resources; launch a Spot VM batch job that self-terminates after completion; calculate the potential CUD savings for a hypothetical 24×7 workload.

**Success criteria:**
- Budget created with four thresholds visible in the Console
- BigQuery query returns top-5 services and unlabelled resource list
- Spot VM launches, runs the batch script, and terminates within 10 minutes
- CUD savings calculation documented showing 1-year and 3-year discount amounts

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Budget treated as a cap | Spending continues past 100% alert | Implement the budget Pub/Sub notification with an enforcement function |
| CUD purchased for peak, not baseline | CUD under-utilised; wasted commitment | Only commit on consistently utilised baseline; use on-demand for peaks |
| Spot VMs used for database | VM preempted; data loss risk | Spot VMs are unsuitable for Cloud SQL or any stateful workload |
| Labels not enforced at creation | 40%+ unlabelled costs in billing export | Enforce labels via Cloud Build step or org policy at resource creation time |
| Billing export not set up | No visibility into cost breakdown | Set up Cloud Billing export to BigQuery immediately on project creation |

## 10. Best practices

1. **Set a budget on every project, even development** — without a budget alert, no one notices a runaway workload until the monthly invoice arrives.
2. **Review the billing export weekly for anomalies** — a scheduled BigQuery query and email report costs nothing and surfaces issues before month-end.
3. **Tag resources at creation, not retroactively** — retroactive labelling is never complete; build it into your provisioning pipeline from the start.
4. **Buy CUDs only after 90 days of usage data** — the first three months reveal the true baseline; buying early risks over-committing.
5. **Delete NAT gateways, Load Balancers, and Cloud SQL at the end of labs** — these are the top sources of ongoing lab charges.
6. **Use Spot VMs for all batch workloads** — a batch job that takes 20 minutes costs ~80% less on Spot; design batch jobs to tolerate preemption.

## 11. Knowledge check

1. A Google Cloud budget:
   a) Prevents resource creation when the budget is exceeded
   b) Sends notifications when spending crosses configured thresholds, but does not stop resource creation
   c) Automatically disables billing on the project at 100%
   d) Applies only to Compute Engine costs

2. A committed use discount:
   a) Requires you to commit to specific VM instance names for the discount period
   b) Commits to a resource type (vCPU, RAM) in a region for 1 or 3 years; any matching usage receives the discount
   c) Applies to all Google Cloud services
   d) Can be cancelled with 30 days notice

3. Spot VMs are:
   a) VMs with guaranteed availability but higher cost
   b) VMs using spare Google capacity, available at 80–91% discount but subject to preemption with 30 seconds notice
   c) VMs running on dedicated host hardware
   d) VMs without local SSDs

4. Labels on Google Cloud resources:
   a) Are enforced by Google; resources without labels cannot be created
   b) Are used for billing attribution; resources without labels appear as unlabelled costs in the billing export
   c) Replace IAM for access control
   d) Are limited to 5 per resource

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a **weekly cost report** Cloud Run Job that: queries the BigQuery billing export for the past 7 days, computes cost by service and label, compares to the previous week, and sends a Markdown-formatted summary to a Slack webhook.
2. Write a **resource cleanup script** `cleanup-labs.sh` that lists all Compute Engine instances, Cloud SQL instances, Load Balancers, Cloud NAT gateways, and Cloud Storage buckets with `env=lab` labels older than 24 hours, then prompts for confirmation before deleting each.
3. Calculate the break-even point for a 1-year CUD on 4 vCPU / 16 GB RAM in `us-central1`: at what utilisation percentage does the CUD become cheaper than on-demand? (Hint: the CUD is committed regardless of utilisation.)

## 13. Lesson summary

Google Cloud budgets send notifications but do not enforce spending limits — build an enforcement response with Pub/Sub and Cloud Functions. Committed use discounts provide 37-55% savings on stable Compute Engine and Cloud SQL baseline workloads committed for 1 or 3 years. Spot VMs provide up to 91% discount for preemption-tolerant batch workloads. The BigQuery billing export is the authoritative source for cost analysis — query it daily for anomalies and weekly for unlabelled resources. Enforce labels at resource creation to maintain cost attribution. Delete lab resources (NAT, Load Balancers, Cloud SQL) immediately at lesson end.

## 14. Further learning

- [Cloud Billing budgets](https://cloud.google.com/billing/docs/how-to/budgets) — alert thresholds and Pub/Sub notifications
- [Committed use discounts](https://cloud.google.com/compute/docs/instances/signing-up-committed-use-discounts) — resource-based vs spend-based commitments
- [Spot VMs](https://cloud.google.com/compute/docs/instances/spot) — pricing, availability, and fault tolerance design
- [Cloud Billing best practices](https://cloud.google.com/billing/docs/best-practices-preventing-accidental-charges) — preventing unexpected charges
- [Active Assist recommendations](https://cloud.google.com/recommender/docs/active-assist-overview) — idle VM recommendations, right-sizing, and CUD suggestions

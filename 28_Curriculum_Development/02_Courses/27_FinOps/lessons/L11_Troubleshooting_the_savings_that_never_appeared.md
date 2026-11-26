---
id: C27-L11
title: "Troubleshooting: the savings that never appeared"
course: C27
module: C27-M4
lesson_number: 11
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

The FinOps team announces: "We purchased $50,000 of Savings Plans and Reserved Instances — expect 30% savings on compute." Two months later, the bill is the same as before. The savings never appeared. This is one of the most demoralising FinOps outcomes, and it happens for specific, diagnosable reasons. This lesson covers the five root causes of "savings that never appeared" — mismatched scope, over-commitment, retained snapshots, covered usage replacement, and reservation underutilisation — and provides the diagnostic queries to find each one.

## 2. Prerequisites

- C27-L07: Budgets, forecasts and cost estimates before deployment
- C27-L10: Storage, data-transfer and network costs
- Understanding of commitment discounts (covered in L12)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose why commitment discounts produced less savings than expected
2. Identify the top three non-compute savings that engineers accidentally leave on the bill
3. Write SQL queries to verify that Savings Plans and Reserved Instances are covering the expected usage
4. Implement a commitment coverage audit report

## 4. Conceptual explanation

### Why savings plans don't save

**Scenario:** Brewbase purchased a 1-year EC2 Instance Savings Plan ($10,000 upfront) covering `m7g.xlarge` in `ap-south-1`. Expected saving: 30% vs. on-demand. Observed saving: 8%.

**Root cause diagnostics:**

**Root Cause 1: Covered usage was replaced, not discounted**

After the Savings Plan purchase, the engineering team right-sized the EC2 fleet from `m7g.xlarge` to `m7g.medium`. Instance Savings Plans cover a specific instance family and region — `m7g.xlarge` only. The new `m7g.medium` instances are not covered. The plan is now unused; original on-demand cost of `m7g.medium` is charged in full.

```python
import duckdb

conn = duckdb.connect()

# Check Savings Plan coverage: what percentage of EC2 usage is covered?
coverage_check = conn.execute("""
    SELECT
        ResourceId,
        ServiceName,
        CommitmentDiscountId,
        SUM(EffectiveCost) AS cost,
        COUNT(*) AS line_items,
        MIN(CommitmentDiscountId IS NOT NULL)::INTEGER AS is_covered
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND ServiceName = 'Amazon EC2'
      AND UsageUnit = 'Hrs'
    GROUP BY ResourceId, ServiceName, CommitmentDiscountId
    ORDER BY cost DESC
""").df()

covered = coverage_check[coverage_check['CommitmentDiscountId'].notna()]
uncovered = coverage_check[coverage_check['CommitmentDiscountId'].isna()]

print(f"Covered EC2 cost: ${covered['cost'].sum():,.2f}")
print(f"Uncovered EC2 cost: ${uncovered['cost'].sum():,.2f}")
print(f"Coverage rate: {covered['cost'].sum() / coverage_check['cost'].sum() * 100:.1f}%")
print(f"\nTop uncovered instances:")
print(uncovered.nlargest(10, 'cost')[['ResourceId', 'cost']].to_string(index=False))
```

**Root Cause 2: Commitment over-scoped (too broad, low utilisation)**

A Compute Savings Plan covers all EC2 instance types, families, and operating systems across all regions. If you purchased a Compute Savings Plan for $5,000/hour commitment, it must generate $5,000/hour of qualifying EC2 or Fargate spend to be fully utilised. If actual spend is $2,000/hour, the plan is 40% utilised — you're paying $5,000 for $2,000 of coverage plus $3,000 of wasted commitment.

```python
# Check Savings Plan utilisation
# CommitmentDiscountId rows with ChargeCategory='Purchase' show the purchased amount
# Usage rows with CommitmentDiscountId set show the applied amount

utilisation_check = conn.execute("""
    WITH purchased AS (
        SELECT
            CommitmentDiscountId,
            SUM(BilledCost) AS commitment_cost
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Purchase'
          AND CommitmentDiscountId IS NOT NULL
        GROUP BY CommitmentDiscountId
    ),
    applied AS (
        SELECT
            CommitmentDiscountId,
            SUM(ListCost - EffectiveCost) AS savings_applied
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
          AND CommitmentDiscountId IS NOT NULL
        GROUP BY CommitmentDiscountId
    )
    SELECT
        p.CommitmentDiscountId,
        p.commitment_cost,
        COALESCE(a.savings_applied, 0) AS savings_applied,
        ROUND(COALESCE(a.savings_applied, 0) / p.commitment_cost * 100, 1) AS utilisation_pct
    FROM purchased p
    LEFT JOIN applied a ON p.CommitmentDiscountId = a.CommitmentDiscountId
    ORDER BY utilisation_pct ASC
""").df()

print(utilisation_check.to_string(index=False))
```

**Root Cause 3: Orphaned snapshots and unattached volumes**

Savings Plans apply to compute. But a large chunk of the bill that never got "savings" is EBS snapshots and unattached volumes:
- Engineers delete EC2 instances but forget the EBS snapshots
- Snapshots accumulate: each snapshot of a 1 TB volume costs $0.05/GB-month = $51.20/month
- Over 2 years: an engineering team may accumulate $5,000-$10,000/year in forgotten snapshots

```python
# Find EBS snapshot cost (not covered by Savings Plans)
snapshot_cost = conn.execute("""
    SELECT
        ResourceId,
        Tags_team,
        SUM(EffectiveCost) AS monthly_cost
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND ServiceName = 'Amazon EC2'
      AND UsageUnit = 'GB-Mo'
      AND ResourceId LIKE 'snap-%'
    GROUP BY ResourceId, Tags_team
    HAVING monthly_cost > 5
    ORDER BY monthly_cost DESC
""").df()

print(f"Total snapshot cost: ${snapshot_cost['monthly_cost'].sum():,.2f}")
print(f"Snapshot count with significant cost: {len(snapshot_cost)}")
```

**Root Cause 4: Savings Plan purchased in wrong region**

Instance Savings Plans are region-specific. A Savings Plan purchased for `us-east-1` does not cover usage in `ap-south-1`. If the team migrated from `us-east-1` to `ap-south-1`, the old Savings Plan continues to charge (unused commitment) while the new region usage is at on-demand rates.

```python
# Check if Savings Plan coverage varies by region
region_coverage = conn.execute("""
    SELECT
        RegionId,
        SUM(CASE WHEN CommitmentDiscountId IS NOT NULL THEN EffectiveCost ELSE 0 END) AS covered_cost,
        SUM(CASE WHEN CommitmentDiscountId IS NULL THEN EffectiveCost ELSE 0 END) AS uncovered_cost,
        ROUND(
            SUM(CASE WHEN CommitmentDiscountId IS NOT NULL THEN EffectiveCost ELSE 0 END) /
            SUM(EffectiveCost) * 100, 1
        ) AS coverage_pct
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND ServiceName = 'Amazon EC2'
    GROUP BY RegionId
    ORDER BY uncovered_cost DESC
""").df()

print(region_coverage.to_string(index=False))
```

**Root Cause 5: Commitment discount applied to incorrect charge type**

AWS sometimes applies Savings Plans to Fargate or Lambda usage instead of EC2, depending on the plan type (Compute Savings Plans cover EC2, Fargate, and Lambda; EC2 Instance Savings Plans cover EC2 only). If the FinOps team expected savings on EC2 but purchased a Compute Savings Plan, and actual EC2 usage dropped while Fargate usage grew, the plan applies to Fargate but the engineer reviewing EC2 cost sees no improvement.

### Non-compute savings that engineers leave on the bill

**1. Undeleted AMIs (Amazon Machine Images)**

AMIs are stored as a collection of EBS snapshots. When engineers stop using an AMI (after migrating to a new base image), the old AMI remains registered and its backing snapshots keep accruing storage charges.

```bash
# Find registered AMIs that are not in use (not executed — reference)
# aws ec2 describe-images --owners self --query 'Images[*].{ID:ImageId,Name:Name,Created:CreationDate}'
# Then compare to AMIs currently referenced by launch configurations, EC2 instances, or Auto Scaling groups
```

**2. Old RDS snapshots and automated backups**

RDS automated backup storage is free up to the size of the provisioned storage. Manual snapshots and snapshots retained after instance deletion are charged at $0.095/GB-month (more expensive than S3).

```python
# Find RDS snapshot cost
rds_snapshot_cost = conn.execute("""
    SELECT
        ResourceId,
        SUM(EffectiveCost) AS monthly_cost
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND ServiceName = 'Amazon RDS'
      AND UsageUnit = 'GB-Mo'
      AND ResourceId LIKE 'rds:snap-%'
    GROUP BY ResourceId
    HAVING monthly_cost > 1
    ORDER BY monthly_cost DESC
""").df()
```

**3. Data in wrong S3 tier**

Data uploaded to S3 Standard stays in Standard unless a lifecycle policy moves it. Without lifecycle policies, historical data accumulates at $0.023/GB — when $0.0036/GB (Glacier) would apply.

### The commitment coverage audit report

A weekly report that every FinOps team should run:

```python
def generate_commitment_audit_report(conn) -> dict:
    """
    Generate a weekly commitment coverage audit.
    Returns coverage rate, utilisation rate, and top uncovered resources.
    """

    # EC2 coverage rate
    ec2_coverage = conn.execute("""
        SELECT
            ROUND(
                SUM(CASE WHEN CommitmentDiscountId IS NOT NULL THEN EffectiveCost ELSE 0 END) /
                SUM(EffectiveCost) * 100, 1
            ) AS coverage_pct
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
          AND ServiceName = 'Amazon EC2'
          AND UsageUnit = 'Hrs'
    """).fetchone()[0]

    # Wasteful spend (snapshots + unattached volumes)
    waste_cost = conn.execute("""
        SELECT SUM(EffectiveCost) AS total_waste
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
          AND (
            (ServiceName = 'Amazon EC2' AND ResourceId LIKE 'snap-%')
            OR (ServiceName = 'Amazon EC2' AND ResourceId LIKE 'vol-%'
                AND UsageUnit = 'GB-Mo')
          )
    """).fetchone()[0]

    # S3 data in Standard tier that is older than 90 days (from object metadata)
    # This requires S3 Inventory data; simplified here as a placeholder

    return {
        "ec2_commitment_coverage_pct": ec2_coverage,
        "snapshot_and_orphan_waste": waste_cost,
        "recommendation": (
            "Increase commitment purchases" if ec2_coverage < 70
            else "Review commitment utilisation"
        ),
    }

report = generate_commitment_audit_report(conn)
print(report)
```

## 5. Architecture and working principles

```mermaid
graph TD
    SP["Savings Plans\n(purchased)"]
    EC2["EC2 usage\n(should be covered)"]
    COVERAGE["Coverage rate\n(SP applied / EC2 usage)"]
    UTIL["Utilisation rate\n(SP used / SP purchased)"]
    ORPHANS["Orphaned resources\n(snapshots, volumes, AMIs)"]
    AUDIT["Weekly audit report"]
    ACTION["Action items\n(purchase, cleanup, resize)"]

    SP --> COVERAGE
    EC2 --> COVERAGE
    SP --> UTIL
    EC2 --> UTIL
    ORPHANS --> AUDIT
    COVERAGE --> AUDIT
    UTIL --> AUDIT
    AUDIT --> ACTION

    style AUDIT fill:#1565c0,color:#fff
    style ACTION fill:#2e7d32,color:#fff
```

## 6. Real-world engineering examples

**The reservation that covered nothing:** A team at a mid-size SaaS company purchased $200,000 of 1-year EC2 Reserved Instances for `m5.4xlarge` in `us-east-1`. Six weeks later, the team completed a Kubernetes migration — their workloads moved from dedicated EC2 to EKS managed node groups using `m7g.xlarge` (Graviton). The Reserved Instances expired unused 10.5 months later, $183,000 wasted. Lesson: never purchase long-term commitments during or immediately before an infrastructure migration. Wait 60-90 days post-migration before committing.

**Brewbase's snapshot audit:** When Brewbase ran their first snapshot audit, they found 847 EBS snapshots from deleted instances, totalling $1,247/month. The oldest snapshots were 2 years old. After automated cleanup (using AWS CLI to delete snapshots not referenced by any active AMI or current instance), monthly snapshot cost dropped to $89. The cleanup script ran in 15 minutes. ROI: $14,000/year for 15 minutes of work.

## 7. Knowledge check

1. Savings Plan coverage rate below 70% indicates:

   a) The engineering team has committed too much to Savings Plans and is wasting money
   b) 30%+ of EC2 usage is running at on-demand rates with no commitment discount applied — either because the instances are of a type not covered by existing plans (wrong instance family, wrong region), or because the fleet scaled up beyond what the commitments cover; below 70% coverage means a significant portion of compute cost is at on-demand pricing (which is 30-50% more expensive than savings plan rates); the investigation should identify which instance types and regions are uncovered, and whether purchasing additional commitments (or modifying existing ones) would increase coverage economically
   c) Savings Plans should be cancelled; on-demand is cheaper when coverage is below 70%
   d) The team should purchase spot instances to cover the uncovered 30%

2. Orphaned EBS snapshots generate ongoing charges because:

   a) AWS auto-provisions new snapshots from deleted instances to prevent data loss
   b) An EBS snapshot persists until explicitly deleted; deleting the EC2 instance or EBS volume does NOT delete associated snapshots (by design — snapshots are independent backup objects); engineers create snapshots before decommissioning instances and then delete the instances, leaving the snapshots; without a lifecycle policy or cleanup automation, snapshots accumulate indefinitely at $0.05/GB-month; a single 500 GB EBS snapshot costs $25/month; a team with 50 historical snapshots at an average 500 GB each pays $1,250/month for data they never access; the fix is a CloudCustodian policy that tags and schedules snapshots older than 90 days not referenced by any active resource
   c) AWS charges for snapshots as a managed backup service fee regardless of their age
   d) EBS snapshots are billed as block storage at the same rate as the original volume

3. A Savings Plan purchased in `us-east-1` does not reduce costs in `ap-south-1` because:

   a) AWS billing is processed separately per account; regional billing cannot be shared
   b) Instance Savings Plans are region-specific — they apply only to EC2 usage in the region where the plan was purchased; Compute Savings Plans are region-flexible (they apply to EC2 and Fargate usage globally), but most teams purchase Instance Savings Plans for maximum discount; if a team migrates from `us-east-1` to `ap-south-1` after purchasing a region-specific plan, the plan continues to run in `us-east-1` without matching usage (unused) while `ap-south-1` runs at on-demand rates; the resolution is to let the existing plan expire (1 or 3 years) and purchase a new plan in `ap-south-1` after confirming the fleet is stable there
   c) `ap-south-1` is not eligible for Savings Plans because it is a newer AWS region
   d) Savings Plans transfer between regions only after a 90-day waiting period

4. The commitment coverage audit report should run weekly rather than monthly because:

   a) AWS updates Savings Plan coverage data only weekly; monthly runs miss mid-month changes
   b) Fleet composition changes weekly — a new service deployed, an Auto Scaling group resized, an instance type changed after a VPA recommendation; if coverage is audited monthly, an uncovered fleet change that adds $5,000 of on-demand EC2 cost runs for 4 weeks before being discovered; weekly auditing catches coverage gaps within 7 days, limiting the uncovered period to 1 week; the weekly cadence also aligns with the weekly FinOps review meeting where action items can be assigned; monthly auditing is appropriate for commitment utilisation (which changes slowly) but not for coverage rate (which changes with every fleet modification)
   c) Savings Plans are billed weekly; monthly auditing misses weekly charge corrections
   d) AWS support requires weekly coverage audits for Enterprise Support customers

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Implement the full commitment coverage audit: query the FOCUS Parquet data to calculate EC2 commitment coverage rate by instance family and region. Identify the top three uncovered instance families and calculate the monthly cost of purchasing additional Savings Plans to cover them (use public Savings Plan discount rates for `ap-south-1`).
2. Write an AWS CLI script that finds all EBS snapshots not referenced by any current AMI or EC2 instance. For each orphaned snapshot, output: snapshot ID, creation date, size (GB), owner tag (if present), and estimated monthly cost. Calculate the total monthly cost of all orphaned snapshots. (Note: this script reads resources; it does NOT delete them — always require explicit human confirmation before deleting snapshots.)
3. Research AWS Savings Plans utilisation reports in the AWS Cost Management console. What is the difference between "On-Demand Spend Equivalent" and "Savings Plan covered spend"? How do you calculate the effective savings rate from these two numbers? If a Compute Savings Plan shows 65% utilisation and 72% coverage, what does that mean and what action should the FinOps team take?

## 9. Lesson summary

Savings that "never appear" have five root causes: the covered usage changed (instance type migration post-commitment), over-commitment (plan purchased for more than actual usage), orphaned resources (snapshots, AMIs, unattached volumes absorbing budget that isn't discounted), wrong region (plan purchased where the fleet no longer runs), and mismatched plan type (Compute vs. Instance plan covering the wrong usage type). The commitment coverage audit — coverage rate and utilisation rate, run weekly — identifies gaps within 7 days. The highest-ROI non-compute cleanup: EBS snapshots (delete orphaned snapshots), old RDS manual snapshots (delete after retention period), and S3 lifecycle policies (move data to cheaper tiers). Savings Plans should never be purchased during or immediately before an infrastructure migration.

## 10. Further learning

- [AWS Savings Plans utilisation report](https://docs.aws.amazon.com/savingsplans/latest/userguide/ce-sp-usingCE.html)
- [AWS Cost and Usage Report: Savings Plans fields](https://docs.aws.amazon.com/cur/latest/userguide/savingsplans-columns.html)
- [EBS snapshot cost management](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-deleting-snapshot.html)
- [Cloud Custodian EBS snapshot cleanup policy](https://cloudcustodian.io/docs/aws/resources/ebs-snapshot.html)

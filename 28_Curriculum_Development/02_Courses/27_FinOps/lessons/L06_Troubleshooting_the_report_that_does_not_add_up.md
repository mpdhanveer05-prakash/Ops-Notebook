---
id: C27-L06
title: "Troubleshooting: the report that does not add up"
course: C27
module: C27-M2
lesson_number: 6
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

A FinOps report that "doesn't add up" is one of the most common and demoralising problems in cost management. The team reports $85,000 in cloud spend; the finance team says the invoice is $98,000. Or the per-team breakdown sums to $72,000 but the dashboard shows $80,000. These discrepancies erode trust in the FinOps function and delay action. This lesson catalogues the most common root causes of cost report discrepancies and provides a systematic debugging methodology.

## 2. Prerequisites

- C27-L05: Showback, chargeback and shared costs
- C27-L02: Reading a cloud bill (FOCUS schema — ChargeCategory)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Identify the five most common causes of cost report discrepancies
2. Debug a "report doesn't match invoice" discrepancy using billing data queries
3. Explain why mixing cost types (BilledCost vs. EffectiveCost) causes phantom discrepancies
4. Implement a reconciliation checklist that prevents report errors before they reach stakeholders

## 4. Conceptual explanation

### The five most common discrepancy causes

#### Cause 1: Mixed cost types (most common)

**Symptom:** Total cost in report does not match other reports from the same period.

**Root cause:** One report uses `BilledCost`, another uses `EffectiveCost`. They are different values. For an organisation with Savings Plans:
- `BilledCost` for January: includes the full upfront Savings Plan purchase ($12,000) but shows $0 for the Reserved Instance line items in subsequent months
- `EffectiveCost` for January: shows $1,000/month amortised from the upfront purchase

If you SUM(BilledCost) for January and SUM(EffectiveCost) for February, you get: $13,000 + $1,000 = wrong.

**Fix:** Always use the same cost column consistently within a report. Label every report with which cost column it uses. EffectiveCost for showback/chargeback; BilledCost for invoice reconciliation.

#### Cause 2: Including Purchase and Tax rows in usage totals

**Symptom:** Monthly total is higher than expected; spikes in months when commitments were purchased.

**Root cause:** `SELECT SUM(EffectiveCost) FROM focus_data` includes ALL ChargeCategory values — Usage, Tax, Purchase, Credit, Adjustment. A Savings Plan purchase appears as a large Purchase row in the month of purchase. If included in the usage total, it double-counts the commitment (the amortised value already appears in Usage rows via EffectiveCost).

**Fix:**
```sql
-- Wrong: includes all ChargeCategory values
SELECT SUM(EffectiveCost) FROM focus_data WHERE year=2026 AND month=10

-- Correct: usage costs only
SELECT SUM(EffectiveCost) FROM focus_data
WHERE ChargeCategory = 'Usage' AND year=2026 AND month=10

-- Correct: invoice reconciliation (all categories, BilledCost)
SELECT SUM(BilledCost) FROM focus_data WHERE year=2026 AND month=10
```

#### Cause 3: Double-counting from multiple data sources

**Symptom:** Per-service cost sums to more than the total account cost.

**Root cause:** Dashboard pulling from two data sources — the cloud provider console (which may use blended rates) and a custom billing export (which uses unblended rates). Or: monthly totals pulled from an aggregate table AND daily totals pulled from a raw table, summed together.

**Fix:** Single source of truth. All dashboard panels must query the same FOCUS Parquet store. Document the source in the dashboard description.

#### Cause 4: Time zone and billing period mismatch

**Symptom:** End-of-month cost looks too low; first day of next month looks very high.

**Root cause:** AWS CUR uses UTC. If the dashboard groups by `DATE(ChargePeriodStart)` and the user is in UTC+5:30 (India), a charge at 23:00 UTC on October 31 appears on November 1 in local time — it's in the wrong month.

**Fix:**
```sql
-- Wrong: groups by local date
SELECT DATE(ChargePeriodStart) AS date, SUM(EffectiveCost)
FROM focus_data
GROUP BY DATE(ChargePeriodStart)

-- Correct: always use UTC explicitly
SELECT DATE_TRUNC('month', ChargePeriodStart AT TIME ZONE 'UTC') AS billing_month,
       SUM(EffectiveCost)
FROM focus_data
WHERE ChargeCategory = 'Usage'
GROUP BY billing_month
```

#### Cause 5: Credits applied in a different period than the charge

**Symptom:** One month appears very low (credit applied); earlier months appear higher than expected; total over the year is correct.

**Root cause:** AWS applies promotional credits in the month the credit is issued, not the month the usage occurred. A credit for June usage might appear in July's billing data. If you exclude Credits from June and include them in July, June looks expensive and July looks free.

**Fix:** Report BilledCost + Credits together for invoice matching. For trend analysis, exclude Credits from both months (treat them as one-time adjustments, not recurring cost).

```sql
-- Invoice reconciliation: include credits
SELECT
    DATE_TRUNC('month', BillingPeriodStart) AS month,
    SUM(BilledCost) AS total_billed  -- credits are negative BilledCost values
FROM focus_data
GROUP BY month

-- Trend analysis: exclude credits
SELECT
    DATE_TRUNC('month', BillingPeriodStart) AS month,
    SUM(EffectiveCost) AS usage_cost
FROM focus_data
WHERE ChargeCategory = 'Usage'
GROUP BY month
```

### Debugging methodology: the reconciliation ladder

When a report doesn't add up, work top-down from the most aggregate to the most specific level:

```
Level 1: Does SUM(BilledCost) for all ChargeCategory match the invoice?
         If NO → missing data, wrong period, or wrong account
         If YES → proceed to Level 2

Level 2: Does SUM(EffectiveCost WHERE ChargeCategory='Usage') match the expected usage total?
         If HIGH → check for Purchase rows included in usage filter
         If LOW → check for Credits reducing EffectiveCost
         If YES → proceed to Level 3

Level 3: Does per-service total sum to the Level 2 total?
         If NO → check for NULL ServiceName rows; resources with no service tag

Level 4: Does per-team total sum to Level 2 total?
         If NO → check for unallocated cost (NULL team tag); check shared cost handling

Level 5: Does daily total × 31 days ≈ monthly total?
         If NO → timezone issue or missing days (export delay)
```

### Diagnostic queries

```python
import duckdb

conn = duckdb.connect()

# Diagnostic 1: cost by ChargeCategory (reveals mixed-category issues)
conn.execute("""
    SELECT
        ChargeCategory,
        SUM(BilledCost) AS billed_cost,
        SUM(EffectiveCost) AS effective_cost,
        COUNT(*) AS line_items
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE YEAR(BillingPeriodStart) = 2026 AND MONTH(BillingPeriodStart) = 10
    GROUP BY ChargeCategory
    ORDER BY billed_cost DESC
""").df()
```

```python
# Diagnostic 2: daily cost pattern (reveals timezone issues or missing days)
conn.execute("""
    SELECT
        DATE_TRUNC('day', ChargePeriodStart) AS day,
        SUM(EffectiveCost) AS daily_cost,
        COUNT(*) AS line_items
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND YEAR(BillingPeriodStart) = 2026 AND MONTH(BillingPeriodStart) = 10
    GROUP BY day
    ORDER BY day
""").df()
```

```python
# Diagnostic 3: NULL dimensions (reveals untagged or incomplete data)
conn.execute("""
    SELECT
        CASE WHEN Tags_team IS NULL THEN 'UNTAGGED' ELSE Tags_team END AS team,
        CASE WHEN ServiceName IS NULL THEN 'NO_SERVICE' ELSE ServiceName END AS service,
        SUM(EffectiveCost) AS cost
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND YEAR(BillingPeriodStart) = 2026 AND MONTH(BillingPeriodStart) = 10
    GROUP BY team, service
    HAVING cost > 100
    ORDER BY cost DESC
""").df()
```

### Pre-publication reconciliation checklist

Before sending a FinOps report to stakeholders, run these checks:

```python
def validate_report(year: int, month: int, invoice_total: float) -> list[str]:
    """Returns list of validation failures. Empty list = report is valid."""
    errors = []
    conn = duckdb.connect()

    # Check 1: Usage total doesn't include Purchase/Tax
    usage_check = conn.execute(f"""
        SELECT
            SUM(CASE WHEN ChargeCategory = 'Usage' THEN EffectiveCost ELSE 0 END) AS usage,
            SUM(CASE WHEN ChargeCategory = 'Purchase' THEN EffectiveCost ELSE 0 END) AS purchases
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE YEAR(BillingPeriodStart) = {year} AND MONTH(BillingPeriodStart) = {month}
    """).fetchone()
    if usage_check[1] > 0:
        errors.append(f"WARNING: Purchase rows found in EffectiveCost total: ${usage_check[1]:,.2f}")

    # Check 2: Invoice reconciliation within 1%
    billing_total = conn.execute(f"""
        SELECT SUM(BilledCost)
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE YEAR(BillingPeriodStart) = {year} AND MONTH(BillingPeriodStart) = {month}
    """).fetchone()[0]

    variance_pct = abs(billing_total - invoice_total) / invoice_total * 100
    if variance_pct > 1.0:
        errors.append(
            f"FAIL: Invoice reconciliation failed. "
            f"Billing data: ${billing_total:,.2f}, Invoice: ${invoice_total:,.2f}, "
            f"Variance: {variance_pct:.1f}%"
        )

    # Check 3: No days missing
    day_count = conn.execute(f"""
        SELECT COUNT(DISTINCT DATE_TRUNC('day', ChargePeriodStart))
        FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
        WHERE ChargeCategory = 'Usage'
          AND YEAR(BillingPeriodStart) = {year} AND MONTH(BillingPeriodStart) = {month}
    """).fetchone()[0]

    import calendar
    expected_days = calendar.monthrange(year, month)[1]
    if day_count < expected_days - 1:  # allow 1 day lag for export delay
        errors.append(f"WARNING: Only {day_count} days of data; expected {expected_days}")

    return errors
```

## 5. Architecture and working principles

```mermaid
graph TD
    RAW["FOCUS Parquet\n(raw billing data)"]
    CHECK1["Check 1: ChargeCategory filter\n(Usage only for spend reports)"]
    CHECK2["Check 2: Cost column consistency\n(EffectiveCost for allocation)"]
    CHECK3["Check 3: Time zone\n(UTC throughout)"]
    CHECK4["Check 4: Invoice reconciliation\n(< 1% variance)"]
    REPORT["Validated report\n(safe to publish)"]

    RAW --> CHECK1 --> CHECK2 --> CHECK3 --> CHECK4 --> REPORT

    style CHECK4 fill:#1565c0,color:#fff
    style REPORT fill:#2e7d32,color:#fff
```

## 6. Real-world engineering examples

**The FinOps team that lost trust:** A FinOps team at a 500-person engineering company published a monthly cost report showing 15% month-over-month increase. Leadership escalated — why was spend growing so fast? Investigation revealed the FinOps team had switched from EffectiveCost to BilledCost mid-quarter to "simplify the report". The month showing the spike coincided with the quarterly Savings Plan renewal ($180,000 upfront). BilledCost counted the full $180,000 in that month; EffectiveCost amortised it at $60,000/month. The report showed a fictitious spike. Leadership lost trust in cost reporting. It took 6 months of consistent, reconciled reports to rebuild credibility.

**The timezone bug at Brewbase:** Brewbase's Grafana dashboard showed October 31 as $0 and November 1 as $3,200. Investigation: ChargePeriodStart stored in UTC; Grafana configured with UTC+5:30 timezone; the last day of October's charges (11:00 PM - 11:59 PM UTC) were displayed in Grafana as November 1 (00:30 AM - 05:29 AM IST). Fix: add `AT TIME ZONE 'UTC'` to all date truncation operations in dashboard queries; set Grafana's data source timezone to UTC.

## 7. Knowledge check

1. The most common cause of "report doesn't match invoice" is:

   a) Cloud provider billing data export delays (data arrives 24-48 hours late)
   b) Mixing BilledCost and EffectiveCost — they differ significantly for organisations with upfront commitment purchases (Reserved Instances, Savings Plans); the invoice reflects BilledCost (the actual cash paid, including upfront commitments in the month of purchase); EffectiveCost amortises those payments; if a report uses EffectiveCost for monthly totals but the reconciliation uses BilledCost, the numbers will never match for months containing commitment purchases; the fix is to use BilledCost for invoice reconciliation and EffectiveCost for allocation and trend analysis — always separate tasks
   c) AWS billing exports contain rounding errors that accumulate over many line items
   d) Credits are always applied in the wrong month

2. Including Purchase rows in a usage cost SUM causes:

   a) The report to show lower cost than expected because commitment purchases reduce usage cost
   b) Double-counting — a Savings Plan purchase recorded as ChargeCategory='Purchase' represents the upfront cash paid for the commitment; the ongoing benefit of the commitment is already embedded in EffectiveCost for Usage rows (EffectiveCost uses the amortised effective rate, not the full on-demand rate); if Purchase rows are included in the total, the upfront payment is counted twice — once as the Purchase row and again as the reduced EffectiveCost in every subsequent Usage row; this causes the purchase month to appear significantly more expensive than it actually is in economic terms
   c) The monthly total to vary randomly due to unpredictable commitment renewal dates
   d) Tax to be counted twice because Purchase rows include embedded tax

3. The timezone issue (AWS UTC vs. local time) manifests as:

   a) AWS billing charges different rates for resources in different time zones
   b) Late-evening UTC charges appear on the wrong calendar date in reports displayed in a timezone ahead of UTC — an engineer in India (UTC+5:30) looking at a report grouped by DATE() will see charges from 11 PM UTC on October 31 attributed to November 1; the last 90 minutes of each calendar day in UTC appear in the next day for UTC+5:30 viewers; over a month, this shifts approximately 3% of charges to the wrong day; the fix is to always use UTC in all query date operations and document the timezone assumption in the report header
   c) AWS applies time zone-specific discounts that change based on the billing period start
   d) The DuckDB FOCUS export uses local time while the AWS console uses UTC

4. The reconciliation ladder (top-down from account total to team total) is useful because:

   a) Cloud providers require a specific reconciliation order for billing disputes
   b) Working top-down identifies at which level of aggregation the discrepancy appears, which immediately narrows the search space — if BilledCost matches the invoice (Level 1), the problem is in the allocation or filtering logic, not in missing data; if the per-service total matches Level 2 but the per-team total does not (Level 4), the problem is in tag coverage or shared cost allocation, not in a data gap; without a structured approach, debugging a cost discrepancy is a random search through a dataset with millions of rows; the ladder gives a path to the answer in 4-5 targeted queries
   c) Cloud providers only issue billing corrections in the order specified by the reconciliation ladder
   d) The reconciliation ladder is required by the FOCUS specification for billing validation

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Using the sample FOCUS data from L03, deliberately introduce a discrepancy: add a ChargeCategory='Purchase' row for a $10,000 Savings Plan purchase to November 2026. Write the five-level reconciliation ladder queries and demonstrate that Level 1 (BilledCost) passes but Level 2 (EffectiveCost for Usage) exposes the issue. Fix the query and re-run.
2. Write the full `validate_report` function with all six checks listed in the reconciliation checklist above. For each check that fails, return a structured error object with: the check name, the expected value, the observed value, and the recommended fix.
3. Identify two additional discrepancy causes not covered in this lesson (beyond the five listed). Explain the root cause, the diagnostic query that would reveal it, and the fix. Hint: think about multi-account organisations, refunds, and enterprise discount adjustments.

## 9. Lesson summary

Cost report discrepancies have systematic causes — the same five issues appear repeatedly: mixed cost types, included Purchase/Tax rows, double-counting from multiple sources, timezone mismatches, and credit timing. The debugging methodology is a reconciliation ladder: validate at the most aggregate level first (does BilledCost match the invoice?), then descend to service, team, and daily granularity until the discrepancy appears. Run the validation checklist before publishing any report. Trust in FinOps depends on report accuracy — a single high-profile discrepancy damages credibility for months.

## 10. Further learning

- [AWS CUR field definitions and ChargeCategory semantics](https://docs.aws.amazon.com/cur/latest/userguide/cur-field-name-reference.html)
- [FOCUS cost type definitions](https://focus.finops.org/#specification)
- [FinOps Foundation: Cost Reporting best practices](https://www.finops.org/framework/capabilities/reporting-showback/)

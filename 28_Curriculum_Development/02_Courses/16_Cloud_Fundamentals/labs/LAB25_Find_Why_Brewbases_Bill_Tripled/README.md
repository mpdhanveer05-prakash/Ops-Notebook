# C16-LAB25 Find why Brewbase's bill tripled

> Lesson: [C16-L25 Troubleshooting: the surprising bill](../../lessons/L25_Troubleshooting_The_Surprising_Bill.md) · Tier: `local` · Cost: free · About 60 minutes · Automation: full, broken start · Status: draft

## Objective

Analyse a synthetic three-month billing export, find the three causes of a cost spike, quantify each in USD and write a short cost incident note with preventive controls. You succeed when each amount is within 5 percent of the answer key.

## Environment and cost

Any machine with Bash and Python 3.9 or newer: Ubuntu 24.04 is the reference; macOS and Windows with Git Bash also work. Free. No cloud account, no network, no secrets: the data is synthetic and generated locally. The provider in the data is an invented "Examplecloud" with invented prices.

## Prerequisites

Lesson C16-L25 read (sections 4 and 7). Basic Python or SQL. Optional: `pip install duckdb`.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.9+ | scripts use the standard library only; recorded with 3.13.17 |
| DuckDB | any current (recorded with 2.0.0) | optional, for SQL |

## What you will build

```text
~/c16-lab25/
  billing_export.csv   FOCUS-style daily line items, 2026-08-01 .. 2026-10-31 (about 1,430 rows)
  orders_daily.csv     orders per day
  findings.json        YOU WRITE: the three causes with amounts
  incident_note.md     YOU WRITE: impact, causes, prevention
```

## Steps

### Step 1: set up (this creates the broken starting state)

```bash
cd labs/LAB25_Find_Why_Brewbases_Bill_Tripled
bash setup.sh
```

```text
Billing export written to /home/you/c16-lab25/billing_export.csv (1432 rows)
Orders per day: /home/you/c16-lab25/orders_daily.csv
Now find why the bill tripled. ...
```

Run the check to see the starting state fail:

```bash
bash check.sh      # FAIL lines: nothing is explained yet
```

On systems where the interpreter is `python`, run `export PYTHON=python` first. To use another folder set `C16_LAB25_DIR`.

### Step 2: get the totals

Monthly totals from `billing_export.csv` (sum `BilledCost` by `BillingPeriodStart`) and orders per month from `orders_daily.csv`. Compute cost per 1,000 orders per month. Expected: October is about 3.2 times September; cost per 1,000 orders about 4.1 in August and September and about 12.7 in October.

### Step 3: find the usage types and resources that grew

Group by `ServiceName`/`UsageType` for September and October and subtract. Then group by `ResourceName` and find resources whose first charge is in October. Example in DuckDB:

```sql
CREATE VIEW b AS SELECT * FROM read_csv_auto('billing_export.csv');
SELECT UsageType, round(sum(BilledCost) FILTER (WHERE BillingPeriodStart='2026-10-01')
     - sum(BilledCost) FILTER (WHERE BillingPeriodStart='2026-09-01'), 2) AS delta
FROM b GROUP BY 1 ORDER BY delta DESC;
```

### Step 4: look at daily totals and tags

Find the dates on which the daily total steps up (three of them) and slice by `Tags` (owner, env). Note what is untagged.

### Step 5: write findings.json

```json
{
  "causes": [
    {"id": "idle_staging", "amount_usd": 0.0, "evidence": "what you saw"},
    {"id": "nat_backup_traffic", "amount_usd": 0.0, "evidence": "what you saw"},
    {"id": "debug_logging", "amount_usd": 0.0, "evidence": "what you saw"}
  ]
}
```

Use exactly those three ids. The amount for each cause is its contribution to October: for the staging environment its whole October cost; for the two usage-type causes, October minus the September level of that usage type. Count each dollar once.

### Step 6: write incident_note.md

At least 120 words with the sections Impact, Causes (with amounts and evidence) and Prevention (at least three controls with owners, for example budget and anomaly alerts, required tags and expiry, a private endpoint, log level and retention, cleanup automation). Be blameless.

## Validation

```bash
bash check.sh
```

Expected after a correct solution (amounts differ slightly with your method):

```text
PASS findings.json is valid JSON
PASS idle_staging: 510.65 is within 5 percent of the true amount
PASS nat_backup_traffic: 352.58 is within 5 percent of the true amount
PASS debug_logging: 448.70 is within 5 percent of the true amount
PASS incident note has 216 words (need at least 120)
PASS incident note mentions 'impact'
...
```

The check reads a hidden answer key in the work folder (`.answer_key.json`). It is a plain file, so you could read it, but you would learn nothing; try the analysis first. If you are completely stuck, `bash solution.sh` runs the reference analysis.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... outside 5 percent` | Whole-month cost used instead of the increase over September | Subtract the September level |
| `FAIL unknown cause ids` | Different id spelling | Use the three ids exactly |
| `python3: command not found` | Interpreter named `python` | `export PYTHON=python` |
| `FAIL no lab data` | `setup.sh` not run, or different `C16_LAB25_DIR` | Run `setup.sh` with the same variable |
| Total of your causes exceeds the increase | Same dollars counted twice | See lesson section 7.2 |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned     # PASS ... is gone
```

Nothing was created in any cloud account.

## Stretch goals

- Add a fourth finding of your own: what percent of October spend is untagged, and which controls would reduce it?
- Write a script that flags any resource whose first charge is within the last 14 days and whose traffic is near zero.
- Estimate the monthly saving of a private endpoint if it costs a fixed hourly fee plus 0.01 per GB (invented numbers) instead of 0.045 per GB through the NAT gateway.

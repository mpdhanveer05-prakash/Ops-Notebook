# C10-LAB09 Calculate Brewbase's DORA metrics

> Lesson: [C10-L09 DORA metrics from raw data](../../lessons/L09_DORA_Metrics_From_Raw_Data.md) · Tier: `local` · Cost: free · About 75 minutes · Status: draft

## Objective

From raw exports (commits, pull requests, deployments and incidents for three Brewbase services over 90 days) calculate the five DORA software delivery metrics per service, produce a weekly change fail rate trend, and write a one-page interpretation for the team that identifies the service whose instability is rising.

## Environment and cost

Any machine with Bash and Python 3.12 or newer (Linux, macOS, or Git Bash on Windows), or a spreadsheet application (LibreOffice Calc, Excel or Google Sheets) for the calculation and a text editor for the write-up. Free. No network access and no accounts are needed. All data is fictional.

## Prerequisites

C10-L09 read, especially the rules in section 4.4 (production only, one row per deployment, medians, join on ids).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | standard library only; set `PYTHON=python` if `python3` is not found |
| Spreadsheet (alternative) | any recent | formulas in lesson section 7.4 are untested sketches |

## What you will build (sketch)

```text
~/c10-lab09/
  data/        commits.csv  pull_requests.csv  deployments.csv  incidents.csv  window.json   (provided)
  out/
    results.json      your metrics per service (the file check.sh reads)
    weekly.csv        your weekly change fail rate per service (optional but expected in the write-up)
  interpretation.md   one page for the team
```

`out/results.json` must look like this (one object per service, these exact keys):

```json
{
  "orders-api": {
    "deploys_per_week": 0.0,
    "lead_time_median_hours": 0.0,
    "change_fail_rate_pct": 0.0,
    "recovery_time_median_min": 0.0,
    "rework_rate_pct": 0.0
  },
  "inventory-api": { "...": 0 },
  "web": { "...": 0 }
}
```

## Steps

### Step 1: set up and look at the data

```bash
cd LAB09_Calculate_Brewbases_DORA_Metrics        # wherever you keep the lab folder
bash setup.sh
head -3 ~/c10-lab09/data/*.csv
wc -l ~/c10-lab09/data/*.csv
```

```text
 430 /home/you/c10-lab09/data/commits.csv
 394 /home/you/c10-lab09/data/deployments.csv
  33 /home/you/c10-lab09/data/incidents.csv
 430 /home/you/c10-lab09/data/pull_requests.csv
```

(`wc -l` counts the header line; the counts above are rows plus one.) Write down, for each file, what one row is, which column is the identifier, and which columns you will join on. Check `deployments.csv` for staging rows and for duplicated ids: `cut -d, -f1 ~/c10-lab09/data/deployments.csv | sort | uniq -d`.

Why: the lesson's main warning is that the rules, not the arithmetic, decide the numbers. Looking at raw rows first is how you find the data-quality issue.

### Step 2: write down your rules

In `interpretation.md` (below the heading) or a scratch file, write the seven rules from lesson section 4.4 in your own words. Decide how you will treat incidents with no deployment cause.

### Step 3: calculate the metrics

Choose one:

- **Python:** write `calc.py` that reads the four CSVs with the `csv` module, applies your rules, and writes `~/c10-lab09/out/results.json` in the format above. Parse timestamps with `datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ")`. Use `statistics.median`.
- **Spreadsheet:** import each CSV into a sheet, compute the figures, and type or paste the final values into `results.json` by hand.

Round deployments per week to one decimal, lead time and recovery to one decimal, rates to one decimal.

Why: each metric needs a different join. Frequency needs only deployments; lead time needs deployments and commits; the rates need deployments and incidents.

### Step 4: the weekly trend

Assign each production deployment to a week number with `(deployed_at - 2026-08-03).days // 7` (weeks 0 to 12) and compute the change fail rate per service per week, with counts. Chart it if you like (a spreadsheet line chart, or a text table). Look at four-week blocks as well as weeks.

### Step 5: write the interpretation

Fill `~/c10-lab09/interpretation.md`: one page, for the team, covering for each service its speed and stability together, its trend against its own past, and one DORA capability to work on. Name the service whose instability is rising and say it is rising. Do not rank the teams against each other and do not name individuals.

### Step 6: check your work

```bash
bash check.sh
```

```text
PASS inventory-api deploys_per_week = 5.2
...
PASS write-up names inventory-api as the service with rising instability
```

`check.sh` compares each value with the answer key (tolerances: 0.3 on deployments per week, 5 percent on lead time and recovery time, 1.0 point on the two rates) and looks for the service name and a word such as "rising" in your write-up. It does not judge the quality of your reasoning; that is yours to review against the lesson.

### Step 7: compare with the reference

```bash
python3 files/reference/dora.py ~/c10-lab09/data /tmp/c10-lab09-ref
```

Read it and compare its rules with yours. Where do you differ, and did it matter?

## Validation

`check.sh` exits 0 only if all fifteen metric values (five per service) are within tolerance and the write-up names the right service. `bash check.sh --cleaned` after `cleanup.sh` confirms the work folder is gone.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... results.json not found` | The file is not at `~/c10-lab09/out/results.json` | Create it there; check `C10_LAB09_DIR` |
| `Python was not found` | `python3` is a stub or missing | `PYTHON=python bash check.sh` |
| Frequency about 18, 9 and 4 per week | Staging rows and duplicates counted | Filter `env` and de-duplicate on `deploy_id` |
| Fail rate exactly equals rework rate | You counted fixes as failures | Count failed deployments from `caused_by_deploy`, fix deployments from `fix_deploy` |
| Lead time off by a few percent | Mean used instead of median, or undeployed commits included | Median over (deployment, commit) pairs for deployed commits only |
| Recovery time too small | Incidents with no deployment cause included | Exclude them |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Compute the 90th percentile of change lead time per service (needed for the lesson assignment).
- Count the commits that never reached production and add the number to your write-up.
- Recompute the metrics for staging only. What does it tell you, and why is it not what DORA means?
- Change the window to the last 45 days only. Which service's numbers change most, and why?

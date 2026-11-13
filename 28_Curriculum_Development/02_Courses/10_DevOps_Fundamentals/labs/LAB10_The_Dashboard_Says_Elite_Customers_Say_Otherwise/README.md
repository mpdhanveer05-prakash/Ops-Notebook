# C10-LAB10 The dashboard says elite, customers say otherwise

> Lesson: [C10-L10 Flow metrics, maturity and measurement pitfalls](../../lessons/L10_Flow_Metrics_Maturity_And_Measurement_Pitfalls.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft · Starts from a broken environment

## Objective

Start from the symptom: a team's dashboard shows more than twenty deployments a day and a near-zero change fail rate, while customer complaints rise. Using the raw data and the dashboard's source, find the three planted measurement defects, recompute the metrics correctly (including four flow metrics) and document your findings.

## Environment and cost

Bash and Python 3.12 or newer (Linux, macOS, or Git Bash on Windows), or a spreadsheet. Free, offline, no accounts. All data is fictional.

## Prerequisites

C10-L10 section 4.4 (the three bugs) and C10-L09 (the metric rules).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | standard library only; `PYTHON=python` if `python3` is not found |

## What you will build (sketch)

```text
~/c10-lab10/
  data/      deploy_events.csv  pull_requests.csv  incidents.csv  work_items.csv  window.json
  dashboard/ dashboard_calc.py  dashboard_output.txt           (the job and what it printed)
  out/       corrected.json                                      (starts with the dashboard's wrong numbers)
  findings.md                                                    (you write it)
```

## Steps

### Step 1: set up and see the symptom

```bash
cd LAB10_The_Dashboard_Says_Elite_Customers_Say_Otherwise
bash setup.sh
bash check.sh; echo "exit $?"
```

```text
deployments per day : 20.6
median lead time    : 2.3 hours
change fail rate    : 0.16 %
...
FAIL deploys_per_week = 144.2, expected about 9.8 (+/- 0.5)
...
exit 1
```

The check fails on purpose: `out/corrected.json` starts with the dashboard's numbers (converted to deployments per week) and empty flow values. Your job is to make it pass honestly.

### Step 2: read the definitions

Open `~/c10-lab10/dashboard/dashboard_calc.py`. Its three comments are the dashboard's definitions. For each, write down what is counted and where the clock starts. What would you want to check in the raw data?

### Step 3: group the raw data

```bash
cut -d, -f3 ~/c10-lab10/data/deploy_events.csv | sort | uniq -c | sort -rn
head -3 ~/c10-lab10/data/pull_requests.csv ~/c10-lab10/data/incidents.csv
grep hotfix ~/c10-lab10/data/deploy_events.csv | head
```

Which event types exist, and which one means "released to production"? Which incident rows have an empty `caused_by_pr`, and is there other evidence about those incidents?

### Step 4: recompute

Write your own script or use a spreadsheet to compute, into `~/c10-lab10/out/corrected.json` (keep the keys):

- `deploys_per_week`: pipeline deployments (including hotfix deployments, which are real deployments) divided by 60 / 7.
- `lead_time_median_hours`: median of deployment time minus the pull request's `first_commit_at`, for deployments that have a pull request.
- `change_fail_rate_pct`: failed deployments divided by pipeline deployments, in percent. A deployment is failed if an incident is linked to it, where the link is the last pipeline deployment before the incident started, for incidents with `caused_by_pr` filled in or with a hotfix deployment whose message names the incident.
- `recovery_time_median_min`: median of resolved minus started for the linked incidents.
- Flow metrics from `work_items.csv`: `flow_time_median_days` (done minus started), `flow_wip_avg` (daily snapshot at 00:00 UTC of items started and not done, averaged over the 60 days), `throughput_per_week` (items done inside the window divided by 60 / 7), `flow_efficiency_pct` (sum of active hours divided by sum of flow time in hours, over done items).

Round to one decimal (recovery time to a whole number).

### Step 5: write the findings

In `~/c10-lab10/findings.md` describe each defect, the evidence (give the numbers) and the corrected result. Check that Little's law roughly holds for your flow numbers.

### Step 6: check

```bash
bash check.sh
```

```text
PASS deploys_per_week = 9.8
...
PASS findings mention: hotfixes_not_linked_to_incidents
```

Tolerances: 0.5 on deployments per week, 5 percent on lead time, recovery time and flow time, 1.0 point on percentages, 0.3 on WIP and throughput. The findings are matched by keywords (for example pod/restart, merge/first commit, hotfix/link); a person should still read them.

## Validation

`check.sh` passes only when all eight metrics are within tolerance and the findings mention each defect. After `setup.sh` it must fail (broken start); after `solution.sh` it must pass.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Deployments per week about 9 instead of 9.8 | Hotfix deployments excluded | They are real deployments; include them |
| Change fail rate 2.4 percent | Only the two incidents with the field filled in were linked | Link the other ten through the hotfix messages |
| Change fail rate too low after linking | Linked to the first deployment of the day | Take the last pipeline deployment before the incident started |
| Lead time near 60 hours but not within 5 percent | Used `created_at`, or merge, or included hotfix deployments with no pull request | Start at `first_commit_at`; skip deployments without a pull request |
| WIP off | Snapshot not at 00:00 UTC, or unfinished items mishandled | Use the 60 midnights from the window start |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Recompute the dashboard's three numbers while fixing one defect at a time, and see how much each one moved the result.
- Plot weekly change fail rate for the corrected data. Where does it start to rise?
- Write a one-page measurement plan for the team (lesson section 4.7) that would have prevented all three defects.

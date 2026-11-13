---
id: C16-L25
course: C16
module: C16-M7
title: "Troubleshooting: the surprising bill"
level: intermediate
type: hands-on
estimated_minutes: 90
prerequisites: [C16-L24]
environment: local
cost: "Free"
tools: ["Python 3.9 or newer (recorded with CPython 3.13.17; standard library only for the lab scripts)", "DuckDB 2.0.0 (optional, pip install duckdb; used for the SQL examples)", "Bash (Linux, macOS, or Git Bash on Windows)"]
diagrams: []
labs: [C16-LAB25]
browser: {runtime: drill, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Troubleshooting: the surprising bill

## 1. Lesson introduction

It is the second week of November. The finance contact for Brewbase forwards the October cloud invoice with one line of text: "This is three times September. What happened?" Orders were flat. Nobody deployed a big feature. The platform engineer opens the billing console and sees a stacked bar chart whose last bar is much taller, and a list of 1,400 line items.

A surprising bill is a **troubleshooting problem**, and it responds to the same method as a failing service: form a hypothesis from the evidence, narrow it down by slicing the data, find the **cause** rather than the symptom, fix it, and add a control so the same failure is detected sooner next time. The evidence is a **billing export**: a table with one row per resource, per usage type, per day. The difference from an outage is the clock. An outage hurts now; a billing leak hurts a little more every day until someone notices, so the main skill is finding it fast and the main defence is to make it visible early.

This lesson teaches you to read a billing export in FOCUS-style columns, to slice it by service, usage type, resource and tag, to recognise the classic spikes (NAT data processing, a forgotten test environment, orphaned disks and snapshots, verbose logging, cross-region replication), to understand why untagged spend is hard to attribute, and to propose preventive controls with named owners. The lab gives you a synthetic three-month export in which Brewbase's bill triples, and you find three causes and quantify each.

**The problem this lesson solves:** the bill is much bigger than expected and you must explain exactly why, with numbers, in an incident note that leads to controls rather than blame.

## 2. Prerequisites

- C16-L24: pricing dimensions, hidden costs, tags and budgets. This lesson assumes you can recognise a NAT gateway meter or a log-ingestion meter in a list.
- Basic Python (read a CSV, sum with a dictionary) or basic SQL (`GROUP BY`). The lab scripts use only the Python standard library; the DuckDB examples are optional.
- A terminal: Linux, macOS, or Git Bash on Windows.

**Self-check:**
1. Which two meters does a NAT gateway have? (hourly existence, GB processed)
2. What is the difference between a budget and an anomaly alert?
3. What does the expression `quantity x price` have to do with explaining a bill?

## 3. Learning objectives

After this lesson you will be able to:

1. **Investigate** a cost spike in billing data by service, resource, usage type and tag.
2. **Identify** idle and orphaned resources and data-transfer patterns that caused the spike.
3. **Propose and justify** preventive controls (budgets, anomaly alerts, tagging policy, cleanup automation) and name who owns each.

## 4. Conceptual explanation

### 4.1 What a billing export contains

Each provider can deliver detailed billing data as files (CSV or columnar formats) to a storage bucket, and the FinOps community publishes an open specification called **FOCUS** (FinOps Open Cost and Usage Specification) that defines common column names so tools can read data from different providers. The names below follow FOCUS in spirit; the real column names, formats and how many days the data lags differ between providers, so check your provider's documentation. This course's synthetic export uses these columns:

| Column | Meaning | Why it matters when investigating |
|---|---|---|
| `ChargePeriodStart` | the day (or hour) the usage happened | find *when* a spike began |
| `BillingPeriodStart` | the month the charge belongs to | compare month to month |
| `ServiceName` | the product family (Compute, Database, Networking, ...) | first, coarse slice |
| `UsageType` | the specific meter (VM-Hours, NAT-Data-Processed-GB, Log-Ingestion-GB, ...) | the most informative slice |
| `ResourceId` / `ResourceName` | which thing generated the usage | find the culprit |
| `ConsumedQuantity` and `ConsumedUnit` | how much was used | check quantity against expectation |
| `ListUnitPrice` | price per unit | tells you whether it is quantity or price that changed |
| `BilledCost` | the money | what you sum and compare |
| `Tags` | JSON key-values such as `{"env":"prod","owner":"platform"}` | attribute spend to a team or environment |

You will study allocation and unit economics in depth in C27. Here you only need the habit: **every cost line is quantity x price for a usage type on a resource on a day**.

### 4.2 The investigation funnel

A reliable method for any spike is to narrow in four moves, each answering one question:

1. **When?** Total cost per day (or per month first). A step up on a single date points to a deployment or a configuration change; a slow ramp points to growth or accumulating data; a weekend pattern points to traffic.
2. **Which service and usage type grew?** Group by `ServiceName` and `UsageType` and compare the current month with the last "normal" month. The largest positive differences are your leads.
3. **Which resource?** For each lead, group by `ResourceName` or `ResourceId`. A usage type that grew on one resource is a different story from a usage type that grew on every resource.
4. **Who owns it, and why?** Look at `Tags`. If the tags name an owner, ask them. If the resource is untagged, search by name, creation date and neighbours (the same day other resources were created), then check change history in your version control and deployment logs.

Then **quantify**: for each cause write the amount it contributed, and check that the causes together explain most of the increase. If they do not, you have missed one.

### 4.3 The classic spikes

Most surprising bills come from a small set of patterns. Learn to recognise their signatures.

**1. NAT data processing.** Private machines reach the internet and many provider services through a NAT gateway that charges per GB processed. A job that moves a lot of data to a service the machine could reach another way (object storage, a container registry, a package mirror) multiplies the charge. *Signature:* `NAT-Data-Processed-GB` quantity jumps on one gateway from one date, while hourly NAT cost is flat. *Fix:* a private endpoint (gateway or interface endpoint, private link or Private Service Connect depending on the provider) for that service, so the traffic does not traverse the NAT gateway; confirm on the provider's pricing page how endpoints are billed, since they can have their own hourly and per-GB charges.

**2. The forgotten test or staging environment.** Someone clones production for a test and nobody deletes it. Everything in it that is billed per hour (VMs, databases, load balancers, NAT gateways, public IPv4 addresses) accrues around the clock. *Signature:* several new resources whose first appearance is on the same day, with only fixed hourly meters and almost no traffic. *Fix:* an `expires` tag, an environment lifecycle (create, test, destroy), and scheduled shutdown or cleanup automation.

**3. Unattached disks and old snapshots.** Deleting a VM may leave its disk; backups taken daily with no retention rule grow without bound. *Signature:* storage GB-months that creep up even though the number of VMs is flat; disks reported as "available" or "unattached" by the provider's inventory. *Fix:* delete-on-termination settings, lifecycle policies, a report of unattached volumes.

**4. Verbose logging.** A debug flag left on multiplies log volume, and log ingestion is billed per GB. *Signature:* `Log-Ingestion-GB` jumps from one date and stays high. *Fix:* log level controlled by configuration with an automatic return to normal, sampling, filters before ingestion, retention limits.

**5. Cross-region (or cross-zone) replication and traffic.** Enabling replication of storage or databases to another region adds storage and transfer charges. *Signature:* a data-transfer usage type for inter-region traffic appears or jumps, and a second copy of storage appears in another region. *Fix:* replicate only what the recovery plan needs, with a lifecycle rule on the copy.

Others worth knowing: egress to the internet from a chatty integration, idle load balancers, unused public IPv4 addresses, over-provisioned database instances, and managed services left running after a trial.

### 4.4 Untagged spend and why it is hard to attribute

**Untagged spend** is cost on resources that carry none of the tags you use for allocation. It matters because every other control depends on knowing whose money it is. With no owner tag, the alert goes to a mailbox that nobody reads; at month end finance cannot assign the cost to a team; and when you want to delete a suspicious resource you cannot tell whether it is safe. Attribution then relies on detective work: resource names, creation time, the account or subscription it lives in, who created it (from the audit log), and which other resources it talks to.

Some costs cannot be tagged at all (support plans, some data transfer lines, shared networking), so a mature practice also has **allocation rules** for shared costs. For now: track the percentage of spend that is untagged as a health metric and set a target (for example below 5 percent) that someone owns.

### 4.5 Preventive controls and who owns them

A cost incident ends with controls, each with an **owner** (a role that can act), not just a purpose.

| Control | What it does | Typical owner |
|---|---|---|
| Budget with actual and forecast alerts | Emails when spend crosses a threshold | Engineering manager or account owner |
| Anomaly alert | Detects unusual daily patterns even under the monthly budget | Platform/FinOps engineer |
| Required tags (policy or template check) | Makes spend attributable from creation | Platform team |
| `expires` tag and cleanup automation | Deletes or stops temporary resources | Environment owner, enforced by platform |
| Private endpoints for heavy service traffic | Avoids NAT processing charges | Network/platform engineer |
| Log level and retention standard | Bounds ingestion and storage cost | Service owner with SRE |
| Weekly cost review (top movers, untagged %) | Catches drift while it is small | Rotating engineer on duty |
| Quotas or guardrails on expensive services | Prevents surprise large resources | Cloud platform/security team |

Prefer controls that act **automatically and early** (a policy that rejects an untagged resource) over controls that depend on a person remembering to look. And keep the tone blameless: the incident note describes a system that allowed the problem, not a person who caused it.

### Key terms

- **Billing export:** a detailed file of cost line items, per resource, usage type and period.
- **FOCUS:** an open specification of common billing-data column names, to read costs consistently across providers.
- **Usage type:** the specific meter a line item belongs to (for example NAT data processed).
- **Cost spike:** a sudden rise in daily or monthly cost that is not explained by traffic.
- **Idle resource:** a resource that bills but does no useful work.
- **Orphaned resource:** a resource that lost its owner, such as an unattached disk.
- **Untagged spend:** cost that cannot be attributed because required tags are missing.
- **Anomaly alert:** a rule that flags statistically unusual spend.
- **Cost incident note:** a short blameless write-up of impact, causes, amounts and preventive actions.

## 5. Architecture and working principles

### 5.1 The tools for slicing the data

You need only one of two approaches. Both work on a CSV file of a few thousand rows, and both scale to millions.

- **Python standard library:** `csv.DictReader` plus a `defaultdict(float)` grouping on any column. Zero installation. The lab's reference script `analyze.py` is about 90 lines.
- **DuckDB** (optional): an embedded analytical database that queries CSV files directly with SQL. `pip install duckdb`, no server. SQL is the natural language for "group by, compare, rank".

A **group-by** is the single operation behind the whole investigation: choose a key (a column or an expression), sum `BilledCost` per key, sort descending. Comparing two months is two group-bys and a subtraction.

### 5.2 Where the leaks hide in the Brewbase architecture

Recall the Brewbase production design from the earlier lessons: application VMs, a managed database, a load balancer, a NAT gateway for private machines, object storage for backups, and logs. A cost leak can be attached to almost any arrow in that diagram.

```text
VMs (time)            -> idle or duplicated machines (a cloned environment)
database (time+GB)    -> a second database nobody uses
load balancer (time)  -> a balancer with no healthy targets
NAT gateway (time+GB) -> a job moving a lot of data through the gateway
object storage (GB)   -> backups without retention
logs (GB ingested)    -> debug level in production
```

When you investigate, walk this list and ask for each arrow: did the quantity change, or the number of resources, or the price? Price almost never changes mid-month for the same usage type, so the answer is nearly always *quantity* (more GB, more hours) or *count* (more resources).

### 5.3 The scenario for this lesson and lab

The export covers 1 August to 31 October 2026 for an invented provider ("Examplecloud") with invented prices, around 1,400 rows. Orders per day are flat at roughly 5,000. The monthly totals are the symptom:

| Month | Total (USD, synthetic) | Orders | Per 1,000 orders |
|---|---|---|---|
| August | 631.12 | 151,956 | 4.15 |
| September | 609.38 | 148,287 | 4.11 |
| October | 1,937.73 | 152,057 | 12.74 |

October is 3.2 times September while orders are flat, so cost per 1,000 orders tripled. That is the first insight, and it comes from the unit cost you learned in C16-L24: the business did not triple, the system became less efficient. The next sections find out why.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The cloned environment.** A team clones production into a staging account "for a week" before a big release. The release slips, the team moves to other work, and the clone runs for months. Nobody is blamed; the cloning script simply had no `expires` tag and no teardown step. A weekly report of resources older than their expiry date would have flagged it in the first week.

**The nightly backup through the gateway.** A new backup job copies database dumps from a private subnet to object storage every night. The traffic goes through the NAT gateway because that was the default route. The per-GB processing charge is small per gigabyte and large per month. The engineer who wrote the job tested it with one megabyte and never saw a cost; the fix is a private endpoint to object storage plus a check in design review that "data-heavy jobs state their network path".

**The debug flag that outlived the bug.** During an incident someone sets the log level to debug. The incident is resolved and the flag stays. Ingestion volume grows many times over and the ingestion meter becomes the second-largest line in the bill. The lasting fix is a configuration that **expires**: debug mode that reverts after a fixed duration, and an alert on ingestion volume.

## 7. Technical demonstration

All commands were run with CPython 3.13.17 and DuckDB 2.0.0 on the synthetic export from the lab. They work in Linux, macOS and Git Bash. First generate the data (the lab's `setup.sh` does this for you):

```bash
python3 files/gen_billing.py ~/c16-lab25
```

### 7.1 When did it start? Look at the daily totals

Group by day and look for steps. Using DuckDB:

```sql
-- start duckdb, then:
CREATE VIEW b AS SELECT * FROM read_csv_auto('billing_export.csv');
SELECT ChargePeriodStart AS day, round(sum(BilledCost), 2) AS cost
FROM b
WHERE ChargePeriodStart IN ('2026-09-30', '2026-10-01', '2026-10-05', '2026-10-06', '2026-10-08', '2026-10-09')
GROUP BY 1 ORDER BY 1;
```

```text
2026-09-30    20.26
2026-10-01    36.41     <- step of about 16.15
2026-10-05    36.67
2026-10-06    49.92     <- step of about 13.25
2026-10-08    49.91
2026-10-09    67.75     <- step of about 17.84
```

Three separate steps on three dates, each staying high afterwards. A single cause would give one step; three steps mean three independent changes. Dates are strong clues: check deployments and change history for 1, 6 and 9 October.

### 7.2 Which service and usage type grew?

With the Python reference script (standard library only):

```bash
python3 files/analyze.py ~/c16-lab25 summary
```

```text
Monthly totals:
  2026-08      631.12
  2026-09      609.38
  2026-10     1937.73

Largest increases 2026-09 -> 2026-10 by service and usage type:
    +448.70  Monitoring / Log-Ingestion-GB
    +352.58  Networking / NAT-Data-Processed-GB
    +230.40  Database / DB-Instance-Hours
    +229.00  Compute / VM-Hours
     +34.56  Networking / NAT-Hours
     +19.20  Load Balancing / LB-Hours

Resources that did not exist in 2026-09: 6; total 510.65
   235.08  stg-db
    74.40  stg-vm-3
    74.40  stg-vm-2
    74.40  stg-vm-1
    33.76  stg-nat
    18.61  stg-lb
```

Read this carefully, because it contains a trap. Three usage types stand out: log ingestion, NAT data processed, and then **database instance-hours and VM-hours**. The last two are fixed hourly meters that rose by exactly the cost of new resources; they are the *same* cause as the six resources listed at the bottom (`stg-*`), not two more causes. Add the six `stg-*` resources (510.65) to the two usage-type increases (448.70 + 352.58) and you reach 1,311.93, which is close to the actual rise of 1,328.35 (1,937.73 - 609.38); the remainder is small day-count and weekend effects. When your causes add up to the increase, stop looking.

The same slice in SQL:

```sql
SELECT UsageType,
       round(sum(BilledCost) FILTER (WHERE BillingPeriodStart = '2026-10-01')
           - sum(BilledCost) FILTER (WHERE BillingPeriodStart = '2026-09-01'), 2) AS delta
FROM b GROUP BY 1 ORDER BY delta DESC LIMIT 3;
```

```text
Log-Ingestion-GB          448.7
NAT-Data-Processed-GB     352.58
DB-Instance-Hours         230.4
```

### 7.3 Which resources? New things with no traffic

```sql
SELECT ResourceName, round(sum(BilledCost), 2) AS cost
FROM b GROUP BY 1
HAVING min(ChargePeriodStart) >= '2026-10-01'
ORDER BY cost DESC;
```

```text
stg-db      235.08
stg-vm-3     74.4
stg-vm-1     74.4
stg-vm-2     74.4
stg-nat     33.76
stg-lb      18.61
```

`HAVING min(ChargePeriodStart) >= ...` keeps resources whose *first* charge is in October. Their names (`stg-` for staging), the fact that they all appear on 1 October, and their consumption data point to one cause: a staging environment. Check what they *do*: `ConsumedQuantity` for the load balancer's data is 0.05 GB a day and the NAT gateway moves 0.2 GB a day. An environment with three VMs, a database and a load balancer that handles 50 MB a day is idle.

### 7.4 Who owns it? Slice by tag

```sql
SELECT coalesce(json_extract_string(Tags, '$.owner'), '(no owner tag)') AS owner,
       round(sum(BilledCost), 2) AS cost
FROM b WHERE BillingPeriodStart = '2026-10-01'
GROUP BY 1 ORDER BY cost DESC;
```

```text
platform          1427.07
(no owner tag)     510.65
```

26 percent of October spend (510.65 of 1,937.73) has **no owner**. Exactly the idle staging environment is untagged (some resources carry `env=staging` but no owner; the load balancer and NAT gateway carry no tags at all). That is why nobody noticed: a budget alert with no owner goes to nobody.

### 7.5 Quantify the other two causes

Look at the quantities on one ordinary day in each month for the NAT gateway and the logs. The jump is in quantity, not in price (`ListUnitPrice` is unchanged in all rows), which tells you the *usage* changed:

- NAT data processed on `nat-prod`: about 6 GB per day before 6 October, about 300 GB more per day from that date. Extra cost per day = 300 x 0.045 = 13.50, matching the step of about 13.25 in section 7.1 (the daily jitter in the data explains the small difference).
- Log ingestion on `logs-prod`: about 8 GB per day before 9 October, then about 37 GB more per day. Extra cost per day = 37 x 0.50 = 18.50, matching the step of about 17.84.

Multiply the daily extra by the number of days it ran: 26 days of backup traffic (6 to 31 October) and 23 days of debug logging (9 to 31 October). The script gets the same numbers by subtracting September from October for that usage type.

### 7.6 The result

```bash
python3 files/analyze.py ~/c16-lab25 solve
```

produces `findings.json` with three causes:

| Cause | October amount (USD, synthetic) | Signature |
|---|---|---|
| Idle staging environment (6 `stg-*` resources) | 510.65 | new on 1 Oct, fixed meters only, no owner |
| NAT-processed backup traffic | about 352 | NAT data processed +300 GB/day from 6 Oct |
| Debug logging left on | about 444 to 449 | log ingestion +37 GB/day from 9 Oct |

Together about 1,306 to 1,312 of the 1,328 increase. The reference answer key was generated with the data, and the lab accepts amounts within 5 percent.

## 8. Hands-on lab

The full lab is in [`../labs/LAB25_Find_Why_Brewbases_Bill_Tripled/README.md`](../labs/LAB25_Find_Why_Brewbases_Bill_Tripled/README.md). Summary:

- **Level:** full automation (local, offline, free). It starts from a **broken environment**: a bill that tripled and no explanation.
- **Starting state:** `setup.sh` generates `billing_export.csv` and `orders_daily.csv` in `~/c16-lab25` from a deterministic script. No cloud account, no network, no secrets.
- **Your task:** with Python or DuckDB, find the three causes, quantify each in USD, and write `findings.json` and a short `incident_note.md` with impact, causes and preventive controls.
- **Validation:** `bash check.sh` fails right after setup (nothing is explained yet) and passes when each amount is within 5 percent of the answer key and the note names at least three preventive controls.
- **Cleanup:** `bash cleanup.sh` removes the work directory. Nothing was created in any cloud.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Your causes add up to more than the total increase | You counted the same money twice, for example the fixed VM-hours increase **and** the new resources that cause it | Group by resource as well as by usage type; assign each dollar to exactly one cause |
| Your causes add up to far less than the increase | A cause is missing, or you compared a short month with a long one | Check each leading usage-type difference; compare daily averages |
| `check.sh` says a cause is outside 5 percent | You used the whole October cost of a usage type rather than the **increase** over the normal month | Subtract the baseline (September level) from October |
| `check.sh` says an unknown cause id | You invented your own id | Use the ids in the lab README exactly: `idle_staging`, `nat_backup_traffic`, `debug_logging` |
| `ModuleNotFoundError: duckdb` | DuckDB is optional and not installed | `pip install duckdb`, or use the Python-only reference approach |
| `python3` not found on Windows | The interpreter is called `python` | `export PYTHON=python` before running the scripts |
| Dates parse as text and comparisons look wrong | CSV types not inferred | Compare ISO strings (they sort correctly) or cast with `CAST(... AS DATE)` |
| You blame a person in the note | Natural instinct | Rewrite as "the process allowed X": missing expiry tag, no default log expiry |

## 10. Best practices

- **Establish the baseline first:** know last month's total and last month's unit cost before you open the export.
- **Follow the funnel:** when, which usage type, which resource, who owns it. Quantify each cause and check that the causes explain most of the increase.
- **Separate quantity from price:** if `ListUnitPrice` did not change, the story is usage or resource count.
- **Count each dollar once:** attribute a cost to exactly one cause, even when it shows up under several usage types.
- **Treat untagged spend as a finding of its own** and track its share over time.
- **Add controls with owners and automation**, not reminders: budgets, anomaly alerts, policy-enforced tags, expiry, endpoints, log standards.
- **Write it up blamelessly:** impact, timeline, causes with amounts, actions, owners, review date.
- **Verify provider facts at the time of the fix:** endpoint pricing, log pricing and free allowances change.

## 11. Knowledge check

Answers are in [`../exercises/L25_answers.md`](../exercises/L25_answers.md).

1. **(Multiple choice)** Which pattern in a billing export most strongly suggests a forgotten test environment?
   a) One usage type grows on an existing resource  b) Several new resources appear on the same date with only hourly meters and near-zero traffic  c) The unit price of VM-Hours doubles  d) Egress rises at the weekend
2. **(Multiple choice)** A job copies 300 GB a day from a private subnet to object storage through a NAT gateway. What is the most direct fix?
   a) Larger instance  b) Spot instances  c) A private endpoint to object storage so the traffic bypasses the NAT gateway  d) Delete the bucket
3. **(Scenario)** Monthly total rises from 609 to 1,938 while orders stay flat. Compute the cost per 1,000 orders for both months, given 148,287 and 152,057 orders.
4. **(Conceptual)** Why is "untagged spend" a problem beyond bookkeeping?
5. **(Scenario)** You find that `VM-Hours` rose by 229 and that six new resources cost 510.65 in total. Should you report two causes or one? Explain.
6. **(Practical)** Write the DuckDB (or Python) query that lists resources whose first charge is in the latest month.
7. **(Conceptual)** Name three preventive controls for log-ingestion cost and an owner for each.
8. **(Scenario)** A daily-total chart shows three step increases on three dates, all persisting. What does that tell you, and what would you check for each date?
9. **(Conceptual)** Why should a budget alert be paired with an anomaly alert?
10. **(Scenario)** The incident note says "Priya left debug logging on." Rewrite the sentence in a blameless way.

## 12. Practical assignment

**Scenario.** Your engineering manager asks for a written explanation of October's bill by end of day, and a proposal that prevents a repeat.

**Task.** Run the lab (setup, analysis, note). In addition to the lab deliverables:

1. Write the three queries or the script that produced the amounts, and save them with the note.
2. Add a "controls" table with, for each cause, the control, its owner (a role) and how you will know it works (a metric or alert).
3. Compute the expected monthly saving if all three causes are fixed, and the resulting cost per 1,000 orders.

**Acceptance criteria.**

- Each of the three causes is identified with an amount within 5 percent of the true value.
- The note has impact, causes with amounts and evidence, and prevention; it is blameless.
- Every control has an owner and a verification signal.
- No dollar is counted under two causes.
- Queries or script are reproducible by a colleague.

Hints: [`../exercises/L25_hints.md`](../exercises/L25_hints.md). Reference solution: [`../exercises/L25_solution.md`](../exercises/L25_solution.md).

## 13. Lesson summary

- A surprising bill is a troubleshooting problem: slice a billing export by time, service, usage type, resource and tag until the cause is found, then quantify and fix it.
- Every cost line is quantity times price for a usage type on a resource; a spike is almost always a change in quantity or resource count.
- The classic spikes: NAT data processing, forgotten test environments, orphaned disks and snapshots, verbose logging, cross-region replication.
- Untagged spend cannot be attributed, alerted or safely deleted; track and reduce it.
- Count each dollar once: fixed-hour increases are usually the symptom of new resources.
- Preventive controls need owners and should be automatic: budgets, anomaly alerts, required tags, expiry and cleanup, private endpoints, log standards.
- Write a blameless note that quantifies impact and leads to controls.

## 14. Further learning

Optional. This lesson is complete without these.

- [Introduction to FinOps (free course)](https://learn.finops.org/introduction-to-finops) (FinOps Foundation): lifecycle and vocabulary behind cost allocation and anomaly management; free with registration.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): its cost optimisation pillar includes expenditure awareness practices that map onto this lesson.
- [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) (Microsoft): cost optimisation guidance and checklists.

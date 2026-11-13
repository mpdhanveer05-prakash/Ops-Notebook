---
id: C10-L09
course: C10
module: C10-M4
title: DORA metrics from raw data
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C10-L08]
environment: local
cost: "Free"
tools: ["Python 3.12 or newer (standard library only), or a spreadsheet application (LibreOffice Calc, Excel or Google Sheets)", "A text editor", "The lab dataset: four CSV files and a window description (provided)"]
diagrams: [C10-D08]
labs: [C10-LAB09]
browser: {runtime: drill, mode: full, engine: DRILL-DORA}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# DORA metrics from raw data

## 1. Lesson introduction

The Brewbase platform director asks a fair question in the monthly review: "Are we getting better at delivering software?" Three people answer at once. The orders-api lead says "we deploy all the time". The inventory-api lead says "we are shipping features faster than ever". The web lead says "we are very stable". All three are telling the truth about something, and none of them can be checked. Nobody brought numbers, and if they had, each would have chosen a different number.

The research programme known as **DORA** (DevOps Research and Assessment, now part of Google Cloud) spent years looking for a small set of measures that predict whether a software team delivers well and whether the people in it are doing well. What came out are five **software delivery metrics**. They are not magic and they are not a scoreboard, but they have two properties that make them useful. First, each can be computed from data your tools already produce: commits, deployment records and incident tickets. Second, they are used in pairs: how fast you ship, and how often shipping hurts.

This lesson is hands-on because the definitions are the easy part. The hard part is the data. Deployment records contain staging deployments, webhook retries that arrive twice and rollbacks. Incidents are not linked to the deployment that caused them. A single outlier can drag an average somewhere nobody recognises. You will compute all five metrics from a raw 90-day export for three Brewbase services, and then learn how they are gamed and how to use them without damaging the team you are trying to help.

**The problem this lesson solves:** without agreed, computable definitions, "are we improving?" is answered by the loudest opinion; with them, a team can see its own trend and decide what to improve next.

## 2. Prerequisites

- [C10-L08](L08_The_DevOps_Family_Security_Reliability_And_Operations.md): the incident lifecycle (detect, respond, recover, learn) and why change approval policy affects speed and stability.
- C10-L02 and C10-L06 vocabulary: lead time, deployment pipeline, deployment versus release.
- C05-L10 (owner of the data-handling skills): reading CSV files and parsing timestamps in Python. If you use a spreadsheet instead, you need `MEDIAN`, `COUNTIFS`, and the ability to subtract two timestamps.

**Self-check:**
1. What is the difference between a deployment and a release?
2. If an incident starts at 14:02 and is resolved at 15:17, how long was it, in minutes?
3. Why is a median often a better summary than a mean for durations?

## 3. Learning objectives

After this lesson you will be able to:

1. **Define** each of the five DORA software delivery metrics precisely, with its data source and unit.
2. **Calculate** deployment frequency, change lead time, change fail rate, failed deployment recovery time and rework rate from raw deployment, commit and incident data.
3. **Interpret** the results as a profile of speed and stability, and as a trend, against the current DORA research rather than a single score or a rank.
4. **Explain** how the metrics are gamed, using Goodhart's law, and **design** safeguards for using them with teams.

## 4. Conceptual explanation

### 4.1 Five metrics, two questions

DORA's software delivery performance model uses five metrics, grouped under two questions. The wording below paraphrases the definitions published on the DORA site (dora.dev); read the originals before you quote them to anyone.

**Throughput: how much change flows through the system?**

| Metric | What it measures | Unit |
|---|---|---|
| **Deployment frequency** | How often changes are deployed to production, or the time between deployments | deployments per week (or day) |
| **Change lead time** | The time for a change to go from committed to version control to running in production | hours or days (a median) |
| **Failed deployment recovery time** | How long it takes to recover after a deployment that needed immediate intervention | minutes or hours (a median) |

**Instability: how well do the deployments go?**

| Metric | What it measures | Unit |
|---|---|---|
| **Change fail rate** | The share of deployments that need immediate intervention afterwards, such as a rollback or a hotfix | percent of deployments |
| **Rework rate** | The share of deployments that were unplanned and happened because of an incident in production | percent of deployments |

Notice that the DORA metrics page lists recovery time under throughput even though it is about failure, while other writers file it under stability. Do not spend time on the label; what matters is that you always read the five together.

A **deployment** here means a change put into the production environment. A **change** is a unit of work that arrives in production together, usually one or more commits, often one pull request. These words are doing a lot of work, and you will see in the lab how a differing reading of them moves the numbers.

### 4.2 How the model evolved

The model has changed over the years, and older articles and slide decks show the older version. Three changes matter. Treat the dates as approximate, and check the current reports on dora.dev, because this is the part of the field that moves.

1. **Four metrics became five.** Early reports used four: deployment frequency, lead time for changes, change fail rate and **time to restore service** (often called MTTR, mean time to restore or recover).
2. **MTTR was renamed.** Time to restore service became **failed deployment recovery time**. The reasoning is that the metric should concern incidents caused by your own deployments, not every outage, such as a cloud provider failing, which says little about how your delivery process performs.
3. **Rework rate was added.** Reports from around 2024 added a fifth metric, the share of deployments that are unplanned fixes for production incidents. It gives a second angle on instability that is not the same as change fail rate, because it counts the repair work, not the failure.

A fourth change is about reporting. Earlier reports sorted teams into fixed **performance tiers** (low, medium, high and elite) with thresholds such as "elite deploys on demand". More recent DORA reporting moves away from fixed tiers toward describing teams as profiles that combine the metrics and other factors. The DORA site's metrics page itself does not define tiers. I could confirm this only on that page when this lesson was written; read the latest annual report before you rely on any named profile. In this lesson the practical consequence is the same: **do not reduce a team to one label or one number.** Describe its profile: fast and stable, fast and fragile, slow and stable, slow and fragile, and which way each measure is moving.

One finding in this research deserves repeating, because it changes how you read the two tables above. Across the studies, speed and stability tend to rise together rather than trade off. Teams that deploy small changes often generally also recover faster and fail less. If your own data shows speed going up while stability falls, that is not a law of nature; it is a signal that something specific is wrong, and the data in this lesson's lab shows exactly such a case.

### 4.3 Data sources: where each metric comes from

Each metric needs data from one or more systems. Diagram C10-D08 shows the sources and the joins between them.

```mermaid
%% C10-D08 Where each DORA metric's data comes from
%% Used in: C10-L09. Alt text: Three source systems feed the five DORA metrics: version control gives the commit time for change lead time, the CI/CD system gives deployment events for deployment frequency and the other metrics, and the incident system gives start and resolution times for failed deployment recovery time, change fail rate and rework rate; joins on commit id and deployment id connect them.
flowchart LR
    subgraph SRC["Source systems"]
        VCS["Version control<br/>commit id, authored time"]
        CICD["CI/CD system<br/>deployment id, environment,<br/>time, commit ids"]
        INC["Incident system<br/>incident id, start, resolved,<br/>caused-by deployment, fix deployment"]
    end
    VCS -- "join on commit id" --> J1(["commit to deployment"])
    CICD --> J1
    CICD -- "join on deployment id" --> J2(["deployment to incident"])
    INC --> J2
    J1 --> LT["Change lead time<br/>(hours, median)"]
    CICD --> DF["Deployment frequency<br/>(per week)"]
    J2 --> CFR["Change fail rate<br/>(percent of deployments)"]
    J2 --> FDRT["Failed deployment recovery time<br/>(minutes, median)"]
    J2 --> RW["Rework rate<br/>(percent of deployments)"]
    classDef thr fill:#e8f1ff,stroke:#2b5fa5,color:#102a4c
    classDef ins fill:#fff0e0,stroke:#b5651d,color:#4a2a08
    class LT,DF,FDRT thr
    class CFR,RW ins
```

*Figure 1. Where each DORA metric's data comes from (C10-D08). Blue boxes are throughput metrics, orange boxes are instability metrics. Every metric is a join across at least two systems except deployment frequency.*

How to read it:

1. **Version control** records each commit with an id and an authored time. This is the starting clock for change lead time.
2. **The CI/CD system** records each deployment: an id, the target environment, the time, and the ids of the commits it contained. It is the source for deployment frequency on its own, and the bridge between commits and incidents.
3. The first join is **commit to deployment**: for each deployment, look up each of its commits and subtract the authored time from the deployment time. That gives change lead time.
4. **The incident system** records each incident with start and resolved times. For the DORA metrics it must also say which deployment caused the incident, and which deployment (if any) fixed it.
5. The second join is **deployment to incident**: a deployment named as the cause of an incident is a failed deployment, which gives change fail rate. The incident's duration is the recovery time. A deployment named as the fix is an unplanned deployment, which gives rework rate.

*Alt text: three source systems, two joins, five metrics; the joins are where data quality problems appear.*

The hardest part in real life is that last join. Many incident tools have a free-text "cause" field and nobody fills in the deployment id. A team that wants these metrics usually has to change its working practice first, for example by requiring that every incident ticket and every hotfix pull request references the deployment or change it relates to. Metrics are a by-product of a habit, not of a tool.

### 4.4 From definitions to rules you can compute

A definition in words is not a calculation. Before you touch any data, write down the rules you will apply, because every number in this lesson depends on them. These are the rules used in the lab (they are choices, and a different team could choose differently as long as it is consistent and says so):

1. **Production only.** Only deployments to the production environment count. Staging, test and preview deployments are useful, but they are not what customers run.
2. **One row per deployment.** If the same deployment id appears twice (a webhook retried, or an export was merged twice), count it once.
3. **Deployment frequency** = production deployments divided by the number of weeks in the window.
4. **Change lead time** = deployment time minus authored time of the commit, computed for every commit in every production deployment, then summarised by the **median**. Commits that have not been deployed yet are not in the calculation (and you should report how many there are, since leaving them out flatters the number).
5. **Change fail rate** = production deployments that an incident names as its cause, divided by all production deployments, as a percentage.
6. **Failed deployment recovery time** = for each incident caused by a deployment, resolved time minus started time; summarised by the median. Incidents with no deployment cause (a cloud provider outage, an expired certificate) are excluded from this metric; they matter, but they measure something else.
7. **Rework rate** = production deployments that an incident names as its fix, divided by all production deployments, as a percentage. A failure repaired by switching a feature flag off or restarting a service produces no fix deployment, so it counts towards change fail rate but not towards rework rate.

**A worked example by hand.** A service had six production deployments in a 14-day window (two weeks). Each deployment contained one or more commits; the table shows, for each commit, the hours between its authored time and the deployment.

| Deployment | Commit lead times (hours) | Caused an incident? | Fixed an incident? |
|---|---|---|---|
| A | 6, 10 | no | no |
| B | 30 | no | no |
| C | 8 | yes, INC-1 | no |
| D | 2 | no | yes, INC-1 |
| E | 50, 20, 12 | no | no |
| F | 9 | yes, INC-2 | no |

INC-1 started and was resolved 90 minutes apart; INC-2 lasted 30 minutes and was fixed by turning a feature flag off, so it has no fix deployment.

- Deployment frequency: 6 deployments over 2 weeks = **3 per week**.
- Change lead time: the nine commit lead times sorted are 2, 6, 8, 9, 10, 12, 20, 30, 50. The median is the fifth value, **10 hours**. (The mean would be 147 / 9 = 16.3 hours; one 50-hour commit pulls it up.)
- Change fail rate: deployments C and F failed, so 2 / 6 = **33.3 percent**.
- Failed deployment recovery time: durations 90 and 30 minutes; the median of two values is their average, **60 minutes**.
- Rework rate: only D was an unplanned fix, so 1 / 6 = **16.7 percent**.

Check your understanding with this: if you forgot rule 2 and the export contained deployment E twice, which metrics would change? Frequency would become 7 per 2 weeks (3.5 per week), the lead time list would gain three values, and both rates would be computed over seven deployments instead of six. A single duplicated row quietly changes four of the five numbers.

### 4.5 Medians, outliers, windows and small samples

**Why medians.** Durations in software work are skewed: most changes are quick, a few are very slow. A mean is dragged by the slow ones; a median says what a typical change experienced. In the worked example the mean was 63 percent higher than the median. Recovery times are even more skewed, because one terrible night counts as much as ten quick rollbacks in a mean. The median is the sensible default for this reason. Report the median, and when it matters add the 90th percentile ("nine changes in ten took less than this") to describe the tail.

**Outliers are information, not noise.** A commit that waited 40 days probably sat on a branch or in a queue; do not delete it from the calculation, go and look at it. The median ignores it for the summary, and you investigate it separately.

**Time windows.** Choose a window (the lab uses 90 days) and assign each deployment to the window by its deployment time. For trends, cut the window into weeks. Two cautions. First, a window that starts in the middle of an incident will mis-assign it; assign each incident by its start time and say so. Second, a team that ships a few times a week produces weekly numbers that jump around, so look at four-week or longer trends before you conclude anything.

**Small samples.** In the lab dataset the web service has 26 production deployments and 2 failed ones. Its change fail rate is 7.7 percent, and one more failure would make it 11.5 percent. Do not read a four-point move on a sample that small as a trend. When you present a rate, show the counts beside it (2 of 26), and treat a small team's weekly percentages as noise.

### 4.6 Goodhart's law: when a measure becomes a target

**Goodhart's law** says that when a measure is turned into a target, people optimise the measure and it stops describing what you cared about. Every DORA metric can be gamed, usually without anyone intending to cheat. The people are rationally responding to what they were told to improve.

| If this is rewarded | The cheap way to improve it | What it destroys |
|---|---|---|
| Deployment frequency | Split changes into trivial deployments; deploy empty or no-op changes | The meaning of "a change reached customers" |
| Change lead time | Start the clock at pull-request open or at merge instead of at the first commit | The visible waiting time |
| Change fail rate | Do not link incidents to deployments; record problems as "not caused by the release"; fix problems with silent follow-up deployments | Honest incident data |
| Recovery time | Close the incident ticket early; reopen as a new ticket | The real duration customers experienced |
| Rework rate | Hide fixes inside the next planned deployment instead of a separate hotfix | The signal that quality is slipping |

Safeguards that work in practice, from least to most effort:

1. **Never read one metric alone.** A deployment frequency rise with a change fail rate rise is a warning, not a success. The lab data is built to show this.
2. **Look at trends in a team's own numbers, not at ranks across teams.** Teams differ in what they run, how old it is and how much risk it carries. A league table turns metrics into targets (rule of thumb: the moment a number appears on a leaderboard, expect it to be gamed).
3. **Let the team own the data.** The people being measured should be able to see, query and correct their own metrics, and should be involved in defining them. Publish metrics to teams, not about teams.
4. **Sample the raw records regularly.** Once a quarter, read ten deployment records and ten incident tickets end to end and check they match what the dashboard says. This is how the planted defects of C10-L10 would be caught.
5. **Do not attach metrics to individual performance reviews, bonuses or contractor penalties.** Reasoning about individuals from team-level delivery measures is both unsound and the fastest way to corrupt the data.
6. **Write definitions down and date any change.** A dashboard whose definition changed silently has a trend line that lies.
7. **Pair numbers with the team's own account.** The DORA research itself rests heavily on surveys of practitioners, and good teams combine system numbers with what people report: numbers show what happened, people explain why.

### 4.7 The capabilities behind the metrics

DORA does not stop at measuring. Its research identifies **capabilities**: practices, technical and cultural, that the studies link to better results on the metrics. The catalogue on dora.dev lists them with descriptions; examples include continuous integration, trunk-based development, test automation, deployment automation, working in small batches, streamlined change approval, loosely coupled architecture, monitoring and observability, and a generative organisational culture (Westrum, from C10-L03). The point is that the five metrics tell you where you are and the capabilities suggest what to work on, which is why the lab asks you to name one capability to improve for each service instead of only reporting numbers.

For a rough mapping that you will use in the write-up: a long **change lead time** points at batch size, waiting for approval and slow testing (small batches, streamlined approval, test automation); a high **change fail rate** points at weak testing and risky deployments (test automation, deployment automation, observability so failures are noticed quickly); a long **recovery time** points at slow detection or slow rollback (monitoring, a rollback that is a normal pipeline run, on-call readiness). Treat the mapping as a hypothesis to test with a small experiment, not as a diagnosis.

### Key terms

- **DORA**: the research programme (DevOps Research and Assessment, part of Google Cloud) behind the five software delivery metrics and the capability catalogue.
- **Throughput metrics**: deployment frequency, change lead time, failed deployment recovery time.
- **Instability metrics**: change fail rate, rework rate.
- **Failed deployment**: a deployment that required immediate intervention (rollback, hotfix, patch) after it went live.
- **Median**: the middle value of the sorted values; half the observations are smaller, half larger.
- **Goodhart's law**: a measure used as a target stops being a good measure.
- **Join**: matching records from two systems on a shared identifier, such as a commit id or a deployment id.
- **Performance profile**: a description of a team across several metrics and their trends, instead of one score or tier.

## 5. Architecture and working principles

Computing the metrics is a small data pipeline. The design principles are the same as for any reporting pipeline, and breaking them is how most real measurement bugs arise.

```text
 extract                clean                       join                        compute              present
 ---------              ------------------------    ------------------------    -----------------    ----------------
 commits.csv            keep production only        deployment -> its commits   five metrics per     table, weekly
 pull_requests.csv  ->  drop duplicate ids      ->  deployment -> incidents  ->  service, median  ->  trend, one-page
 deployments.csv        parse timestamps to UTC     (cause and fix)              + counts             interpretation
 incidents.csv          report rows removed
```

Five principles hold the pipeline together:

1. **Raw data stays untouched.** You read the exports and write results elsewhere. When a number is questioned you can rerun the whole thing.
2. **Every cleaning step is counted and reported.** "Removed 5 duplicate deployment rows and 3 incidents with no deployment cause" is part of the result, not a footnote.
3. **Time is UTC.** Mixing local times and UTC turns a lead time into nonsense twice a year. Convert at the edge.
4. **Counts travel with ratios.** A rate without its numerator and denominator cannot be sanity-checked.
5. **Definitions are code or a written page, not folklore.** The lab's reference calculator is under 100 lines; read it after you finish your own.

The data model is deliberately simple. `deployments.csv` has `deploy_id, service, env, deployed_at, commits`, where `commits` is a semicolon-separated list of commit ids. `incidents.csv` has `incident_id, service, started_at, resolved_at, caused_by_deploy, fix_deploy`. `commits.csv` has `sha, service, authored_at, pr`. In a real system the same information lives in your Git host, your CI/CD tool and your incident tool, and the "commits" field is exactly what a good pipeline writes into the deployment record.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of real companies.

**The dashboard that counted staging.** A team's first metrics dashboard shows 31 deployments a week. A careful engineer notices that 12 of them are to the staging environment and 4 are webhook retries. The real production number is 15. Nothing was dishonest; the dashboard's author wrote "any deployment event" and never wrote down the rules. After the correction the team's frequency looks halved, which is uncomfortable, and which is why the rules need to be agreed before the dashboard is shown to management.

**Fast, but getting worse.** Brewbase's inventory-api deploys more often every month, and its lead should be proud of it. The incident data tells a different story: in the first half of the window about one deployment in ten needed immediate intervention, in the second half about one in three, and recovery now takes hours. This is exactly the pattern the metrics were built to surface: throughput alone said "improving", while the pair said "something is breaking". You will find it in the lab data yourself.

**The league table.** A director wants a single sheet ranking twelve teams by deployment frequency. A team that owns a payments ledger, with mandatory external audits, will rank last by design; a team that owns a static marketing page will rank first. Within weeks the lower-ranked teams start splitting pull requests into trivial deployments to climb the table. The better arrangement is for each team to see its own four-week trend next to a short list of capabilities it has chosen to work on, with leadership looking at themes across teams (for example "waiting for approval is the largest part of lead time in six teams").

## 7. Technical demonstration

All commands run in Bash (Linux, macOS, or Git Bash on Windows) and use only the Python standard library. On Windows where `python3` is not found, set `PYTHON=python` or type `python`. The outputs below were produced by running the lab's scripts on the provided dataset (a fictional 90-day Brewbase export starting 2026-08-03).

### 7.1 Run the reference calculator

```bash
cd C10-LAB09-folder                      # wherever you keep the lab folder
bash setup.sh                            # copies the data to ~/c10-lab09/data
python3 files/reference/dora.py ~/c10-lab09/data ~/c10-lab09/out
```

```text
inventory-api    67 deploys    5.2/wk  lead   81.9h  CFR  23.9%  recovery 298.0 min  rework 17.9%
orders-api      129 deploys   10.0/wk  lead   28.2h  CFR   8.5%  recovery 53.0 min  rework 4.7%
web              26 deploys    2.0/wk  lead  242.2h  CFR   7.7%  recovery 160.0 min  rework 7.7%
rising instability: inventory-api
```

What each part means: `deploys` is the count after keeping only production and dropping duplicate ids; `/wk` divides by 90 / 7 = 12.86 weeks; `lead` is the median over every commit in every deployment; `CFR` is change fail rate; `recovery` is the median incident duration for incidents caused by a deployment; `rework` is the share of unplanned fix deployments. Read the three lines as three profiles, not as a ranking:

- **orders-api**: fast (about ten deployments a week, about a day from commit to production), mostly stable (about one failure in twelve, repaired in about an hour).
- **web**: slow (a median of about ten days from commit to production), stable on a small sample, and recovers slowly (160 minutes); with only two failures in the window the sample is too small to say why.
- **inventory-api**: moderately fast but the least stable: nearly one deployment in four needed immediate intervention, and recovery takes about five hours.

### 7.2 The weekly trend

The calculator also writes `out/weekly.csv`. This is the inventory-api part, as `week,deployments,failed,change_fail_rate_pct`:

```text
week 0:  5 deployments, 0 failed        week 7:  8 deployments, 3 failed
week 1:  5 deployments, 0 failed        week 8:  6 deployments, 2 failed
week 2:  5 deployments, 0 failed        week 9:  6 deployments, 1 failed
week 3:  3 deployments, 0 failed        week 10: 6 deployments, 1 failed
week 4:  4 deployments, 1 failed        week 11: 4 deployments, 3 failed
week 5:  3 deployments, 0 failed        week 12: 8 deployments, 3 failed
week 6:  4 deployments, 2 failed
```

(The file has one more column, the percentage; the layout above is a readable rewrite of the same data.) Group it in four-week blocks and the story is clear: weeks 0 to 3 had 0 failures in 18 deployments, weeks 4 to 7 had 6 in 19 (31.6 percent) and weeks 8 to 12 had 10 in 30 (33.3 percent). The failures did not creep up gently; something changed around week 4. That is the question the team should now investigate: what changed in week 4? A new dependency, a new test gap, a staffing change? The metrics cannot answer it; they tell you where to look.

### 7.3 What goes wrong without the cleaning rules

Count rows instead of applying the rules and the picture changes:

```text
rule applied                      orders-api   inventory-api   web
production only, de-duplicated    10.0 / wk    5.2 / wk        2.0 / wk    (correct)
every row in deployments.csv      18.0 / wk    8.9 / wk        3.7 / wk    (staging and duplicates included)
```

The naive counts nearly double deployment frequency. The raw file has 393 rows; 5 are exact duplicates of a production deployment (a webhook fired twice) and 166 are staging. The data-quality issue is not hidden: it is simply in the export, and the only defence is a habit of looking at the raw rows before you trust any computed number. Try `cut -d, -f1 deployments.csv | sort | uniq -d` to list the duplicated ids.

### 7.4 The same calculation in a spreadsheet

If you prefer a spreadsheet, import the four CSV files into four sheets. These formulas show the approach (written for Excel and LibreOffice Calc; they were not executed when this lesson was written, so check them on your data):

```text
Deployments sheet, helper column F "count_it":
    =IF(AND(C2="production", COUNTIF($A$2:A2, A2)=1), 1, 0)       ' production and first occurrence of this id
Deployment count for a service:       =SUMIFS(F:F, B:B, "orders-api")
Deployments per week:                 =that count / (90/7)
Failed deployments:                   =SUMPRODUCT(F2:F400 * (B2:B400="orders-api") * (COUNTIF(Incidents!E:E, A2:A400) > 0))
Change fail rate:                     =failed / count
Recovery median:                      =MEDIAN(IF((Incidents!B:B="orders-api")*(Incidents!E:E<>""), Incidents!D:D - Incidents!C:C)) * 1440
```

Lead time needs one row per (deployment, commit) pair. In a spreadsheet the easiest way is to split the semicolon list into rows first (Data, Text to columns, then unpivot); in Python it is the loop you can read in `reference/dora.py`. This is the honest argument for a script once the data has a join in it.

### 7.5 Cross-check with a different tool

The surest way to catch a rule you misapplied is to compute the same numbers a second way. The author of this lab computed the results with the reference calculator and independently with an in-memory SQLite database, and the two agreed on every number in section 7.1. A sketch of the SQL:

```sql
-- one row per production deployment, duplicates removed
CREATE TABLE pd AS
  SELECT DISTINCT deploy_id, service, deployed_at, commits FROM deployments WHERE env = 'production';

-- change fail rate for one service
SELECT 100.0 * SUM(deploy_id IN (SELECT caused_by_deploy FROM incidents)) / COUNT(*)
FROM pd WHERE service = 'orders-api';
```

## 8. Hands-on lab

**Lab C10-LAB09: Calculate Brewbase's DORA metrics** (local, Free). The provided files are in `files/data/`: `commits.csv`, `pull_requests.csv`, `deployments.csv`, `incidents.csv`, plus `window.json`. For each of the three services, calculate the five metrics, produce the weekly change fail rate trend, and write a one-page interpretation for the team that names the service whose instability is rising. Use the rules from section 4.4. The lab folder contains `setup.sh`, `check.sh` (compares your `results.json` with the answer key within tolerance and checks your write-up), `solution.sh` and `cleanup.sh`. Full instructions are in the lab README. Estimated time: 75 minutes. In the browser, the DRILL-DORA drill lets you practise the same calculation on a smaller dataset.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Deployment frequency is nearly double what you expected | Staging rows or duplicate ids counted | Filter `env == "production"`, de-duplicate on `deploy_id` |
| Lead time is hours when you expected days | Clock started at pull-request open or merge | Use the commit's authored time, the first commit in the change |
| Lead time is huge for one service | Mean used on skewed data, or old commits included | Use the median; check the longest items individually |
| Change fail rate is 0 percent | Incidents not joined to deployments; the join key does not match (case, whitespace, id format) | Print the incidents with no matching deployment and fix the key |
| Change fail rate above 100 percent | Counting incidents instead of distinct failed deployments, so one deployment with two incidents counts twice | Count distinct deployment ids |
| Recovery time includes the provider outage | Incidents without a deployment cause included | Exclude them from this metric, and report them separately |
| Rework rate equals change fail rate exactly | Every failure was assumed to have a fix deployment | Count only deployments named as a fix, not the failed ones |
| Weekly rates jump between 0 and 50 percent | Tiny weekly denominators | Use four-week blocks and show counts |
| The values are close but not within tolerance | Different time window, or the median of two middle values not averaged | Use the whole 90 days; average the two middle values for an even count |

## 10. Best practices

- Write down the rules before computing and keep them next to the numbers.
- Report each metric with its counts and its time window.
- Use medians, and add the 90th percentile when the tail matters to customers.
- Look at trends over four or more weeks, per team, against the team's own past.
- Read ten raw records every quarter and compare them with the dashboard.
- Make linking incidents to deployments part of the incident process, not a later reporting chore.
- Keep metrics out of individual performance reviews.
- Treat a metrics result as a question: what changed, and what will we try?

## 11. Knowledge check

1. **Multiple choice.** Which of these is NOT one of the five DORA software delivery metrics? (a) Deployment frequency (b) Change lead time (c) Code coverage percentage (d) Rework rate
2. **Calculation.** A service had 8 production deployments in 2 weeks. Two of them each caused an incident; the incidents lasted 45 and 135 minutes, and one of them was fixed by an unplanned hotfix deployment (the other by turning a flag off). Give deployment frequency, change fail rate, failed deployment recovery time and rework rate. (Treat the hotfix as one of the 8.)
3. **Scenario.** A team's dashboard shows deployment frequency up 40 percent, lead time down, and change fail rate up from 5 percent to 15 percent over the same quarter. The manager says "we are faster, so we are improving". What would you say, and what would you look at next?
4. **Conceptual.** Why was "time to restore service" (MTTR) renamed to failed deployment recovery time, and what incidents are excluded from the metric as a result?
5. **Scenario.** A director proposes giving each team's lead a bonus for reaching a target of "elite" deployment frequency. Using Goodhart's law, predict two ways the metric will be distorted and give three safeguards you would propose instead.
6. **Calculation.** Five commits in one deployment have lead times of 4, 6, 7, 9 and 60 hours. Report the median and the mean, and say which you would show a team and why.
7. **Practical.** The change lead time of a service is much shorter on the dashboard than on your own calculation, and the dashboard author says "we measure from when the pull request is merged". Which part of delivery does that hide, and which DORA capability would you suspect is weak if the difference is large?
8. **Conceptual.** A team has 8 deployments this month and 1 failed. Their change fail rate is 12.5 percent; last month it was 0. Should you tell them their stability is getting worse? Explain.

Answers are in `exercises/L09_answers.md`.

## 12. Practical assignment

**Assignment: a measurement note for inventory-api.** Using your C10-LAB09 results and the dataset, write a one-page note for the inventory-api team (a "metrics published to the team, not about the team" note) that contains:

1. The five metrics with their counts, and the 90th percentile of change lead time (nearest-rank method) for each of the three services.
2. The inventory-api change fail rate in three blocks (weeks 0-3, 4-7, 8-12) with counts.
3. One hypothesis about what changed around week 4 (state clearly that it is a hypothesis), and one DORA capability from section 4.7 to work on first, with a small experiment to test it.
4. A "how we will use these numbers" paragraph with at least four safeguards from section 4.6.

**Acceptance criteria:** the 90th percentiles are within 5 percent of the answer in the solution file; the three block rates match the dataset exactly; the note compares inventory-api with its own past, not with another team; no individual is named or blamed; it states the data-quality issue (duplicate deployment rows) and how it was handled. Hints are in `exercises/L09_hints.md` and a worked solution in `exercises/L09_solution.md`.

## 13. Lesson summary

- DORA's software delivery model has five metrics: deployment frequency, change lead time and failed deployment recovery time (throughput), and change fail rate and rework rate (instability). Read them together.
- The model has evolved: time to restore was renamed to failed deployment recovery time, rework rate was added, and more recent reporting moves from fixed tiers toward profiles. Check the current report on dora.dev.
- Each metric is computed from joined data: commits to deployments, deployments to incidents. Production only, de-duplicated, UTC, medians, with counts.
- Cleaning rules change results substantially: counting every row nearly doubled deployment frequency in the lab dataset.
- Small samples and short windows are noisy; read trends over longer blocks and show the counts.
- Goodhart's law applies to every metric. Use the numbers as a question for the team, never as a target or a league table.
- Capabilities give you a hypothesis about what to improve; a small experiment tests it.

## 14. Further learning

All optional.

- **DORA capabilities and metrics** (DORA, Google Cloud): the current definitions and the capability catalogue; read the metrics guide to compare with this lesson. https://dora.dev/capabilities/
- **DORA research programme and annual reports** (DORA, Google Cloud): the reports themselves; check how the latest one describes performance groups. https://dora.dev/research/
- **Continuous Delivery** (Jez Humble): free summary site, useful background for lead time and deployment practices. https://continuousdelivery.com/

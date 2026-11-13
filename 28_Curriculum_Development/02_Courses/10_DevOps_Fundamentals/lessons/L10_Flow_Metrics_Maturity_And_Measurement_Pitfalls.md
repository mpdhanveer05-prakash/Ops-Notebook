---
id: C10-L10
course: C10
module: C10-M4
title: Flow metrics, maturity and measurement pitfalls
level: intermediate
type: mixed
estimated_minutes: 120
prerequisites: [C10-L09]
environment: local
cost: "Free"
tools: ["Python 3.12 or newer (standard library only) or a spreadsheet application", "A text editor", "The lab dataset and the dashboard job source (provided)"]
diagrams: []
labs: [C10-LAB10]
browser: {runtime: drill, mode: full, engine: DRILL-DORA}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Flow metrics, maturity and measurement pitfalls

## 1. Lesson introduction

The checkout team's dashboard looks wonderful. It shows more than twenty deployments a day, a median lead time of 2.3 hours and a change fail rate of 0.16 percent. By any published description of high-performing delivery, this team is exceptional. The leadership team has noticed, and a slide with the three numbers has gone into the quarterly report.

Meanwhile the support inbox is filling up. Customers report wrong totals at checkout, and the same people are being called out in the evenings to fix them. Developers say a typical change takes more than a week to reach customers. Everyone is sincere. The numbers and the experience cannot both be right.

This lesson is about how that happens and how to catch it. You will study measures that look at the flow of work through a team (not only at deployments), see why maturity models and "levels" mislead, and learn the usual implementation bugs: counting the wrong events as deployments, starting the clock at the wrong moment, and failing to link failures back to the changes that caused them. Then you will design a measurement plan small enough to survive contact with a real team.

The central idea: **a metric is a claim about reality, and claims need evidence.** Before you trust a number, ask what exactly is counted, where the clock starts and stops, and what happens to the cases that do not fit the definition.

**The problem this lesson solves:** a team can have a confident-looking dashboard that measures the wrong thing; you need to recompute the numbers from raw data and design measurement that drives decisions, not slides.

## 2. Prerequisites

- [C10-L09](L09_DORA_Metrics_From_Raw_Data.md): the five DORA metrics, their definitions and cleaning rules (production only, one row per deployment, median), and Goodhart's law.
- C10-L04: flow, small batches, WIP limits and Little's law, intuitively.
- Ability to read a CSV file and run a short provided script; no programming is required to solve the lab if you use a spreadsheet.

**Self-check:**
1. Write the rule that decides whether a row in a deployment export counts towards deployment frequency.
2. Little's law relates three quantities in a stable system. Which three?
3. Why should a change fail rate always be shown with its counts?

## 3. Learning objectives

After this lesson you will be able to:

1. **Calculate** flow metrics (flow time, work in progress, throughput and flow efficiency) from a work-item export.
2. **Critique** maturity models and **compare** them with capability-based assessment using the DORA capabilities catalogue.
3. **Diagnose** a flawed metrics implementation from its data and its definitions, and **correct** it.
4. **Design** a lightweight measurement plan for a team that avoids vanity metrics and publishes metrics to teams, not about teams.

## 4. Conceptual explanation

### 4.1 Flow metrics: measuring the work, not the deployments

DORA's five metrics are about the delivery pipeline: commits, deployments, incidents. They say nothing about what happens before a commit exists, when a work item sits in a backlog, waits for a decision, or is blocked. For that you need measures of **flow**: how work items move from "started" to "done". A small set is enough. The definitions below are the ones used in this lesson. The names echo the Flow Framework popularised by Mik Kersten (flow velocity, flow time, flow efficiency, flow load), but there are other published variants, so always write down your own definitions.

| Metric | Definition (this lesson) | Unit | Question it answers |
|---|---|---|---|
| **Flow time** | Done time minus started time of a work item, summarised by the median | days | How long does a typical item take once we begin? |
| **Work in progress (WIP)** | Number of items started but not done, sampled each day and averaged | items | How much have we started and not finished? |
| **Throughput** (flow velocity) | Items completed per week | items per week | How much do we finish? |
| **Flow efficiency** | Active (touch) time divided by flow time, as a percentage | percent | How much of the elapsed time is work, and how much is waiting? |

Two clarifications. **Started** means the moment someone begins working on the item, not the moment it was created in the backlog; time spent in a backlog is waiting before the work starts and measures prioritisation, not the team's flow. (If you want the whole customer-facing delay, measure from the request instead and call it **lead time**, as in C10-L02.) **Active time** is time someone is actually working on the item. Some tools record it (time tracking, or "in progress" columns that are not "waiting"); otherwise teams estimate it by sampling.

**Little's law**, which you met intuitively in C10-L04, links three of these in a stable system:

> average WIP = throughput × average flow time

Throughput is a rate, so measure the flow time in the same unit: with throughput in items per week, flow time in weeks. It is not a theory; it is arithmetic about queues. It tells you that, for a given throughput, you cannot reduce flow time without reducing the amount of work in progress. Limiting WIP is therefore the most direct lever on flow time, which is why Kanban boards have WIP limits.

**Flow efficiency** is usually shockingly low when first measured. Teams that measure it for the first time are usually surprised by how low it is, because waiting is invisible until someone counts it. In this lesson's dataset it is 26 percent, and that means three quarters of the elapsed time the item is waiting: for review, for a decision, for a test environment, for another team. This is why flow efficiency is more useful than the throughput of any one stage: it points at the waiting between stages.

### 4.2 Metrics, vanity and decisions

A **vanity metric** is a number that looks good and makes you feel good but cannot change what you do next. A **decision metric** is one where each plausible value suggests a different action. Compare:

| Vanity metric | Why it does not drive a decision | Decision metric to use instead |
|---|---|---|
| Number of deployments per day (any events) | Counts activity; cannot say whether customers got value or pain | Production deployments per week, shown with change fail rate |
| Lines of code or commits | Rewards volume | Change lead time and flow efficiency |
| Number of tools adopted, pipelines created | Counts inputs | Share of changes flowing through the pipeline and their lead time |
| Test count or coverage percentage alone | Easily raised without testing anything useful | Failed deployments by cause: which failures would a test have caught? |
| Tickets closed per developer | Individual output, easy to game, harms collaboration | Team throughput trend and flow time |
| "Availability 100%" averaged over a year | Hides when and for whom it failed | Recovery time, and incidents that customers noticed |

A quick test: look at a metric and ask "if this number doubled tomorrow, what would we do differently?" If the honest answer is "nothing" or "celebrate", it is likely vanity.

### 4.3 Maturity models and capability assessment

A **maturity model** describes organisations as moving through numbered levels, for example from "Level 1: ad hoc" to "Level 5: optimised". Many consultancies sell them, and they are popular because they produce a single number and a roadmap. They have real uses (a shared vocabulary, a conversation starter) and real problems:

1. **Levels suggest a linear path that real organisations do not follow.** A team can have excellent automated testing and awful release processes at the same time. A level number averages that into something nobody recognises.
2. **They become targets.** "We must reach Level 4 by Q3" is Goodhart's law (C10-L09) at organisation scale. Teams collect the artefacts the level asks for, such as a pipeline diagram or a runbook, without the behaviour the level was meant to describe.
3. **They can be context-blind.** The level a regulated payments team "should" reach is not the same as for an internal tool with three users.
4. **They tell you where you are on someone else's ladder, not what to do on Monday.**

DORA's research takes a different approach: **capability-based assessment**. The DORA capabilities catalogue lists practices (technical, process, cultural and measurement) such as version control, continuous integration, trunk-based development, test automation, deployment automation, working in small batches, streamlined change approval, monitoring and observability, and a generative organisational culture. For each capability the research has linked improving it to better delivery outcomes, so a team can ask: *which capability is the weakest link for the outcome we want to improve?* The advice is not "reach level 3" but "your lead time is long and your review queue is long; try small batches and see".

| | Maturity model | Capability assessment |
|---|---|---|
| Shape | One ladder, numbered levels | Many independent capabilities |
| Output | A level (a label) | A profile and a hypothesis about what to improve |
| Risk | Chasing the level | Choosing too many things at once |
| Best use | Introducing vocabulary, conversation | Choosing the next experiment, with metrics as the check |

Neither replaces measuring outcomes. Capabilities are the things you do; the metrics from C10-L09 and the flow metrics above are how you find out whether doing them helped.

You will also meet frameworks for **developer experience and productivity**, such as **SPACE**, which describes productivity along several dimensions (satisfaction and well-being, performance, activity, communication and collaboration, and efficiency and flow) and argues that no single metric captures it. C23 owns this topic; the relevant lesson here is that it too advises combining several kinds of measure, including surveys of how people experience their work.

### 4.4 Common implementation bugs, and how to find them

Most flawed dashboards are not lying on purpose. They are the product of an early, quick implementation that nobody audited. Three bugs appear again and again, and the lab plants all three.

**Bug 1: counting the wrong events as deployments.** A dashboard author writes "a deployment is any event that changes what is running". In a container platform, many events do exactly that without anyone releasing anything: a pod restarts after a crash, the autoscaler adds a pod, a node drains and pods are rescheduled. The count of "deployments" then measures how unstable and how large the platform is, not how often the team ships. The symptom is a deployment count that is absurdly high, or that rises when the system is *less* healthy. The check: group the events by type and look at the biggest group, then read the event type that is meant to mean "a new version was released" (a pipeline run to production).

**Bug 2: starting the lead-time clock at the wrong place.** DORA's change lead time starts at the commit (strictly, "committed to version control") and ends at production. A dashboard that starts at pull-request merge, or at the moment the pipeline began, cuts out the part of the delay that is usually largest: the time a change spends on a branch, waiting for review, waiting for approval. The symptom is a lead time of a couple of hours when developers say changes take days. The check: pick five changes, follow each from first commit to production by hand, and compare with the dashboard.

**Bug 3: failures that are not linked to the changes that caused them.** Change fail rate needs the join between deployments and incidents (C10-L09 section 4.3). If the incident tool has a "caused by" field that people rarely fill in, most failures simply vanish from the numerator, and the rate drifts toward zero as the team gets *busier*. The symptom is a tiny change fail rate alongside customer complaints, incident tickets and hotfix pull requests. The check: look for evidence of failure that is not in the field: hotfix deployments, rollbacks, deployments followed within hours by an incident. In the lab, every hotfix deployment names its incident in the message, so the failed deployment is the last release before that incident began.

Other bugs worth knowing:

- **Counting per environment or per region** (one release to five regions counted as five deployments).
- **Counting per service when the team ships one change across many services** (or the reverse).
- **Time zones**: mixing local and UTC timestamps, which produces negative or off-by-hours durations.
- **Counting in-flight work as done**, or ignoring items that never finished (survivorship).
- **Changing a definition silently**, so a trend line has a step that is really a rule change.
- **Averages across teams of very different sizes**, where one big team hides five small ones.

A general method for diagnosing a dashboard you did not build:

1. Get the **definition** of each number in writing. If there is none, read the code or query.
2. Get the **raw data** and group it by every categorical column. Anything surprising (an event type you did not expect, an empty field) is a lead.
3. **Recompute one number by hand** from raw rows for a small time range, and compare.
4. Compare with **independent evidence**: support tickets, incident chats, what developers say.
5. Fix one defect at a time and **recompute**, so you know how much each defect moved the result.

### 4.5 System data and surveys together

Metrics from systems tell you what happened. They cannot tell you whether the team trusts the pipeline, whether on-call is humane, or whether a number is being gamed. Good measurement practice, and the DORA research programme's heavy use of practitioner surveys, both point to combining the two. A lightweight version for a team is a short survey, three to six statements, run every quarter or two, using a consistent scale, for example:

- "I can release my change to production without waiting for another team."
- "When something breaks, we focus on improving the system, not on blame."
- "I have the information I need (dashboards, runbooks) to handle incidents in my service."

Report the share agreeing, per statement, and the direction since last time. A rising change fail rate together with falling agreement on the second statement tells a different story from a rising change fail rate with stable agreement. Keep surveys anonymous at team level, and never publish results for groups small enough to identify a person.

### 4.6 Publishing metrics to teams, not about teams

Who sees a metric first changes how it behaves. A metric that arrives as a verdict in a leadership meeting provokes defence; the same metric shown to the team first, with the raw data beside it, provokes curiosity. The rules are short:

1. **The team sees its own numbers first**, with a way to open the underlying records.
2. **Definitions are published** with each chart: what counts, where the clock starts, what is excluded.
3. **Show trends and counts**, not single values or ranks.
4. **No team-versus-team comparisons** of raw numbers; compare each team with itself.
5. **Leadership looks for themes and obstacles**: what slows many teams (approvals, environments, a shared dependency) and what leadership can remove.
6. **Anyone can challenge a number**, and a defect found in a metric is celebrated, not hidden.

### 4.7 Designing a lightweight measurement plan

A measurement plan fits on one page. Its parts:

| Part | Question | Example for the checkout team |
|---|---|---|
| **Goal** | What outcome do we want to change? | Customers should get fixes in days, and fewer checkout failures |
| **Decision metrics** | Which few numbers tell us if we are getting there? (three to five) | Change lead time (median, 90th percentile), change fail rate with counts, failed deployment recovery time, flow time |
| **Definitions** | Exactly what is counted, where the clock starts and stops | Production pipeline deployments only; clock starts at first commit; failures linked via incident id in hotfix messages |
| **Data sources** | Where does each number come from, and who owns the join? | Git host, CI/CD events, incident tool; a weekly job writes a CSV |
| **Cadence and audience** | Who sees it and when? | Team weekly, team retrospective monthly, theme summary to leadership quarterly |
| **Guardrails** | How do we stop it being gamed? | No individual metrics; no ranking; quarterly audit of ten raw records |
| **Experiment link** | Which capability are we trying to improve, and how will we know? | Small batches: median PR size down by a third, flow time down by a day |
| **Review date** | When do we retire or change a metric? | End of next quarter |

Resist the urge to add more metrics. A plan with fifteen measures is a dashboard, and a dashboard is where vanity metrics return.

### Key terms

- **Flow time**: elapsed time from a work item being started to being done.
- **Work in progress (WIP)**: the number of items started and not finished.
- **Throughput**: items finished per unit of time.
- **Flow efficiency**: active time divided by flow time.
- **Little's law**: in a stable system, average WIP equals throughput times average flow time.
- **Vanity metric**: a number that flatters but cannot change a decision.
- **Maturity model**: a numbered ladder of organisational levels.
- **Capability assessment**: finding which practices are the weakest link for a chosen outcome.
- **Metric definition**: the written rule for what is counted and when the clock starts and stops.

## 5. Architecture and working principles

A trustworthy metrics set has the same parts as any data product, plus one social part.

```text
 sources            definitions registry           pipeline                 audit               audience
 --------------     ---------------------------    --------------------     ----------------    ----------------
 Git host           "deployment = pipeline run     extract, clean, join,    quarterly: read     team first,
 CI/CD events   ->   to production, one per     ->  compute, store with  ->  10 raw records  ->  then themes for
 incident tool       deployment id"                 counts and rules         vs dashboard        leadership
 work tracker       (dated, versioned)             applied
```

Principles:

1. **The definition comes first and lives in one place**, dated, with a change log. The dashboard code implements it; it does not define it.
2. **Every stored number carries its counts and the rule version** that produced it.
3. **The pipeline is reproducible**: rerunning it on the same raw data gives the same numbers. That is what lets a challenged number be settled in minutes.
4. **Audits are routine**: someone reads raw records and compares them with what is shown.
5. **The people being measured are in the loop**: they can see, question and correct the data.

For the lab, the dashboard job is a short Python script (`dashboard_calc.py`) with three comments, each a one-line definition. Notice that the three bugs are all visible in those three definitions. In real life the definitions are often not written anywhere, which is why principle 1 matters.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of real companies.

**The deployment counter that loved crashes.** A platform team builds a dashboard from Kubernetes events. After an incident in which a memory leak caused pods to restart every few minutes, the deployment count for that service reaches record highs. Leadership reads it as a team in peak form. A reviewer groups events by reason and finds that most were restarts. The fix is a definition ("a deployment is a pipeline run to production") and a rule that the dashboard author must show the event-type breakdown beside the chart.

**The lead time that stopped at merge.** A team proudly reports a median lead time of three hours. A new engineer, who has to deliver her first change, finds that her pull request waited two days for a review and another day for a release window. Measured from the first commit the median is closer to three days. The team does not feel bad; they feel informed, because now the review queue has a number, and that is where they decide to experiment (smaller pull requests, a daily review slot).

**The levels that nobody believed.** An organisation scores every team from Level 1 to Level 5 on a DevOps maturity model. Teams discover that the quickest route to Level 3 is a set of documents. A year later the average level has risen, the incident rate has not changed, and the model is quietly dropped. The replacement is a short capability review per team: pick the two capabilities that most limit the team's lead time, run an experiment on each and look at the metrics a month later.

## 7. Technical demonstration

All commands run in Bash (Linux, macOS, or Git Bash on Windows) with Python 3.12 or newer, standard library only. On Windows set `PYTHON=python` if `python3` is not found. The data is a fictional 60-day export for the checkout team, starting 2026-09-07. The outputs were produced by running the lab's own scripts.

### 7.1 What the dashboard shows

```bash
cd LAB10_The_Dashboard_Says_Elite_Customers_Say_Otherwise   # the lab folder
bash setup.sh                                                # copies data and the dashboard job to ~/c10-lab10 and runs the job
```

```text
deployments per day : 20.6
median lead time    : 2.3 hours
change fail rate    : 0.16 %
```

The three numbers of the introduction. Now we take each one apart, starting from the raw rows.

### 7.2 Bug 1: what are the "deployments"?

```bash
cut -d, -f3 ~/c10-lab10/data/deploy_events.csv | sort | uniq -c | sort -rn
```

```text
    575 pod_restart
    301 oom_kill_restart
    276 autoscale_new_pod
     84 pipeline_deploy
      1 type
```

(The last line is the CSV header.) The file has 1,236 events, but only 84 are pipeline deployments. `dashboard_calc.py` divided all 1,236 by 60 days to get 20.6 a day. The correct figure is 84 / (60 / 7) = **9.8 deployments per week**, about 1.4 a day. More than nine out of every ten "deployments" on the dashboard (1,152 of 1,236) were the platform restarting or scaling pods, and the OOM (out-of-memory) kills should have been a warning in their own right.

### 7.3 Bug 2: where does the clock start?

Follow one change, PR-1, by hand:

```bash
grep PR-1, ~/c10-lab10/data/pull_requests.csv
grep ,PR-1, ~/c10-lab10/data/deploy_events.csv
```

```text
PR-1,2026-09-06T14:05:46Z,2026-09-07T11:25:52Z
E00002,2026-09-07T14:02:52Z,pipeline_deploy,PR-1,feat/fix: change 1
```

The columns are `pr, first_commit_at, merged_at`, and the deployment time is 14:02:52 on 7 September. From merge to deployment: 2 hours 37 minutes, which is what the dashboard measures. From first commit to deployment: 23 hours 57 minutes. The median over all 72 pull requests that were deployed is **67.7 hours** (about 2.8 days) from first commit, against 2.3 hours from merge. The dashboard's clock starts after the waiting.

### 7.4 Bug 3: failures nobody linked

```bash
grep INC-003 ~/c10-lab10/data/incidents.csv ~/c10-lab10/data/deploy_events.csv
```

```text
incidents.csv:INC-003,2026-10-09T11:16:52Z,2026-10-09T16:29:52Z,,customer reports
deploy_events.csv:E00046,2026-10-09T16:24:52Z,pipeline_deploy,,hotfix: restore checkout totals (INC-003)
```

The incident has an empty `caused_by_pr` field, so the dashboard ignores it. But a hotfix deployment names it, and the last pipeline deployment before the incident started was `E00045` at 10:50:52 (PR-43), about 26 minutes before the incident began. That is the failed deployment. Of 12 incidents, only INC-001 and INC-002 had the field filled in; the hotfix messages link the other ten. The correct change fail rate is 12 failed deployments out of 84, **14.3 percent**, not 2 out of 1,236. The median time to recover for those 12 incidents is **228 minutes** (3.8 hours).

### 7.5 Recomputing everything, and the flow metrics

```bash
bash solution.sh                      # reference corrections; learners write their own first
cat ~/c10-lab10/out/corrected.json
```

```text
{
  "deploys_per_week": 9.8,
  "lead_time_median_hours": 67.7,
  "change_fail_rate_pct": 14.3,
  "recovery_time_median_min": 228,
  "linked_incidents": 12,
  "flow_time_median_days": 9.8,
  "flow_wip_avg": 7.6,
  "throughput_per_week": 5.5,
  "flow_efficiency_pct": 26.2
}
```

The last four values come from `work_items.csv` (48 work items with created, started and done times and active hours): the median item takes 9.8 days from start to done, there are on average 7.6 items in progress, 5.5 items finish per week, and 26.2 percent of elapsed time is active work. Check Little's law: the mean flow time is 9.9 days, which is 1.41 weeks, and 5.5 items a week × 1.41 weeks = 7.8 items, close to the measured WIP of 7.6. If the team wants shorter flow time, the arithmetic says to start less at once.

Together the corrected picture matches the customers: about ten releases a week, one in seven needs a hotfix, recovery takes most of an afternoon, work takes ten days with three quarters of it spent waiting. That is far from the dashboard's "elite" story.

## 8. Hands-on lab

**Lab C10-LAB10: The dashboard says elite, customers say otherwise** (local, Free, starts from a broken environment). Start from the symptom: the dashboard numbers above. Using the raw data and the dashboard source, find three planted measurement defects (pod restarts counted as deployments, lead time measured from merge, hotfixes not linked to incidents), recompute correct metrics into `out/corrected.json` (including the four flow metrics), and write `findings.md` describing each defect, its evidence and the corrected number. `check.sh` fails after `setup.sh` because the file starts with the dashboard's wrong values, and passes when your numbers are within tolerance and your findings mention all three defects. Estimated time: 60 minutes. In the browser, the DRILL-DORA drill lets you practise spotting measurement mistakes on a smaller dashboard.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Dashboard deployment count far above what the team does | Non-release events (restarts, scaling) counted | Count only the event that means "released to production" |
| Lead time of hours when people say days | Clock starts at merge or pipeline start | Start at the first commit of the change |
| Change fail rate near zero while customers complain | Incidents not linked to deployments | Use all evidence (hotfixes, rollbacks, timing) to link; fix the process so links are recorded |
| Linked incidents blamed on the wrong deployment | Used the first deployment of the day, not the last before the incident | Take the last production deployment before the incident started |
| Flow time too short | Used created time instead of started time, or dropped unfinished items | Define "started"; report unfinished items separately |
| Flow efficiency above 100 percent | Active hours summed across people on one item | Count elapsed active time, or define it per person consistently |
| WIP and Little's law disagree strongly | WIP sampled at inconsistent times, or the system is not stable over the window | Sample at the same time daily; use a longer window |
| A maturity score rises while outcomes do not | The level measures artefacts, not behaviour | Switch to capability assessment and outcome metrics |
| Survey results used to rank managers | Metrics about teams, not to teams | Report to the team; aggregate for themes only |

## 10. Best practices

- Write the definition of every metric on the page where it is shown.
- Group raw data by every categorical field before trusting a count.
- Recompute one number by hand from raw rows whenever a dashboard is built or changed.
- Limit a team's decision metrics to three to five and pair every speed metric with a stability metric.
- Combine system data with a short survey.
- Prefer capability-based assessment to maturity levels for choosing what to improve.
- Publish to the team first, compare a team with itself, and keep individuals out of it.
- Treat a found defect as a success of the measurement process.

## 11. Knowledge check

1. **Calculation.** A team's board shows 6 items in progress on average and 3 items finished per week. Using Little's law, what is the average flow time? What happens to flow time if they hold throughput at 3 per week and cut WIP to 3?
2. **Calculation.** An item was started on Monday 09:00 and finished on Friday 17:00 of the same week (the elapsed time is 4 days and 8 hours = 104 hours). The people working on it recorded 26 hours of active work. What are its flow time (in hours) and flow efficiency?
3. **Multiple choice.** Which of these is the best description of a vanity metric? (a) A metric that is expensive to collect (b) A metric that cannot change what the team does next (c) A metric with a low value (d) A metric shown only to executives
4. **Scenario.** A Kubernetes dashboard shows 400 "deployments" this week for a team that merged 12 pull requests. Give the most likely explanation and the two checks you would run on the raw events.
5. **Scenario.** The change fail rate on a dashboard is 1 percent, but the team's chat shows six hotfixes in the last month for 60 deployments. What is the most probable defect and what would the corrected rate be if each hotfix repaired a different failed deployment?
6. **Conceptual.** Give two reasons why a maturity model level is a poor way to decide what a team should do next, and what the capability-based alternative offers.
7. **Conceptual.** Why is "lead time measured from merge" not the DORA definition, and what delay does it hide?
8. **Practical.** Design a one-page measurement plan for a four-person team that owns the Brewbase menu service, listing a goal, four decision metrics with their definitions, guardrails and a review date.

Answers are in `exercises/L10_answers.md`.

## 12. Practical assignment

**Assignment: audit one more dashboard.** Your colleague on the inventory team sends you a screenshot of their dashboard, which says "Deployments: 38 per day; Lead time: 45 minutes; Change fail rate: 0.3 percent; Flow efficiency: 94 percent". You have no raw data, only the definitions:

- Deployment: any event in the Kubernetes event stream with reason `Created` or `Started`.
- Lead time: pipeline start to the "deployed" event.
- Change fail rate: incidents with `caused_by` set, divided by deployments.
- Flow efficiency: hours between "in progress" and "done" on the board, divided by hours between "in progress" and "done" (the author added "on weekdays only" to the denominator).

Write a one-page review that (1) lists every defect you can find from the definitions alone, (2) for each says what evidence you would ask for in the raw data, (3) gives the corrected definition, and (4) proposes a measurement plan of at most four decision metrics, with guardrails.

**Acceptance criteria:** at least four distinct defects, including events counted as deployments, the lead-time clock, the missing incident join, and the flow efficiency calculation; each defect has a named evidence request and a corrected definition; the plan pairs speed and stability; no person is blamed. Hints in `exercises/L10_hints.md`, solution in `exercises/L10_solution.md`.

## 13. Lesson summary

- Flow metrics (flow time, WIP, throughput, flow efficiency) measure the work item's journey; DORA's five measure the pipeline. Little's law ties WIP, throughput and flow time together.
- Flow efficiency is usually low; the waiting between steps is where most time goes.
- Vanity metrics flatter; decision metrics change what you do next. Ask what you would do if the number doubled.
- Maturity models give a label and a ladder; capability assessment gives a profile and a hypothesis to test.
- Common implementation bugs: counting restarts as deployments, starting the lead-time clock at merge, unlinked incidents. Find them by reading definitions, grouping raw data, recomputing by hand and comparing with independent evidence.
- Combine system data with surveys, publish to teams, compare teams with themselves, and keep the plan to a page.

## 14. Further learning

All optional.

- **DORA capabilities and metrics** (DORA, Google Cloud): the capabilities catalogue used for capability-based assessment. https://dora.dev/capabilities/
- **DORA research programme and annual reports** (DORA, Google Cloud): how DORA combines surveys with delivery data. https://dora.dev/research/
- **The Phoenix Project** (Gene Kim, Kevin Behr, George Spafford; IT Revolution): a novel about flow, work in progress and waiting, a readable complement to the flow metrics section. https://itrevolution.com/product/the-phoenix-project/

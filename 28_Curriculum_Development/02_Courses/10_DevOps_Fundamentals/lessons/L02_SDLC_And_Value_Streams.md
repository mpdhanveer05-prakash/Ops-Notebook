---
id: C10-L02
course: C10
module: C10-M1
title: SDLC and value streams
level: beginner
type: mixed
estimated_minutes: 120
prerequisites: [C10-L01]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Bash (Linux, macOS, WSL2 or Git Bash on Windows)", "Python 3.12 or newer", "A spreadsheet or pencil and paper (optional)"]
diagrams: [C10-D02]
labs: [C10-LAB02]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# SDLC and value streams

## 1. Lesson introduction

In the last lesson the Brewbase feature "same as last time" took about five weeks to reach customers, even though the developer finished it in a few days. A manager asks the obvious question: "Where did the five weeks go?" Without data, everyone answers differently. Development says operations is slow, operations says testing is late, the test team says the requirements changed. Each is describing the part of the process they can see.

A **value stream** gives the whole team one picture. It follows a single piece of work from the moment someone asks for it to the moment a customer can use it, and it records, for every step, how long people actually worked on it and how long it waited. Once those two numbers sit side by side, arguments tend to turn into arithmetic, and the biggest delay is usually not where anyone expected.

In this lesson you will refresh the software development lifecycle (SDLC) models from the foundations course and then change viewpoint: from *phases of a project* to *the flow of one change*. You will learn to measure lead time, process time and wait time, compute flow efficiency and the percent complete and accurate, find the **constraint**, and use Little's law and a simple queueing result to predict what a change to the process will do. You will also see why automating the wrong step does not help.

**The problem this lesson solves:** teams often work hard to speed up a step that is not the real delay. Measuring the whole value stream shows where the time goes, so you spend effort where it changes the customer's wait.

## 2. Prerequisites

- [C10-L01](L01_The_Delivery_Problem_DevOps_Answers.md): hand-offs, batch size, lead time and cost of delay.
- Reading a table of timestamps and doing simple arithmetic with hours and percentages.
- Optional: Bash and Python 3.12 or newer for the demonstration and the lab. You can do the lab with a spreadsheet if you prefer, but the checker needs Python.

**Self-check:**

1. What is the difference between waterfall and Agile in one sentence each? (Waterfall completes each phase fully before starting the next; Agile delivers working software in short iterations and adapts to feedback.)
2. What is lead time? (The elapsed time from a request until the customer has the result.)
3. If a task takes 2 hours of work but sits in a queue for 10 hours before it is started, how long is the elapsed time? (12 hours.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Map the SDLC phases onto a value stream from customer request to running software.
2. Measure lead time, process time and wait time for each step of a value stream.
3. Calculate flow efficiency and percent complete and accurate, and identify the main constraint.
4. Propose two changes to a value stream and predict their effect on lead time.

## 4. Conceptual explanation

### 4.1 Refresher: SDLC models

The **software development lifecycle** is the set of activities needed to create and run software: understanding what is needed (requirements), deciding how to build it (design), building it, testing it, releasing it and keeping it running (operations and maintenance). C01 introduced three ways of organising these activities.

- **Waterfall** performs each phase completely, in order, for the whole project. It suits work with stable, well-understood requirements. Its weakness is that feedback from real users arrives at the very end.
- **Iterative** development repeats the cycle in rounds, each producing a more complete product.
- **Agile** methods (Scrum and Kanban are common examples) deliver small working increments frequently and adapt to feedback.

These models answer the question "how do we organise the *project*?" A value stream answers a different question: "what actually happens to *one item* of work, and how long does each step take?" Both views are useful. A team can say "we run two-week sprints" and, in the same breath, have a value stream in which a finished item waits four weeks for a release. The sprint describes the *development* rhythm. The value stream describes the *customer's* wait.

### 4.2 What is a value stream

A **value stream** is the sequence of steps, with their people, systems and waiting, that turns a request into something of value in a customer's hands. In software, a useful definition is:

> from the moment a request is accepted into the backlog (or a defect is reported) until the change is running in production and available to its users.

Two choices must be stated whenever you map one, because they change the numbers:

- **Where the clock starts.** "Accepted" is a common start. Some teams start earlier, at the first idea, which includes the time a request waits for prioritisation.
- **Where the clock stops.** "Merged" is too early and "running in production" is better. "Customers have used it" is best when you can measure it.

The SDLC phases appear as steps in the stream: refine the request (requirements), implement (design and build), review and test, approve, release and verify (operations). The stream also contains steps the models do not mention, such as "waiting for the release window". Those hidden steps are often the longest.

### 4.3 Lead time, process time and wait time

Every step in a value stream has two kinds of time.

- **Process time** (also called touch time or hands-on time) is the time someone is actually working on the item: writing code, reading a review, running a deployment command.
- **Wait time** (also called queue time or delay) is the time the item sits untouched between steps: in a backlog, in a review queue, waiting for a meeting, waiting for a release window.

**Lead time** is the total elapsed time through the stream, and it always equals process time plus wait time:

```text
lead time = process time + wait time
```

Care with terms. Different books use *lead time* and *cycle time* differently. In this course **lead time** is from the request (or a defined start) to production, as the customer experiences it, and **cycle time** is the time from when work actually *starts* on an item until it is done. When you read another source, check which definition it uses before comparing numbers.

Also state whether you measure in **elapsed (calendar) hours** or **working hours**. A one-hour step that finishes on Friday at 17:00 and whose successor starts on Monday at 09:00 has 64 elapsed hours of waiting but only 1 working hour. Customers experience elapsed time, so elapsed time is the usual choice, but mixing the two within one map gives nonsense.

### 4.4 Flow efficiency and percent complete and accurate

**Flow efficiency** is the share of lead time during which work is actually being done:

```text
flow efficiency = process time / lead time x 100%
```

If an item takes 6.25 hours of work and its lead time is 178 hours, flow efficiency is 3.5 percent: for 96.5 percent of the time nothing is happening to it. Teams who measure this for the first time are often surprised by how low it is. Do not compare your figure with a "good" number from a book; use it to compare your own stream before and after a change, and to see where the waiting is.

**Percent complete and accurate (%C/A)** measures *quality at hand-off*. For a given step, it is the percentage of the work arriving from the previous step that the next step can use *without having to go back and ask for more information or correct something*. If a developer receives requests that are complete and clear 90 percent of the time, %C/A for that step is 90 percent. The other 10 percent come back for clarification, which adds both waiting and rework.

Because defects compound along the stream, the **rolled %C/A** is the product of all the individual percentages: it is the share of items that travel the whole stream without any hand-back. For four steps at 100, 90, 95 and 80 percent it is `1.00 x 0.90 x 0.95 x 0.80 = 0.684`, or 68.4 percent. Even decent individual figures multiply into a stream where roughly one item in three goes back at least once.

### 4.5 Constraints, in one page

In the 1980s the physicist and management writer Eliyahu Goldratt popularised the **theory of constraints** (in his business novel *The Goal*). Its central claim is simple. In any system with a goal, at any time **one step limits how much the whole system can produce**. That step is the **constraint** (or bottleneck). Improving any step that is *not* the constraint does not increase the output of the system; it only piles up more work in front of the constraint.

Goldratt described five focusing steps:

1. **Identify** the constraint.
2. **Exploit** it: make sure it never idles and works only on things that matter.
3. **Subordinate** everything else to it: other steps should serve the constraint's pace and not overload it.
4. **Elevate** it: if it is still the limit, invest to raise its capacity.
5. **Repeat**: the constraint will move to another step; find it again.

In a value stream, the constraint usually shows up as a **long queue** in front of a step: items pile up because that step cannot keep pace. A practical way to find it from data is to look for the step with the longest wait in front of it, then check whether that step is genuinely short of capacity (a weekly approval meeting, a single person, a shared test environment) rather than just a slow one-off event.

### 4.6 Queues and Little's law, intuitively

**Little's law** is a statement about any stable system with a queue:

```text
average WIP = throughput x average lead time        (L = lambda x W)
```

**WIP** (work in progress) is the number of items started but not finished. **Throughput** is how many items finish per unit of time. For a team with 30 items in progress that finishes 5 per week, the average lead time is `30 / 5 = 6 weeks`. If the team halves its WIP to 15 and still finishes 5 a week, the average lead time becomes `15 / 5 = 3 weeks`. Nothing about how fast anyone works changed; the items simply spend less time waiting behind each other. This is the maths behind "stop starting, start finishing" and lesson C10-L04 uses it for WIP limits. The law holds on average over a period in which the system is stable (or starts and ends empty), and it does not depend on the order in which items are handled.

A second intuition concerns **utilisation**, the fraction of the time a worker or team is busy. When work arrives at random and takes a random time, the average wait in the queue grows steeply as utilisation approaches 100 percent. For the simplest textbook model (one server, random arrivals, random service times), the average queue wait is the service time multiplied by `utilisation / (1 - utilisation)`:

| Utilisation | Average wait, in multiples of one job's service time |
|---|---|
| 50% | 1.0 |
| 70% | 2.3 |
| 80% | 4.0 |
| 90% | 9.0 |
| 95% | 19.0 |

The model is an idealisation: real teams are not exactly random and not exactly one server. But the lesson is robust: **a step run at near-full utilisation will have a long queue**, so "keep everyone 100 percent busy" and "deliver quickly" are in direct conflict. Slack is not waste; it is what lets urgent work move through.

### 4.7 Value stream mapping notation

Lean practitioners draw a **value stream map** using a small set of symbols. Our text-friendly version has these elements:

- **A process box per step** with the step name, the team, the process time (P), and the %C/A.
- **A queue symbol between steps** (a triangle in classical maps) with the wait time.
- **Arrows** showing the direction of work. In a push system, each team passes work on when it finishes. In a pull system, the next step asks for work when it has capacity.
- **A timeline ladder** at the bottom listing wait and process time alternately, with the totals: lead time, process time and flow efficiency.
- **Optional markers** for the constraint and for rework loops.

A map must be built from **observed** data: timestamps from tickets, pipeline logs and approval records, backed by short interviews. A map drawn from memory in a meeting tends to leave out the waits.

### 4.8 Where automation helps, and where it only speeds up waste

Because DevOps stresses automation, it is tempting to automate the step that is easiest or most visible. The value stream tells you whether that is wise.

- If a step takes 1 hour of process time and the item waits 120 hours in front of it, automating the hour saves at most one hour of a 532-hour stream (the lab shows these numbers). The 120-hour wait is the target.
- If a step should not exist at all (an approval that never rejects anything, a report nobody reads), automating it makes a wasteful step cheaper without making it useful. Ask first whether the step creates value or only manages a risk that a cheaper control could handle.
- Automation of a *manual test phase* often reduces both the wait (tests run immediately) and the process time. Note that this can make **flow efficiency fall** even though lead time improves, because process time shrank too. This is why lead time is the better headline figure and flow efficiency is a diagnostic.
- Automation that raises %C/A (a linter that catches a missing field before review) pays twice: less rework and less waiting.

The rule of thumb: map first, pick the constraint, then decide whether automation is the right tool for that step.

## 5. Architecture and working principles

### 5.1 How to map a value stream

Follow these steps; the lab walks you through them with real-looking data.

1. **Choose one type of work item** and define the start and stop events. For example: "a small feature request, from acceptance into the backlog to running in production".
2. **List the steps in order**, from observation, including the invisible ones (waiting for a window, waiting for a decision).
3. **Collect timestamps**: when each step started and when it finished. Sources: the ticket system's history, pull request events, pipeline run times, approval records, release notes. Interviews fill the gaps.
4. **Estimate process time** for each step: the hands-on effort, from the people who did it or from time records.
5. **Calculate wait time** before each step: its start time minus the previous step's finish time.
6. **Calculate the totals**: lead time (last finish minus first start), process time (sum), wait time (sum), flow efficiency, rolled %C/A.
7. **Mark the constraint** and the largest rework loops.
8. **Propose changes and predict the effect** by editing the numbers on paper before touching the process.

The diagram shows the map for the Brewbase release stream used in the lab, with the middle steps grouped to fit the page.

```mermaid
%% C10-D02 Value stream map with process time and wait time
%% Used in: C10-L02. Alt text: A left-to-right value stream map of the Brewbase release stream with process boxes for each step and queue triangles between them; the totals at the end show 46 hours of process time inside 532 hours of lead time, and the change advisory board step is highlighted as the constraint.
flowchart LR
    A["1 Write request (Product)<br/>P 3 h, %C/A 90"] --> Q1(["wait 70 h"])
    Q1 --> B["2 Prioritise (Product)<br/>P 1 h, %C/A 95"]
    B --> Q2(["wait 48 h"])
    Q2 --> C["3 Build the change (Dev)<br/>P 14 h, %C/A 85"]
    C --> Q3(["wait 20 h"])
    Q3 --> D["4 to 7 Review, merge, QA, fix<br/>P 20 h, wait 144 h in total"]
    D --> Q4(["wait 120 h"])
    Q4 --> E["8 CAB approval (Ops)<br/>P 1 h, %C/A 95"]
    E --> Q5(["wait 48 h"])
    Q5 --> F["9 to 11 Book, deploy, verify (Ops)<br/>P 7 h, wait 36 h in total"]
    F --> G["Customer has the change"]
    G --> T["Totals: lead time 532 h, process time 46 h, flow efficiency 8.6%"]
    classDef constraint fill:#fecaca,stroke:#991b1b,color:#1c1917
    classDef wait fill:#e5e7eb,stroke:#4b5563,color:#1c1917
    class E constraint
    class Q1,Q2,Q3,Q4,Q5 wait
```

*Figure C10-D02. Value stream map of the Brewbase release stream: boxes are process steps, rounded grey shapes are waits, the red box is the constraint.*

How to read it:

1. Read left to right: each box is a step with its team, process time (P) and %C/A. Each rounded grey shape is a queue with the wait before the next step.
2. Steps 4 to 7 (review, merge, regression test, fixes) are grouped; their internal waits add to 144 hours and their process time to 20 hours.
3. The waits are far larger than the boxes. Process time totals 46 hours of a 532-hour lead time, which is a flow efficiency of 8.6 percent.
4. The change advisory board (CAB) approval takes one hour of work but has 120 hours of waiting in front of it, the longest single queue, so it is marked as the constraint for this stream.
5. The numbers are from the fictional dataset in the lab; they illustrate the method and are not benchmarks.

**Alt text:** left-to-right map of eleven steps (grouped into seven boxes) with grey wait shapes between them, totals of 532 hours lead time and 46 hours process time, and the CAB approval box highlighted.

### 5.2 Where the data comes from, and its limits

- **Ticket and pull request history** gives start and end times, but a ticket can sit "in progress" for days with nobody working on it. Treat status time as an upper bound on process time and ask the people.
- **Pipeline logs** give precise times for automated steps.
- **Calendars** reveal waits caused by meetings and release windows.
- **Averages hide spread.** A median lead time of 10 days can contain items that took 2 days and items that took 40. Use medians and percentiles for real data, and look at the slowest items individually; they usually point to a specific cause.
- **Rework is part of the stream.** An item that fails review and returns appears twice. Record the loops.

### 5.3 Comparing two designs with Little's law

Suppose the Brewbase team has 24 changes in progress and finishes 3 a week. Average lead time is `24 / 3 = 8 weeks`. If the team limits itself to 12 in progress and, because nothing is lost in switching, still finishes 3 a week, lead time becomes `12 / 3 = 4 weeks`. If, on the other hand, the limit is too tight, the people who finish early have nothing to do, throughput drops, and the law reminds you that lead time then equals the smaller WIP divided by the lower throughput. The right limit is just above what keeps the constraint busy. Lesson C10-L04 and its lab explore this.

## 6. Real-world engineering examples

All of these are illustrative scenarios, not measurements of real companies.

**Example 1: Brewbase's release stream.** The lab dataset has eleven steps across four teams with 46 hours of process time inside 532 hours of lead time. The biggest queues are the weekly CAB (120 hours), manual regression testing (90 hours) and the weekly prioritisation meeting (70 hours). A common reaction is "let us speed up deployment". Deployment takes four hours; the three queues together are 280 hours. The map shows where effort pays.

**Example 2: the wrong step automated (scenario).** A team spends two months automating its deployment from 4 hours to 10 minutes. Lead time falls by under four hours of a 22-day stream, because deployment was never the constraint. Meanwhile the requirement-clarification step, with a %C/A of 60 percent, keeps sending requests back. Improving the quality of requests (a template and a short joint review) would have cost a week and saved days.

**Example 3: a constraint that moves (scenario).** A QA team is the constraint, with a two-week queue. The company hires two testers and automates part of the regression suite. Two months later the QA queue is short, but a single operations engineer who runs deployments has become the constraint. This is the fifth focusing step ("repeat") in action: success moves the constraint, so you keep measuring.

**Example 4: the public context.** Value stream mapping comes from Lean manufacturing practice, and writers such as Karen Martin and Mike Osterling, and the authors of *The DevOps Handbook*, have adapted it for technology work. We cite it as the method's heritage; we make no claim about any named company's flow efficiency.

## 7. Technical demonstration

Both scripts below use only the Python standard library. Save the first as `vsm_demo.py`. It takes a four-step log (a small bug fix), computes the waits, the lead time, flow efficiency and rolled %C/A.

```python
"""Value stream arithmetic for a small example (C10-L02). Python 3 standard library only."""
import csv
import io
from datetime import datetime

LOG = """step,team,started,finished,hands_on_minutes,pct_complete_accurate
Report triaged,Support,2026-05-04 09:00,2026-05-04 09:30,30,100
Fix written,Dev,2026-05-05 10:00,2026-05-05 14:00,240,90
Code review,Dev,2026-05-06 09:00,2026-05-06 09:45,45,95
Release to production,Ops,2026-05-11 18:00,2026-05-11 19:00,60,80
"""

def when(text):
    return datetime.strptime(text, "%Y-%m-%d %H:%M")

rows = list(csv.DictReader(io.StringIO(LOG)))
previous_finish = None
total_wait = total_process = 0.0
rolled = 1.0
print(f"{'step':<24}{'wait before (h)':>16}{'process (h)':>13}{'%C/A':>6}")
for r in rows:
    start, finish = when(r["started"]), when(r["finished"])
    wait = 0.0 if previous_finish is None else (start - previous_finish).total_seconds() / 3600
    process = int(r["hands_on_minutes"]) / 60
    total_wait += wait
    total_process += process
    rolled *= int(r["pct_complete_accurate"]) / 100
    previous_finish = finish
    print(f"{r['step']:<24}{wait:>16.1f}{process:>13.2f}{r['pct_complete_accurate']:>6}")

lead = (when(rows[-1]["finished"]) - when(rows[0]["started"])).total_seconds() / 3600
print(f"\nlead time      {lead:.1f} h")
print(f"process time   {total_process:.2f} h")
print(f"wait time      {total_wait:.1f} h  (check: lead - process = {lead - total_process:.2f} h)")
print(f"flow efficiency {100 * total_process / lead:.1f}%")
print(f"rolled %C/A     {100 * rolled:.1f}%")
```

Run it (Linux, macOS, WSL2 or Git Bash; on Windows PowerShell use `py` or `python`):

```bash
python3 vsm_demo.py
```

Expected output:

```text
step                      wait before (h)  process (h)  %C/A
Report triaged                        0.0         0.50   100
Fix written                          24.5         4.00    90
Code review                          19.0         0.75    95
Release to production               128.2         1.00    80

lead time      178.0 h
process time   6.25 h
wait time      171.8 h  (check: lead - process = 171.75 h)
flow efficiency 3.5%
rolled %C/A     68.4%
```

What to notice:

- The fix took four hours of work, yet the whole stream took 178 hours, because the item waited about 128 hours for the release slot. The constraint of this little stream is the release process.
- `lead - process` equals the sum of the waits (171.75 h). The script prints 171.8 because of rounding to one decimal place; a mismatch beyond rounding would mean a bug in your timestamps.
- Only 68.4 percent of items would go through untouched, from the three %C/A figures below 100.

Now the second script, `queue_demo.py`, reproduces the table and the Little's law examples of section 4.6:

```python
"""How waiting grows with utilisation, and Little's law (C10-L02)."""
print(f"{'utilisation':>12} {'average wait in queue, in multiples of one job time':>54}")
for rho in (0.50, 0.70, 0.80, 0.90, 0.95):
    print(f"{rho:>12.0%} {rho / (1 - rho):>54.1f}")

wip, throughput = 30, 5       # items in progress, items finished per week
print(f"\nLittle's law: lead time = WIP / throughput = {wip} / {throughput} = {wip / throughput:.1f} weeks")
print(f"Halve WIP to {wip // 2}: lead time = {wip // 2} / {throughput} = {(wip // 2) / throughput:.1f} weeks (same throughput)")
```

```text
 utilisation    average wait in queue, in multiples of one job time
         50%                                                    1.0
         70%                                                    2.3
         80%                                                    4.0
         90%                                                    9.0
         95%                                                   19.0

Little's law: lead time = WIP / throughput = 30 / 5 = 6.0 weeks
Halve WIP to 15: lead time = 15 / 5 = 3.0 weeks (same throughput)
```

**Common errors.** A `ValueError: time data ... does not match format` means a timestamp does not use `YYYY-MM-DD HH:MM`. A negative wait means a step's start is earlier than the previous step's finish (overlapping work or a typing error); decide whether the steps overlapped and correct the data rather than the formula.

## 8. Hands-on lab

**C10-LAB02: Map the Brewbase release value stream** (tier: local, free, about 60 to 75 minutes). Full instructions: `labs/LAB02_Map_The_Brewbase_Release_Value_Stream/README.md`.

Summary: you receive a timestamp log of how a fictional Brewbase team ships one change today (eleven steps, four teams). You draw the map, compute lead time, process time, wait time, flow efficiency and rolled %C/A, name the constraint with a data-based justification, and predict the lead time under two specified changes. `check.sh` recomputes every figure from the log and accepts yours within 5 percent.

Quick start (Bash):

```bash
cd labs/LAB02_Map_The_Brewbase_Release_Value_Stream
bash setup.sh        # creates ~/c10-lab02 with steps.csv, results.csv and map.md templates
# fill in ~/c10-lab02/results.csv and ~/c10-lab02/map.md
bash check.sh        # PASS/FAIL lines; exits non-zero if anything fails
```

If you get stuck, `bash solution.sh` writes a reference answer; use it after your own attempt, not before. When you are finished, `bash cleanup.sh` removes the working folder.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Lead time is shorter than the sum of the steps | The steps overlap, or start and stop events differ between sources | Decide what counts as the start and stop, and use the same clock for every step |
| Waits come out negative | A step's start is before the previous step's finish | Check the timestamps; if steps truly overlap, model them as parallel branches |
| Flow efficiency looks great (over 50 percent) | Only working time was recorded, or waits were left out | Add the gaps between steps; if nothing waits, check that the stream is really end to end |
| The map blames the slowest step, not the constraint | A long single step is not necessarily limiting the flow rate | Look for the longest queue and ask whether the step is short of capacity |
| Mixing working hours and elapsed hours | Different sources use different clocks | Convert everything to elapsed hours (or everything to working hours) before adding |
| Using averages only | A few slow items are hidden | Show the median, the slowest items and the spread |
| Optimising the process time of a step with a long queue in front | The queue, not the work, is the delay | Reduce the wait first: smaller batches, more frequent slots, WIP limits |
| Treating the lab figures as targets | They are a teaching dataset | Compare your own stream before and after, not with someone else's number |

**Debugging the lab check.** `FAIL lead_time_hours = '...' is not within 5% of the value computed from steps.csv` means your figure is wrong or uses the wrong clock. Recompute it as the finish of step 11 minus the start of step 1 in elapsed hours. A `FAIL ... is empty` means a line in `results.csv` still has no value after the comma. Make sure the file keeps its header and has no spaces inside numbers.

## 10. Best practices

- **Map before you automate.** The data tells you whether a given step is worth improving.
- **Define start and stop events in writing** and keep them fixed when you compare before and after.
- **Use real timestamps** from systems of record, backed by interviews, rather than memories.
- **Report lead time first.** Flow efficiency is a diagnostic; lead time is what the customer feels.
- **Look at the distribution**, not only the average, and read the slowest items one by one.
- **Find the constraint, then improve it,** then measure again, because it moves.
- **Leave some slack** in the busiest steps; do not plan for 100 percent utilisation.
- **Improve quality at hand-offs** (%C/A) as well as speed: rework is hidden waiting.
- **Keep the map visible and updated** where the team works, not in a slide deck.

## 11. Knowledge check

Answers are in `exercises/L02_answers.md`.

1. **(Multiple choice)** A change has 6 hours of hands-on work and a lead time of 120 hours. What is its flow efficiency?
   a) 2%  b) 5%  c) 20%  d) 95%

2. **(Multiple choice)** Which best describes percent complete and accurate (%C/A) for a step?
   a) the share of the step's time spent on useful work  b) the share of incoming work the step can use without going back for corrections or missing information  c) the percentage of tests that pass  d) the percentage of the budget spent

3. **(Conceptual)** Explain the difference between process time and wait time, and why lead time is the sum of the two.

4. **(Calculation)** A four-step stream has %C/A values of 95, 90, 85 and 100 percent. What is the rolled %C/A? What does it mean in plain words?

5. **(Calculation)** A team has 18 items in progress and finishes 6 per week. What is the average lead time, by Little's law? What happens to it if the team halves its WIP and keeps its throughput?

6. **(Scenario)** In a value stream the weekly CAB approval has 120 hours of wait and one hour of work, while deployment has 4 hours of work and 24 hours of wait. A manager proposes automating deployment. Evaluate the proposal using the map.

7. **(Scenario)** A manual regression test step has 90 hours of wait and 12 hours of process time. Automation will cut the wait to 8 hours and the process time to 2 hours. The total lead time is 532 hours and the process time is 46 hours. Compute the new lead time and flow efficiency, and explain why the efficiency moves in the direction it does.

8. **(Conceptual)** State the five focusing steps of the theory of constraints. Why does improving a non-constraint step not increase the output of the system?

9. **(Practical)** In `vsm_demo.py`, change the last step so that it starts at `2026-05-06 12:00` and finishes at `2026-05-06 13:00` (still 60 hands-on minutes). Predict the new lead time and flow efficiency before running it, then check.

## 12. Practical assignment

**Scenario.** The owner of Brewbase wants to know why the "same as last time" feature took five weeks. Complete **C10-LAB02** and add a one-page summary for the owner.

**Requirements.**

1. `results.csv` contains lead time, process time, wait time, flow efficiency, rolled %C/A and the constraint, all within 5 percent of the values computed from `steps.csv`.
2. `map.md` lists the 11 steps with team, process time, wait before and %C/A, and states the constraint with a justification that uses at least two numbers from the data.
3. `results.csv` holds your predicted lead time for each of the two specified changes (A: approval wait cut from 120 hours to 24 hours; B: regression wait cut to 8 hours and regression process time cut to 2 hours) and for both together.
4. `map.md` explains in two or three sentences why change B improves lead time but lowers flow efficiency.
5. The summary for the owner (150 to 250 words, no jargon) says where the time goes, what to change first, and what it will not fix.
6. `bash check.sh` prints PASS for every check.

Acceptance: all `check.sh` checks pass and the owner summary passes a read-through: a non-technical reader can say what to change first and why. Hints: `exercises/L02_hints.md`. Reference solution: `exercises/L02_solution.md`.

## 13. Lesson summary

- A value stream follows one item from request to value in the customer's hands; the SDLC phases appear as steps, along with hidden waits.
- Lead time = process time + wait time. Measure in elapsed hours and state where the clock starts and stops.
- Flow efficiency = process time / lead time. It is a diagnostic and is often low; use it to compare your own stream before and after.
- %C/A measures quality at hand-offs; rolled %C/A is the product of the step values and shows how many items travel the whole stream without going back.
- The constraint is the step that limits the flow of the whole stream. It usually shows as the longest queue. Improving other steps does not raise output; after improving the constraint, find the new one.
- Little's law: average WIP = throughput x lead time. Lowering WIP shortens lead time at the same throughput. Near-full utilisation makes queues grow steeply.
- Map first, then decide where automation helps. Automating a step with a short wait or a step that should not exist achieves little.

**Next:** C10-L03 turns from flow to people: the CALMS model and the Westrum cultures, and how to assess an organisation with evidence.

## 14. Further learning

All optional.

- **Atlassian DevOps Guide** (Atlassian): overviews of the delivery lifecycle and metrics; the content references the vendor's own tools. https://www.atlassian.com/devops
- **Continuous Delivery** (Jez Humble): a free summary of the principles of the deployment pipeline, with pointers to the research. https://continuousdelivery.com/
- **DORA capabilities catalog and metrics** (DORA, Google Cloud): includes capabilities on working in small batches and visibility of the flow of work. https://dora.dev/capabilities/
- **Introduction to DevOps and Site Reliability Engineering, LFS162** (The Linux Foundation): a free course (registration required) with an overview of flow and delivery practices. https://training.linuxfoundation.org/training/introduction-to-devops-and-site-reliability-engineering-lfs162/

---
id: C10-L04
course: C10
module: C10-M2
title: Flow, feedback and continual learning
level: beginner
type: mixed
estimated_minutes: 120
prerequisites: [C10-L03]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Bash (Linux, macOS, WSL2 or Git Bash on Windows)", "Python 3.12 or newer"]
diagrams: [C10-D04]
labs: [C10-LAB04]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Flow, feedback and continual learning

## 1. Lesson introduction

The Brewbase team has a board with 23 items marked "in progress". Everyone is busy: the developers are switching between four tasks each, the reviewer has a pile of pull requests, and the tester is waiting for a build that someone has paused to do something urgent. Yet customers have not seen a new feature in six weeks. The manager says, "We need more people." A more experienced colleague says, "We need to start fewer things."

This lesson explains why the colleague is probably right, and what to do about it. It introduces three principles that underlie most DevOps practices: **flow** (work should move quickly and smoothly from idea to customer), **feedback** (the system should tell us quickly and clearly whether we are on the right track) and **continual learning and experimentation** (we should treat each success and failure as information, and improve on purpose). Each principle has concrete practices: small batches, work-in-progress limits, visualised work, short feedback loops, shift-left testing, blameless reviews, game days and an improvement routine called the improvement kata.

In the lab you will run a flow simulator, change the WIP limit and the batch size, record what happens to throughput and lead time, and explain the result with Little's law. You will see for yourself that doing less at once can get more finished.

**The problem this lesson solves:** teams that are fully busy but slow, and that learn about their mistakes too late. Flow practices shorten the wait for each item; feedback practices shorten the wait for each lesson.

## 2. Prerequisites

- [C10-L03](L03_CALMS_And_The_Culture_That_Makes_DevOps_Work.md): culture, psychological safety and blameless review.
- [C10-L02](L02_SDLC_And_Value_Streams.md): lead time, wait time, queues and Little's law. This lesson uses all four.
- Bash and Python 3.12 or newer for the demonstration and the lab.

**Self-check:**

1. State Little's law. (Average WIP = throughput x average lead time.)
2. If a team has 12 items in progress and finishes 3 a week, what is the average lead time? (12 / 3 = 4 weeks.)
3. What does it mean to say a wait is "in front of the constraint"? (Work queues up before the step that limits the flow of the whole stream.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply flow practices (small batches, WIP limits, visualised work) to a team's board and predict the effect on lead time.
2. Identify the feedback loops in a delivery process and estimate how long each takes to answer its question.
3. Design shorter feedback loops for code quality, deployment safety and user value.
4. Explain how experiments, blameless reviews and game days turn incidents into learning.

## 4. Conceptual explanation

### 4.1 The three principles

Writers in the DevOps community, notably Gene Kim and his co-authors in *The Phoenix Project* and *The DevOps Handbook*, describe three principles they call **the Three Ways**, drawing on Lean manufacturing ideas. We use them as a framework for this lesson and for much of the course.

1. **Flow** (left to right). Make work move from development through operations to the customer quickly and smoothly. Practices: small batches, limiting work in progress, reducing hand-offs and waiting, automating repetitive steps.
2. **Feedback** (right to left). Make information about quality and customer value flow back quickly to the people who can act on it. Practices: automated tests, monitoring, short review cycles, user signals.
3. **Continual learning and experimentation.** Build a culture where people take small risks, learn from failures and successes and turn what they learn into improvements. Practices: blameless reviews, retrospectives, game days, deliberate experiments.

They are linked: flow without feedback speeds you towards the wrong place; feedback without flow arrives late; neither helps if nobody learns from it.

### 4.2 Small batches and single-piece flow

You met batch size in lesson C10-L01. The extreme of "small" is **single-piece flow**: one item at a time moves through each step, and the next starts only when the previous has moved on. In software, the nearest equivalent is releasing **one change at a time through an automated pipeline** as soon as it is ready.

If small batches are better, why do teams use large ones? Because each batch has a **transaction cost**: the fixed effort of preparing and running a release (building, testing, approving, deploying, verifying). A team that spends 14 hours on every release will naturally want to release rarely. The trade-off can be written as a simple model. Suppose changes arrive at 10 per week, each change waiting for release has a holding cost (delay, rework, risk) of 2 per week, and each release costs T to run. If you release every *k* weeks, the cost per week is the release cost spread over the weeks, plus the holding cost of the waiting changes:

```text
cost per week = T / k  +  holding cost of waiting changes
              = T / k  +  2 x 10 x (k / 2)  =  T / k + 10 k
```

The cost is smallest when `k = sqrt(T / 10)`. For T = 400 that is about 6.3 weeks between releases (cost about 126 per week). Now automate the release so that T falls to 4: the best interval is about 0.63 weeks, roughly three working days, at a cost of about 12.6 per week. The numbers are illustrative; the insight is general. **Cutting the cost of a release by a factor of 100 shortens the ideal batch by about a factor of 10.** Small batches are not a matter of discipline alone: they become economical when the transaction cost is driven down, which is the job of automation, pipelines and the practices of lessons C10-L06 and C10-L07.

Small batches deliver three more benefits that the model does not show: faster feedback on each change, easier diagnosis when something breaks (few suspects), and less pressure to do heroic work before a deadline.

### 4.3 Visualising work: Kanban boards, WIP limits and blocked work

You cannot manage what you cannot see. Much knowledge work (and a lot of software work) is invisible: it lives in people's heads, inboxes and code branches. A **Kanban board** makes it visible. The word *kanban* is Japanese for a signboard or card, and the Toyota production system used cards to signal when a stage needed more parts. David Anderson and others adapted the idea to software teams.

A basic board has **columns** for the stages work passes through (for example Backlog, Doing, Review, Testing, Done) and **cards** for items. Four features make it a flow tool rather than a to-do list:

- **A WIP limit on each column** (and perhaps overall): a maximum number of cards allowed in that stage. When the limit is reached, nobody pulls a new card in; people help finish something instead.
- **Pull rather than push.** Work is pulled into a stage when there is capacity, not pushed by whoever has something to hand over.
- **Visible blockers.** A card that cannot move because it waits for something (a decision, a test environment, another team) is marked as blocked, with the reason and the date. A list of blocked cards sorted by age is a list of your biggest delays.
- **Explicit policies.** The team writes down what "done" means for each column.

**Why WIP limits work.** By Little's law, lead time = WIP / throughput. If throughput is fixed by the constraint, then reducing WIP reduces lead time one for one. Limits also expose problems: if the Review column is always full, the team sees that review is the constraint and must deal with it. Limiting WIP is uncomfortable because it makes idle people visible; the answer is to use that capacity to unblock others, not to start a fifth task.

**What a WIP limit is not.** It is not a target to fill. It is a ceiling, and it should be set slightly above what keeps the constraint busy. A limit set too low starves the constraint and cuts throughput, as the lab will show.

**Multitasking costs more than it seems.** Every time a person switches between tasks they lose time to regain context. Items are also *started* long before they are *worked on*, so they age while waiting. A WIP limit of one or two items per person reduces both.

### 4.4 Feedback loops: from compiler to customer

A **feedback loop** is a cycle in which you do something, observe the result, and adjust. Software delivery contains many loops, nested like the layers of an onion. Each answers a different question, and each takes a different time.

| Loop | Question it answers | Typical time (illustrative) |
|---|---|---|
| Editor and compiler | Is the code valid? | Seconds |
| Unit tests on a developer's machine | Does the function do what I meant? | Seconds to minutes |
| Code review | Would another person understand and accept this? | Minutes to a day |
| Pipeline (build, integration tests, scans) | Does it work together with everyone else's changes? | Minutes to an hour |
| Deployment health checks and canary | Does it work with real infrastructure and traffic? | Minutes |
| Monitoring and alerts | Is the live system healthy right now? | Seconds to minutes |
| User feedback and analytics | Did customers get value from this? | Days to weeks |
| Retrospective | Are we improving how we work? | Weeks |

The pattern is that **inner loops are fast and cheap and answer narrow questions; outer loops are slow and expensive and answer broad ones**. A healthy delivery system catches as many problems as it can in the inner loops, because a mistake found in seconds costs far less than the same mistake found in production.

It is often said that the cost of fixing a defect rises sharply the later it is found. The general shape is plausible: later means more people involved, more work built on top, a colder memory and possibly customer impact. However, the often-quoted multipliers (for example "100 times more expensive in production") have been questioned and vary with context, so use the principle as a heuristic and not as a measured law. The practical point does not need a number: if you can find a problem in a ten-second loop, you will fix it with less effort than in a ten-day loop.

### 4.5 Shifting left

**Shift left** means moving quality, security and operability checks earlier in the flow, towards the developer (on the left of the delivery diagram). Examples:

- **Quality:** unit tests that run in seconds on a developer's machine; code review on small changes; a linter in the editor.
- **Security:** dependency and secret scanning on every pull request instead of a penetration test once a year; threat modelling during design. Course C21 covers this.
- **Operability:** deciding during design how a feature will be monitored, how it will fail and how it will be rolled back, not after release.

Shifting left does not mean "leave nothing to the right". Some knowledge only exists in production: real traffic, real data volumes, real user behaviour. Teams therefore also **shift right** by observing production carefully, releasing gradually (canary releases and feature flags) and being able to roll back quickly. The aim is a chain of loops from the fastest to the most real.

### 4.6 Telemetry as feedback

**Telemetry** is the automatic collection of data about a running system: metrics (numbers over time), logs (records of events) and traces (the path of a request through services). It is the feedback loop from production to the team, and it covers technical health (error rate, latency) and product behaviour (how many orders per hour). Course C25 covers observability in depth. For this course the principle is enough: **no loop is closed until a machine or a person looks at the result**. A deployment that nobody observes gives no feedback.

### 4.7 Learning: retrospectives, post-incident reviews and game days

- **Retrospectives** are regular team meetings (often every two weeks) that look at how the team works and choose one or two improvements to try. The risk is a retrospective that produces a list and no action. Fix: choose at most two actions, give each an owner and look at them first at the next meeting.
- **Post-incident reviews** (postmortems) analyse a failure in a blameless way, as discussed in lesson C10-L03 and owned by course C22. The output is a timeline, contributing factors and follow-up actions with owners.
- **Game days** are planned exercises in which a team deliberately causes a failure in a controlled way (for example, stopping a database replica) to practise detection and response, and to find weaknesses before real customers do. They need preparation, a clear scope, a way to stop the exercise and a review afterwards. The related practice of **chaos engineering** injects failures experimentally; Netflix publicly described an early tool of this kind, Chaos Monkey, which randomly terminates instances in production, and the idea has since spread widely. Start in a test environment.
- **Experiments** treat a change as a hypothesis: "if we add the reorder button, repeat orders will rise". You define a small change, a measure and a time, run it, and look at the result honestly. Many experiments fail, which is the point: they make learning cheap.

All of these depend on the cultural conditions from the previous lesson. Without psychological safety people will not report what went wrong in a game day or admit a failed experiment.

### 4.8 The improvement kata

How does a team keep improving without a grand programme? The **improvement kata**, described by Mike Rother in the book *Toyota Kata* (2009), is a four-step routine, practised repeatedly until it becomes habit.

1. **Understand the direction or challenge:** where do we want to be in a year or so? (For example: "release any change on demand in under a day".)
2. **Grasp the current condition:** measure where we are now, using real data (the value stream map and lead time from lesson C10-L02).
3. **Establish the next target condition:** a specific, measurable state a few weeks away. (For example: "median lead time down from 21 days to 14".)
4. **Experiment towards it:** run small experiments, one at a time, see what happens, and adjust. Each experiment records the expected outcome, the actual outcome and what was learned.

It is the Plan-Do-Check-Act cycle made practical: short steps, frequent reflection, and a rule that improvement is everyone's regular work, not a once-a-year project. The kata fits with the flow principles: improve the constraint, measure, and repeat.

## 5. Architecture and working principles

### 5.1 Nested feedback loops

The loops in section 4.4 are nested: the inner ones run many times inside each pass of the outer ones.

```mermaid
%% C10-D04 Nested feedback loops in software delivery
%% Used in: C10-L04. Alt text: Concentric feedback loops from the innermost (an editor and compiler, seconds) through unit tests, code review and the pipeline (minutes to hours), deployment health checks and monitoring (minutes), up to user feedback (days) and retrospectives (weeks). The inner loops are fast and cheap; the outer loops answer bigger questions more slowly.
flowchart TB
    subgraph L6["Retrospective loop: are we improving how we work? (weeks)"]
        subgraph L5["User feedback loop: did customers get value? (days to weeks)"]
            subgraph L4["Production loop: is it healthy for real traffic? (minutes)"]
                subgraph L3["Pipeline and review loop: does it work with everyone else's changes? (minutes to hours)"]
                    subgraph L2["Test loop: does the code do what we meant? (seconds to minutes)"]
                        L1["Editor and compiler: is it valid? (seconds)"]
                    end
                end
            end
        end
    end
```

*Figure C10-D04. Nested feedback loops: each outer loop contains many passes of the loops inside it.*

How to read it:

1. The innermost box is the editor and compiler: seconds per pass, run hundreds of times a day.
2. The test loop around it answers whether the code does what its author meant. Unit tests belong here.
3. The pipeline and review loop checks the change together with everyone else's work. It takes minutes to hours.
4. The production loop asks whether the change is healthy with real traffic: deployment health checks, canary release, monitoring.
5. The user feedback loop asks whether customers got value. It takes days to weeks to answer, because behaviour must be observed over time.
6. The retrospective loop is the outermost: it asks whether the team is improving how it works at all.
7. A fault caught in an inner loop never reaches an outer loop. The design goal is to catch as much as possible near the centre.

**Alt text:** concentric boxes, from the editor and compiler in the centre outwards through tests, pipeline and review, production, user feedback and retrospectives, labelled with their typical times.

### 5.2 Designing shorter loops

For each kind of feedback there is usually a way to bring it closer.

| Question | Slow design | Shorter loop |
|---|---|---|
| Is my code good? | A tester finds defects in a release candidate a month later | Unit tests that run in seconds locally; a pre-commit check; peer review of a small pull request within a few hours |
| Does it work together? | Integration happens when branches are merged before release | Integrate to the main branch at least daily; a pipeline that builds and tests every push |
| Is the deployment safe? | A weekend release followed by anxious watching | Automated deployment with health checks; a canary release to a small share of traffic; automatic rollback on failed checks |
| Do users want it? | The feature ships to everyone and a quarterly report shows whether it was used | A feature flag exposes it to a small group; a simple metric (for example repeat-order rate) is compared with a control group within days |
| Are we learning? | An annual review | A retrospective every two weeks with at most two actions, and a blameless review after each incident |

Look for the **largest loop that has no shorter version yet** and shorten that one first.

### 5.3 How WIP, batch size and throughput interact

The lab simulator models a team that must deliver 48 changes through four stages (develop, review, test, deploy), each with one worker. Test is the slowest stage on average, so it is the constraint. Three effects appear, and you can predict them from what you have learned:

- **Too little WIP starves the constraint.** With a WIP limit of one change, everyone downstream of the first stage waits for the previous stage to hand over, so throughput is low. Raising the limit lets every stage keep working.
- **Beyond the point where the constraint is always busy, extra WIP only adds queue.** Throughput stops rising (the constraint is already working flat out) while lead time keeps increasing, because by Little's law lead time = WIP / throughput.
- **Larger batches hurt twice.** A batch must wait for all its members at every stage, and each batch pays a hand-off overhead. Very large batches reduce throughput and make lead time much longer.

The lesson for a real team is not "set the limit to 4". It is "find out where the constraint is, set the WIP limit just above what keeps it busy, and shrink batches".

## 6. Real-world engineering examples

These are illustrative scenarios unless a public source is named.

**Example 1: the Brewbase board (scenario).** The board has 23 items "in progress", five developers, and a throughput of about 4 finished items a week. By Little's law the average lead time is about `23 / 4 = 5.75 weeks`. The team agrees a WIP limit of 10. If throughput holds at 4 a week, the average lead time becomes `10 / 4 = 2.5 weeks`. The hidden condition is that the constraint stays busy. The first week is uncomfortable: some people have nothing to start. They help review and test, and by week three review, the constraint, is shorter and throughput has not fallen. This is a scenario with assumed figures, not a measured result.

**Example 2: shortening the code-quality loop (scenario).** The Brewbase tests for `orders-api` take 40 minutes, so developers run them only before opening a pull request, and a failing test is found hours after the change was written. The team splits the suite: unit tests (a few seconds) run on save, integration tests (several minutes) run in the pipeline. Developers now see most failures within a minute of making them. Nothing about the product changed; the loop got shorter.

**Example 3: a game day (scenario).** The Brewbase team plans a one-hour game day in a test environment: stop the RabbitMQ container and watch what customers and the worker experience. They write down expectations first ("orders pile up; the worker retries; the alert fires within 5 minutes"). In practice the alert does not fire because nobody configured it for the queue depth. That gap, found at no cost in a rehearsal, becomes a follow-up action with an owner. The review is blameless: the question is why the alert was missing, not who forgot it.

**Example 4: Toyota's andon (public idea, hedged).** In the Toyota production system, a worker who notices a problem can signal it (the "andon" cord or light) so that the line stops and the problem is fixed at its source. Writers on DevOps compare this to stopping the pipeline when a build breaks: fixing the cause immediately instead of carrying a defect downstream. We cite the idea as an inspiration; we make no claim about how any plant works today.

## 7. Technical demonstration

The first script checks a Kanban board snapshot against its WIP limits and lists blocked items, and then shows how many feedback loops of each kind fit into a working day. Save it as `flow_demo.py`.

```python
"""Two small flow checks (C10-L04). Python 3 standard library only."""

# 1. A Kanban board snapshot: item -> (column, days in that column, blocked?)
BOARD = {
    "BB-101 Same-as-last-time button": ("Doing", 2, False),
    "BB-102 Receipt e-mail wording": ("Doing", 5, True),
    "BB-103 Loyalty points API": ("Doing", 1, False),
    "BB-104 Fix menu cache expiry": ("Doing", 3, False),
    "BB-105 Barista board sort order": ("Review", 4, False),
    "BB-106 Stock alert threshold": ("Review", 2, False),
    "BB-107 Dark mode": ("Review", 6, True),
    "BB-108 Order history export": ("Testing", 1, False),
}
LIMITS = {"Doing": 3, "Review": 2, "Testing": 2}

print("Column    items  limit  status")
for column, limit in LIMITS.items():
    items = [name for name, (col, _, _) in BOARD.items() if col == column]
    status = "OVER LIMIT" if len(items) > limit else "ok"
    print(f"{column:<9}{len(items):>5}{limit:>7}  {status}")
total_wip = len(BOARD)
print(f"total WIP {total_wip}")
for name, (col, days, blocked) in BOARD.items():
    if blocked:
        print(f"blocked: {name} in {col} for {days} days")

# 2. How many feedback loops fit in a working day?
LOOPS = [
    ("compile and run unit tests locally", 10),            # seconds
    ("pipeline: build, test, scan", 10 * 60),
    ("manual regression pass", 4 * 3600),
    ("monthly release and customer feedback", 20 * 8 * 3600),
]
DAY = 8 * 3600
print()
print(f"{'feedback loop':<42}{'one loop takes':>16}{'loops in 8 h':>14}")
for name, seconds in LOOPS:
    if seconds < 60:
        took = f"{seconds} s"
    elif seconds < 3600:
        took = f"{seconds // 60} min"
    elif seconds < 8 * 3600 * 2:
        took = f"{seconds / 3600:g} h"
    else:
        took = f"{seconds / DAY:g} working days"
    print(f"{name:<42}{took:>16}{DAY / seconds:>14.2f}")
```

Run it:

```bash
python3 flow_demo.py
```

Expected output:

```text
Column    items  limit  status
Doing         4      3  OVER LIMIT
Review        3      2  OVER LIMIT
Testing       1      2  ok
total WIP 8
blocked: BB-102 Receipt e-mail wording in Doing for 5 days
blocked: BB-107 Dark mode in Review for 6 days

feedback loop                               one loop takes  loops in 8 h
compile and run unit tests locally                    10 s       2880.00
pipeline: build, test, scan                         10 min         48.00
manual regression pass                                 4 h          2.00
monthly release and customer feedback      20 working days          0.05
```

What to notice:

- Two of three columns break their limit, and the two blocked items (five and six days old) are the oldest on the board: blockers are the delay. A team following the rules would stop pulling new work into Doing and Review and swarm on the blocked cards.
- The last table says what a short loop is worth: with a 10-minute pipeline a developer can learn the result of 48 changes in a day, with a four-hour manual pass only 2. Not every attempt needs a full pipeline, but the number of *tries per day* shapes how people work.
- The figures are illustrative, chosen to show the arithmetic, and are not measurements of any team.

Now the simulator that the lab uses. Its logic is in `labs/LAB04_WIP_Limit_Simulation/files/sim.py`. A first look, with a smaller example than the lab uses (24 changes, a different seed, so your lab results will differ from these):

```bash
python3 sim.py --wip 12 --batch 1 --seed 11 --changes 24
```

```text
WIP limit 12 changes, batch size 1, 24 changes, seed 11
  all delivered after   39.9 days
  throughput            0.602 changes per day
  average lead time     15.93 days per change
  average WIP           9.59 changes
  throughput x lead time 9.59  (Little's law: equals average WIP)
```

Run the same example with `--wip 4`. You should get a throughput of 0.602 and an average lead time of 6.31 days: the same throughput as with a WIP limit of 12 but a lead time less than half as long. With `--wip 2` the throughput falls to 0.464 changes per day and the lead time is 4.22 days: too little WIP starves the test stage. Last, `--wip 12 --batch 6` gives 0.473 changes per day and a lead time of 23.34 days: the same WIP limit but batches of six give lower throughput and a much longer lead time.

The "average WIP" is lower than the limit of 12 because at the start and end of a 24-change run the system is partly empty. Little's law holds exactly here because every change starts and finishes within the run.

**Common errors.** `error: the following arguments are required: --wip` means you left out the WIP limit. `ValueError: need 1 <= batch <= wip` means the batch size is larger than the WIP limit: a batch of 6 cannot be admitted when only 4 slots exist. On Windows PowerShell use `py sim.py ...` or `python sim.py ...` if `python3` is not found.

## 8. Hands-on lab

**C10-LAB04: WIP limit simulation** (tier: local, free, about 60 minutes). Full instructions: `labs/LAB04_WIP_Limit_Simulation/README.md`.

Summary: using the provided simulator (a small Python script, no programming needed), you run at least six simulations that vary the WIP limit and the batch size, record throughput and lead time in a results table, and write an explanation of the trend using Little's law and the bottleneck. `check.sh` re-runs each of your rows with the simulator and checks that the numbers match, that the runs differ, that the explanation mentions Little's law and the bottleneck, and that it describes the rising lead time if your data show it.

Quick start (Bash):

```bash
cd labs/LAB04_WIP_Limit_Simulation
bash setup.sh        # creates ~/c10-lab04 with sim.py, results.csv and explanation.md
python3 ~/c10-lab04/sim.py --wip 6 --batch 1 --csv    # one run, one CSV line
# add one line per run to results.csv, write explanation.md
bash check.sh        # PASS/FAIL lines; exits non-zero on any failure
```

If you get stuck, `bash solution.sh` writes a reference set of runs and explanation; use it after your own attempt. `bash cleanup.sh` removes the working folder. If your course site offers the browser simulator called SIM-PIPE, you can use it for extra practice; the lab itself needs only the script.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The board has a WIP limit but it is always exceeded | The limit is a suggestion; urgent work is added without anything leaving | Agree an explicit rule: a new urgent item displaces or pauses another, visibly |
| Throughput fell after limiting WIP | The limit is below what keeps the constraint busy, or people sit idle because the team is not used to helping | Raise the limit slightly; use free capacity to unblock or pair on the constraint |
| Everyone is "busy" and nothing finishes | Too many items started; multitasking | Stop starting, start finishing; count finished items, not started ones |
| Blocked cards are ignored | Blockers are not marked or nobody owns them | Mark them, record the reason and date, review the oldest at every stand-up |
| Retrospectives produce long lists and no change | Too many actions, no owners | Choose at most two actions with owners and review them first next time |
| The pipeline takes an hour, so people avoid running it | The loop is too long to be a loop | Split fast and slow tests, run the fast ones first, parallelise, cache dependencies |
| "Shift left" becomes "put more gates early" | Misreading: it is about faster, cheaper feedback, not about more approval steps | Automate the checks so they run in the developer's loop |
| A game day causes a real outage | Scope was too large or in production without safeguards | Start in a test environment, write the scope and a stop condition, tell the people affected |
| A lab check says `row ... does not match the simulator` | A number was typed wrongly or rounded too much | Copy the CSV line printed by `sim.py --csv` exactly |

**Debugging the lab.** `FAIL runs must differ in WIP limit or batch size` means two rows have the same `wip,batch` pair; change one of them. `FAIL try at least 3 different WIP limits with batch size 1` counts only rows with batch 1. `FAIL your lead times rise with WIP; the explanation must say so` means the check read your own data: it expects words such as "longer", "higher" or "increase" in explanation.md.

## 10. Best practices

- **Limit WIP before adding people.** Fewer items in progress usually shortens lead time at no cost.
- **Make all work visible**, including unplanned work, support requests and blocked items.
- **Pull, do not push.** Take new work when you have capacity, not when someone hands it over.
- **Set WIP limits slightly above what keeps the constraint busy** and review them after a few weeks.
- **Keep batches small** and reduce the cost of each release so that small batches are affordable.
- **Shorten the largest feedback loop** that has no short version, and keep the fastest loops fast.
- **Make feedback visible and automatic.** A failing build or alert should reach people without being asked for.
- **Rehearse failure.** Run small game days in a safe place and fix what they reveal.
- **Treat improvement as routine work**: a target condition, one experiment at a time, review of the result.
- **Record what you learned** next to what you did, so the learning outlives the people.

## 11. Knowledge check

Answers are in `exercises/L04_answers.md`.

1. **(Multiple choice)** A team has 20 items in progress and finishes 5 a week. Which average lead time does Little's law give?
   a) 0.25 weeks  b) 4 weeks  c) 25 weeks  d) 100 weeks

2. **(Multiple choice)** Which is the best description of a WIP limit?
   a) a target number of items to have in progress  b) a ceiling above which nobody pulls new work in  c) a promise to management about delivery dates  d) a limit on the hours a person may work

3. **(Conceptual)** Name the Three Ways and give one practice for each.

4. **(Scenario)** The Testing column of a board has a WIP limit of 3 and holds 3 items; the Review column has room. Developers keep finishing work. What should they do, and why is that better than starting new items?

5. **(Calculation)** Releases cost 300 each, 6 changes arrive per week, and each waiting change costs 1 per week in delay. Using `cost per week = T / k + (holding cost) x arrival rate x k / 2` with `T = 300` per release and `k` weeks between releases, find the best release interval and the weekly cost. What happens to the best interval if the release cost falls to 3?

6. **(Scenario)** Your team's integration tests take 50 minutes and run only when a pull request is merged. Describe two ways to shorten the code-quality feedback loop and what you would measure to see whether they worked.

7. **(Conceptual)** Explain "shift left" and "shift right" and why a team needs both.

8. **(Scenario)** A game day is planned in which the team will stop the database in production. Name three conditions to put in place before running it, and say where a first game day should happen.

9. **(Conceptual)** Write the four steps of the improvement kata and give a Brewbase example target condition.

10. **(Practical)** Using the simulator from the lab with `--seed 7`, which of `--wip 3 --batch 1` and `--wip 24 --batch 1` has the higher throughput and which has the lower lead time? Explain with Little's law. (Run the commands and record the output.)

## 12. Practical assignment

**Scenario.** The Brewbase team asks you to show, with data, whether a WIP limit would help. Complete **C10-LAB04** and write a one-page recommendation.

**Requirements.**

1. `results.csv` has at least six distinct runs, at least three different WIP limits with batch size 1 and at least two different batch sizes, and every row matches the simulator within 2 percent.
2. `explanation.md` (at least 120 words) explains the trend with Little's law, names the bottleneck stage, and says what happens to lead time as WIP grows.
3. `explanation.md` states which WIP limit you would recommend for batch size 1 and justifies it with two rows from your table (the smallest limit that reaches the highest throughput is a good candidate).
4. `explanation.md` explains what happened when the batch size grew, and why a batch of the whole backlog is the worst case.
5. A final paragraph proposes one real-world practice (a pull-request size limit, a daily integration rule, a faster pipeline) that would shrink batches or shorten a feedback loop for a team you know or for Brewbase, and what you would measure.
6. `bash check.sh` prints PASS for every check.

Acceptance: all `check.sh` checks pass and the explanation matches the observed trend. Hints: `exercises/L04_hints.md`. Reference solution: `exercises/L04_solution.md`.

## 13. Lesson summary

- Three principles frame DevOps work: **flow** (work moves quickly from idea to customer), **feedback** (information moves quickly back) and **continual learning and experimentation**.
- Small batches are economical when the cost of each release is low. Cutting release cost by 100 times shortens the ideal batch interval by about 10 times in the model of section 4.2, which is why automation enables small batches.
- A Kanban board makes work visible. WIP limits, pull and visible blockers turn it into a flow tool. By Little's law, lowering WIP lowers lead time as long as the constraint stays busy.
- Too low a WIP limit starves the constraint; beyond saturation extra WIP only adds queue, and lead time grows while throughput stays flat.
- Feedback loops are nested: fast, cheap inner loops (compiler, tests) and slower outer loops (production, users, retrospectives). Catch as much as possible near the centre. The often-quoted multipliers on late defect cost are contested; use the principle, not a number.
- Shift left (quality, security and operability earlier) and shift right (observe production, release gradually) both close loops.
- Learning is made routine through retrospectives, blameless reviews, game days, experiments and the improvement kata: direction, current condition, target condition, experiment.

**Next:** C10-L05 looks at team structures and how Conway's law shapes the systems teams build.

## 14. Further learning

All optional.

- **The Phoenix Project** (Gene Kim, Kevin Behr and George Spafford, IT Revolution): a paid novel in which the Three Ways emerge from a fictional IT crisis. https://itrevolution.com/product/the-phoenix-project/
- **Continuous Delivery** (Jez Humble): free summary of the pipeline, fast feedback and small-batch practices. https://continuousdelivery.com/
- **Continuous Integration** (Martin Fowler, Thoughtworks): the canonical article on integrating to the mainline daily with a self-testing build, a very short feedback loop. https://martinfowler.com/articles/continuousIntegration.html
- **DORA capabilities catalog and metrics** (DORA, Google Cloud): research-backed capabilities including working in small batches and visual management. https://dora.dev/capabilities/

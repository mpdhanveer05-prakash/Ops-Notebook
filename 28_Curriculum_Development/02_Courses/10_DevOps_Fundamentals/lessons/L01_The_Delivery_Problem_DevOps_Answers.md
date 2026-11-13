---
id: C10-L01
course: C10
module: C10-M1
title: The delivery problem DevOps answers
level: beginner
type: concept
estimated_minutes: 90
prerequisites: [C01-L16]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["A text editor", "Python 3.12 or newer (optional, for the demonstration script)"]
diagrams: [C10-D01]
labs: []
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# The delivery problem DevOps answers

## 1. Lesson introduction

Imagine the Brewbase team on a Monday morning. A developer, Aisha, finished a small feature three weeks ago: customers can now mark an order as "same as last time". It works on her laptop, it passed the tests she runs, and the product owner is waiting for it because the coffee-shop managers have asked for it twice. Yet customers will not see it for another five weeks. First the feature waits for the monthly release train. Then it waits for the test team's queue, then for the change advisory board that meets on Tuesdays, then for a release weekend that the operations team has to staff. When it finally goes live on a Saturday night, it is bundled with 52 other changes, and the checkout page breaks. Nobody can tell which of the 53 changes did it. Operations rolls the whole release back and the monthly cycle starts again.

Nobody in this story is lazy or incompetent. Each person did their job as the organisation defined it. The slowness and the failure come from the **way work moves between people**, not from the people. That is the delivery problem, and **DevOps is the collection of ideas and practices that grew up to answer it**.

This lesson sets up the whole course. You will see why development and operations are pulled in opposite directions, what a hand-off costs, why large batches of change are both slower and riskier, how to put a price on waiting, what traditional change management is trying to achieve, and where DevOps came from. You will also learn what DevOps is not, because the word is surrounded by myths that lead organisations to buy tools and rename teams without fixing anything.

**The problem this lesson solves:** you cannot judge whether a practice such as continuous integration, a pipeline or a platform team is worth adopting unless you first understand the specific problem it addresses. Learning the problem first turns the rest of the course from a tool catalogue into a set of answers to questions you already understand.

## 2. Prerequisites

- [C01-L16](../../01_IT_Fundamentals/lessons/L16_The_Software_Development_Lifecycle.md): the software development lifecycle models (waterfall, iterative, Agile). If you can say in two sentences how waterfall and Agile differ, you are ready.
- Basic comfort with the idea of a server, an application and a deployment (putting a new version of an application where customers can use it).
- Optional: Python 3.12 or newer, only to run a ten-line script in section 7. You can read the output in this lesson without running anything.

**Self-check:**

1. What is the software development lifecycle? (The stages a piece of software goes through: gathering requirements, design, building, testing, release and maintenance.)
2. What is a deployment? (The act of installing a new version of the software in an environment, for example production, where users reach it.)
3. What is production? (The live environment that real customers use, as opposed to test or development environments.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe how a traditional siloed organisation moves a change from development to operations, and where it slows down.
2. Explain why large batches, hand-offs and conflicting incentives increase both lead time and failure rates.
3. Summarise how the DevOps movement emerged from Agile, Lean and operations practice.
4. Distinguish DevOps as a set of practices and a culture from DevOps as a job title or a toolset.

## 4. Conceptual explanation

### 4.1 Two teams, two goals

Most organisations that run software have, at some point, split the work into two groups.

- **Development** is rewarded for **change**: new features, fixes, improvements. A developer's success is visible when something new reaches customers.
- **Operations** is rewarded for **stability**: the site is up, pages are fast, nothing wakes people at night. An operations engineer's success is visible when nothing happens.

Both goals are legitimate. The trouble is that they are measured separately, so the cheapest way for each group to win is to hurt the other. Development ships more and finds the site is the operations team's problem once it is live. Operations accepts fewer changes and slows each one down with approvals, because every change is a possible outage. Both teams are behaving rationally given their incentives. The organisation as a whole loses, because customers want new features *and* a site that works.

Notice that change and stability are only opposed **if changes are big, rare and poorly understood**. When changes are small, frequent, tested automatically and easy to undo, the same organisation can have both. That observation is the central bet of DevOps, and later lessons examine the evidence for it.

A word on vocabulary. In this course **development** means the people who design and write the software, **operations** means the people who run it in production (servers, networks, deployments, monitoring, support escalations), and **delivery** means the whole journey of a change from an idea to running in front of customers.

### 4.2 The wall of confusion

When development and operations are separate departments with separate managers, a **hand-off** takes place at the boundary: development hands the finished work to operations. Writers on this topic call the boundary the **wall of confusion**. What crosses the wall is usually a ticket, a build artifact (a packaged version of the software, such as a zip file or a container image) and a document describing how to install it.

Information is lost at every crossing:

- Development knows what the code is *meant* to do and which settings it needs. Operations knows how production is configured, what is monitored and what has broken before. Each side has half the picture and neither can see the other's half.
- The ticket is a summary written by someone who is already thinking about the next task.
- The person who receives it has other priorities, so the ticket **waits in a queue**. Waiting is usually the largest part of the delay, far larger than the time anyone spends actually working.
- When something goes wrong, the recipient lacks the context to fix it and sends the problem back, which creates a second wait.

A typical traditional release has several such hand-offs in a row: development to test, test to a change approval step, approval to operations, operations to customers. Each one adds a wait, a loss of information and a chance of misunderstanding.

**Release weekends** are a symptom of the wall. If deploying is hard, risky and manual, it is done rarely, out of hours, by a few exhausted people following a long document. Because it happens rarely, nobody gets practice, which makes it riskier, which makes the organisation do it even more rarely. This is a **vicious circle**, and breaking it is one of the main aims of the practices you meet later in the course (automation, pipelines and small changes).

Diagram C10-D01 in section 5 shows the siloed flow next to the DevOps flow.

### 4.3 Batch size: why big releases are slower and riskier

A **batch** is the amount of change released together. A monthly release of 53 changes is a large batch. A deployment of one change an hour after it was written is a small batch. Batch size is the single most important idea in this lesson, and it works through three separate effects.

**Effect 1: risk accumulates.** Suppose, purely for illustration, that each change has a 2 percent chance of containing a defect that causes a problem in production, and that changes fail independently. The chance that a release of *n* changes contains at least one defect is `1 - 0.98^n`. For one change that is 2 percent. For five changes it is 9.6 percent. For fifty it is 63.6 percent. The model is simplistic (real changes are not independent, and defects are not all equal), but the shape is right: a big batch is much more likely to contain *something* wrong.

**Effect 2: diagnosis gets harder.** If a one-change release breaks something, you know which change is guilty. If a 50-change release breaks something, you have 50 suspects, you must read the logs and the diffs of all of them, and you may need to roll back 49 good changes to remove one bad one. Time to restore service rises with batch size.

**Effect 3: feedback arrives late.** The developer who wrote a change in week one learns it was faulty in week five. By then the code is cold in their memory, other code has been built on top of it, and the person who requested it has forgotten the context. Late feedback is expensive feedback, a theme the course returns to in lesson C10-L04.

Large batches also create the pressure that causes more large batches. Because each release is risky, the organisation adds approval steps and test phases. Those steps take time, so people squeeze more changes into each release to "make the slot worth it". The batch grows, and the cycle repeats.

The way out is not to be more careful with big batches. It is to make batches **small** and the release process cheap enough that small batches are economical. When a release takes 14 hours of manual work, nobody wants to do it daily. When a pipeline does it in 10 minutes without human effort, daily or even hourly releases become natural. This is why automation (lesson C10-L06 onward) is the enabler of everything else.

### 4.4 Lead time and the cost of delay

**Lead time** is the elapsed time from a request until the customer has the result. In lesson C10-L02 you will measure it precisely. For now, think of the whole wait: from "managers asked for this" to "managers use it".

Software that is finished but not released delivers **no value**. It is inventory, like boxes in a warehouse that nobody has shipped. Meanwhile it ages: the world changes, the code drifts from the main branch, and the people who understand it move on.

The **cost of delay** is the value lost per unit of time that a valuable change is not available. Put a rough price on it. Suppose, as an illustration, that the "same as last time" feature would lead to 400 extra orders a week at a margin of 3.00 per order. That is 1,200 a week. Waiting for a monthly release train plus the queues described in section 4.2 can mean six weeks of delay: 7,200 forgone before the feature earns anything. The cost of delay is rarely written in any budget, so the organisation does not feel it, yet it is real. Teams that can state it can compare it honestly with the cost of the work needed to reduce the delay. Not every change has a high cost of delay (a refactoring that makes the code cleaner has a small one), which is one reason prioritisation matters.

### 4.5 Traditional change management and what it optimises for

Organisations that run important systems learned, often painfully, that uncontrolled change causes outages. The traditional answer was **change management**: a formal process for approving, scheduling and recording changes. In the IT service management world (frameworks such as ITIL) the typical elements are a written **change request**, a risk assessment, and a **change advisory board (CAB)**, a group of managers and specialists who meet on a schedule, review the requests and approve or reject them.

What does this process optimise for? **Preventing known bad changes from reaching production, and creating an audit trail.** Those are real needs, especially in regulated industries. The process assumes three things:

1. Changes are rare and large, so a meeting can review each one in detail.
2. A reviewer who is distant from the code can predict its risk by reading a form.
3. Slowing down reduces risk.

Research suggests the third assumption does not hold well. The DORA research programme (DevOps Research and Assessment, now part of Google Cloud) has surveyed large numbers of technology professionals since 2014. Its reports, and the book *Accelerate* (Forsgren, Humble and Kim, 2018), report that heavyweight approval by an external body such as a CAB was associated with slower delivery and showed no evidence of lower change failure rates, while peer review and automated checks inside the team were associated with better outcomes. Treat this as a research finding about correlations in survey data, not a law: it does not say that review is useless, only that *where* and *how* review is done matters. Later in the course you will see the alternative: put the safety checks into the pipeline, so every change is checked automatically, every time, and keep human approval for the genuinely high-risk changes.

If you work in a regulated organisation, do not read this as "abolish change control". Audit and segregation-of-duties requirements are real. The DevOps approach is to meet them with automated, recorded controls (a pull request approval is an audit record) rather than with a meeting a week later.

### 4.6 Where DevOps came from

DevOps did not arrive as one invention. Several older streams of thought met.

- **Lean manufacturing.** Car makers, most famously Toyota in the post-war decades, found that quality and speed improve when work flows in small amounts, when defects are stopped where they occur, and when the people doing the work are empowered to improve it. Writers on software later carried these ideas over: limit work in progress, reduce waiting, make problems visible.
- **Agile software development.** The Agile Manifesto (2001) put working software, customer collaboration and responding to change ahead of heavy planning. Agile teams delivered in short iterations, but in many companies the iteration still ended at the wall: the working software sat waiting for operations to release it.
- **Operations practice.** System administrators had long been automating their own work with scripts and managing configuration as code. As web companies needed many servers and frequent changes, these ideas grew into what is now called infrastructure as code.
- **A talk and a gathering.** In 2009 at the Velocity conference, two engineers from the photo-sharing site Flickr gave a talk titled "10+ Deploys Per Day: Dev and Ops Cooperation at Flickr" about releasing often through cooperation between the two groups. The same year, Patrick Debois organised the first DevOpsDays in Ghent, Belgium, a small conference whose hashtag helped fix the name "DevOps".
- **Continuous Delivery.** The book *Continuous Delivery* by Jez Humble and David Farley (2010) laid out the technical practices (automated build, test and deployment pipelines) that make frequent, low-risk releases possible.
- **Stories and research.** The novel *The Phoenix Project* (Gene Kim, Kevin Behr and George Spafford, 2013) dramatised the problems for a wide audience, and the DORA reports and *Accelerate* (2018) supplied measurements.

These are historical landmarks, not claims about who did everything first. Many people were already working this way. Accept the dates and titles as a map and use the further reading for the details.

### 4.7 Common myths

| Myth | Why it is wrong | What is true |
|---|---|---|
| "DevOps is a set of tools: buy a CI server, Docker and Kubernetes and you are doing DevOps." | Tools automate practices; they do not create them. A pipeline that fires once a month still has a monthly batch. | DevOps is how people and teams work. Tools make some ways of working cheap enough to be practical. |
| "DevOps means developers do operations and operations is gone." | Operations skills (reliability, capacity, incident response, security) are more valuable, not less. | The skills are shared and the responsibility is shared. Specialists remain, working with teams rather than behind a wall. |
| "We have a DevOps team, so we do DevOps." | A new team between development and operations can become a third silo with its own queue. | A useful pattern is often a platform team that serves development teams as customers. Lesson C10-L05 explores team structures. |
| "DevOps is only for startups or web companies." | Banks, retailers and public bodies use these practices, with extra controls where regulation requires them. | The principles (small batches, fast feedback, shared ownership) apply anywhere software is changed. |
| "DevOps is faster, so it must be less safe." | The research associates higher deployment frequency with lower failure rates and faster recovery, not higher. | Small, tested, reversible changes are safer than rare big ones. |
| "DevOps is a job title." | "DevOps engineer" is widely used as a job title, and it is not wrong to use it, but one person cannot be a culture. | Job titles in this area vary. Read the actual duties. |

### 4.8 How DevOps relates to SRE, platform engineering and DevSecOps

You will meet three neighbouring terms. Here is a short overview of each; later courses go deep.

- **Site reliability engineering (SRE)** applies software engineering to operations. It uses explicit reliability targets (service level objectives) and an *error budget* to decide when to ship faster and when to slow down for reliability. A common way to say it: if DevOps is the philosophy of shared responsibility, SRE is one concrete way of implementing it. Course C22 covers it.
- **Platform engineering** builds an internal platform (a self-service set of tools, templates and environments) so product teams can ship without each needing deep operations expertise. It treats the platform as a product whose customers are developers. Course C23 covers it.
- **DevSecOps** moves security work into the delivery flow (scanning code and dependencies in the pipeline, for example) rather than leaving it as a gate at the end. Course C21 covers it.

All three are ways of acting on the DevOps ideas in a particular area. None of them replaces the basic questions of this lesson: how long does a change wait, how big is a batch and who feels the consequences of a failure.

## 5. Architecture and working principles

### 5.1 The delivery flow, siloed and DevOps

The diagram contrasts the two ways of moving one change to customers.

```mermaid
%% C10-D01 Siloed delivery vs DevOps delivery (hand-offs and feedback loops)
%% Used in: C10-L01. Alt text: Two flows compared. In siloed delivery a change passes through five separate teams by ticket, with each hand-off adding a wait and the only feedback arriving weeks later as an incident ticket. In DevOps delivery one team owns the change, an automated pipeline carries it to production, and monitoring feeds back to the same team within minutes.
flowchart TB
    subgraph SILO["Siloed delivery: five hand-offs, one slow feedback loop"]
        direction LR
        S1["Development: builds the feature"] -->|"ticket and zip file"| S2["Test team: queue, manual tests"]
        S2 -->|"sign-off form"| S3["Change advisory board: weekly meeting"]
        S3 -->|"approved change request"| S4["Operations: release weekend"]
        S4 --> S5["Customers"]
        S5 -.->|"complaint, then incident ticket, weeks later"| S1
    end
    subgraph DEVOPS["DevOps delivery: one owning team, automated flow, fast feedback"]
        direction LR
        D1["Product team: code, tests, runbook"] -->|"small change, merged daily"| D2["Automated pipeline: build, test, scan"]
        D2 -->|"deploy on demand"| D3["Production"]
        D3 --> D4["Monitoring and user signals"]
        D4 -.->|"alert or metric, minutes later"| D1
        D2 -.->|"failed test, minutes later"| D1
    end
```

*Figure C10-D01. Siloed delivery against DevOps delivery: where the hand-offs sit and how fast each design learns that something is wrong.*

How to read it:

1. In the siloed flow, the change moves left to right through four separate groups. Each arrow is a hand-off with a queue in front of it.
2. The only route by which customers' experience reaches the developers is the dotted arrow at the end: a complaint, then a support ticket, then an incident ticket. That can take weeks, long after the developer has moved on to something else.
3. In the DevOps flow, one team owns the change from code to production. It still has automated stages, but the stages are tools the team uses, not other departments to wait for.
4. Two feedback loops exist: a failed test in the pipeline tells the team within minutes, and monitoring of production tells it within minutes of customers being affected.
5. The change moves in small pieces, so each trip round the loop is cheap. The picture shows the shape of the systems; it does not claim DevOps teams never have hand-offs or reviews.

**Alt text:** two flows. Siloed: Development, Test, Change advisory board, Operations, Customers, with a slow dotted feedback arrow from Customers back to Development. DevOps: Product team, Pipeline, Production, Monitoring, with fast dotted feedback arrows to the product team.

### 5.2 Why waiting dominates

Consider the Brewbase feature again. Typical hands-on effort might be a few days. The rest of the time is waiting. Why does waiting grow so large? Because each hand-off is a **queue**, and queues behave in a predictable way: when a team is heavily utilised (busy nearly all the time), even a small amount of extra work makes the queue lengthen sharply. An operations team that is 95 percent busy has almost no slack to take a new ticket now. A team that is 60 percent busy can start promptly. Organisations often manage people for high utilisation because idle people look wasteful, and the result is a long queue at every step. Lesson C10-L02 puts numbers on this (with Little's law) and lesson C10-L04 shows how limiting work in progress shortens the wait.

### 5.3 Incentives and information

Two further mechanisms keep the silos in place:

- **Measures that conflict.** Development is measured on features delivered and operations on uptime. Neither measure includes the other's goal, so there is no shared score. Moving to *shared* measures (lesson C10-L09 introduces the DORA delivery metrics) removes the conflict.
- **Information that does not travel.** Operations sees production problems first but has no way to feed them into the next feature's design except by ticket. Developers know the intent behind the code but never see how it behaves in production. Shared ownership (developers carry the pager for what they build, with support) closes the loop, a topic for lesson C10-L03.

### 5.4 A small, honest model of the trade-off

You can think of delivery as a system with a few knobs: batch size, queue length, automation, test speed, and who owns the result. DevOps practices turn those knobs in the same direction: smaller batches, shorter queues, more automation, faster tests and broader ownership. The effect is that both speed and stability improve, because both depend on the same underlying quantity: how quickly and cheaply you can detect and correct a mistake.

## 6. Real-world engineering examples

These are illustrative scenarios unless a public source is named. Do not treat the numbers as measurements of any real organisation.

**Example 1: the monthly Brewbase release (scenario).** The scenario in section 1 has 53 changes in a release on the first Saturday of the month, a cut-off on the 20th, a Tuesday approval meeting and a staffed weekend. Three practices would help immediately: release each change when it is ready (batch size 1 to a handful), run the regression tests automatically on every change rather than once at the end, and replace the approval meeting with a peer-reviewed pull request plus automated checks for ordinary changes. None of this needs new organisational charts, though it needs trust and some tooling.

**Example 2: the retailer's freeze (scenario).** A retailer freezes all changes for six weeks before the year-end sales peak, because an outage then would be very costly. The freeze removes the changes it fears, but it also means that after the freeze there is a huge backlog, released in a rush in January when the team is tired. A DevOps-minded alternative keeps releasing small, reversible changes through the peak, with extra monitoring, and reserves a freeze for the riskiest categories only. The principle: avoid piling risk into one moment.

**Example 3: a public case, hedged.** The 2009 Flickr talk mentioned in section 4.6 is a widely cited early public account of a web company deploying many times a day through cooperation between its development and operations groups. We cite it as an example of the movement's origins; we make no claim about how any company works today.

**Example 4: the blame loop (scenario).** After a failed release, a company's review board concludes that "a developer did not follow the procedure" and requires retraining. Two months later a different developer makes the same mistake because the underlying gap (no automated check that configuration matches between environments) is still there. Operations is angry with development, and development hides future problems. Fixing the system rather than the person is a theme of lesson C10-L03.

## 7. Technical demonstration

The script below reproduces the numbers of sections 4.3 and 4.4 so you can change the assumptions and see the shape of the curve. It uses only the Python standard library, so it runs on Windows, macOS and Linux with Python 3.12 or newer.

Save this as `batch_risk.py` (any folder):

```python
"""Batch size, failure risk and diagnosis effort (illustrative model, C10-L01)."""
import random

P_FAIL = 0.02          # assumed chance that any one change is faulty (illustrative)
TRIALS = 100_000

def release_failure_probability(n, p=P_FAIL):
    """Chance that at least one of n independent changes is faulty: 1 - (1 - p)^n."""
    return 1 - (1 - p) ** n

def simulate(n, p=P_FAIL, trials=TRIALS, seed=1):
    rng = random.Random(seed)
    bad = sum(any(rng.random() < p for _ in range(n)) for _ in range(trials))
    return bad / trials

print(f"{'changes per release':>20} {'P(release has a defect)':>24} {'simulated':>10} {'suspects to search':>19}")
for n in (1, 5, 10, 25, 50):
    print(f"{n:>20} {release_failure_probability(n):>24.1%} {simulate(n):>10.1%} {n:>19}")

# Cost of delay: a feature worth 400 extra orders a week at 3.00 margin each (illustrative numbers)
weekly_value = 400 * 3.00
for weeks in (1, 6):
    print(f"Delaying the feature by {weeks} week(s) forgoes {weekly_value * weeks:,.0f} in margin")
```

Run it (Windows PowerShell, macOS or Linux terminal; on Windows you may need `py` instead of `python3`):

```bash
python3 batch_risk.py
```

Expected output (the simulated column can differ by a tenth of a percent if you change the seed):

```text
 changes per release  P(release has a defect)  simulated  suspects to search
                   1                     2.0%       2.0%                   1
                   5                     9.6%       9.6%                   5
                  10                    18.3%      18.3%                  10
                  25                    39.7%      39.7%                  25
                  50                    63.6%      63.7%                  50
Delaying the feature by 1 week(s) forgoes 1,200 in margin
Delaying the feature by 6 week(s) forgoes 7,200 in margin
```

What to notice and try:

- `release_failure_probability` is the formula `1 - (1 - p)^n`. The "simulated" column checks it by brute force, running 100,000 imaginary releases. Agreement of the two columns is the evidence that the formula is right.
- Change `P_FAIL` to 0.005. A release of 50 changes still has about a 22 percent chance of at least one defect. Even good changes add up.
- The model assumes independence and equal severity. Real teams can lower `p` with tests, which is a separate lever from batch size. Both matter.
- The last column is not computed from a formula: it is simply `n`, the number of suspects, to remind you that diagnosis cost rises with batch size.

**Common errors.** `python3: command not found` on Windows means you should try `py batch_risk.py` or `python batch_risk.py`. An `IndentationError` means the code was pasted with changed indentation; paste the block again as plain text.

## 8. Hands-on lab

This lesson has **no lab**. Its practical work is the diagnosis exercise in section 12, which is done on paper with the demonstration script as a helper. The first lab of the course, C10-LAB02, comes in the next lesson and asks you to map a value stream from a timestamp log.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| "We adopted DevOps" but lead time did not change | Tools were bought and practices were not; the queues and batches are the same | Measure lead time and batch size before and after; change the practice the measurement points to |
| A new "DevOps team" receives tickets from both sides | The silo moved rather than disappeared | Make the team serve product teams through self-service and shared goals, not through a ticket queue |
| Releases are less frequent after a bad outage | The organisation added gates and made batches larger | Do the opposite: shrink the batch, add automated checks, make rollback easy |
| Blaming the last person who touched the system | The review asks "who broke the rule" instead of "what let this happen" | Ask what made the error possible and what would have caught it earlier |
| Treating change approval as a pure delay | It does serve audit and risk needs | Keep the need, change the mechanism: automated, recorded checks and peer review |
| Using the 2 percent figure in a real risk estimate | The figure is a teaching assumption | Estimate real failure rates from your own deployment history (lesson C10-L09 shows how) |
| Quoting the DORA findings as proof that your own change will help | The reports describe correlations across many organisations | Use the findings as a hypothesis, then test it by measuring your own results |

**Debugging a claim you read.** When an article says "DevOps does X", ask three questions. Which practice exactly? What is the evidence, and for which kind of organisation? What is the claim's source, and is it a vendor with something to sell? This habit protects you from the myths in section 4.7.

## 10. Best practices

- **Start from the problem.** Before adopting any practice, write down the delay or failure it should fix, and how you will measure that.
- **Look at the whole flow.** The largest delay is rarely inside one team. Walk the path of one real change from request to customer and write down every wait.
- **Prefer small, frequent, reversible changes** over large careful ones.
- **Keep the safety needs and change the mechanism.** Audit, approval and risk control can be automated and made continuous.
- **Share goals and measures** between development and operations so nobody can win by making the other lose.
- **Be sceptical of slogans and tools.** A tool that supports a practice is good; a tool bought instead of a practice is not.
- **Cite evidence honestly.** Say "research reports an association" rather than "science proves".
- **Treat culture as behaviour.** The next lesson is about observable signs rather than posters and slogans.

## 11. Knowledge check

Answers are in `exercises/L01_answers.md`.

1. **(Multiple choice)** Which statement best describes why development and operations often conflict?
   a) developers are less skilled than operations engineers  b) they are rewarded for opposing outcomes, change versus stability  c) operations does not use computers  d) developers refuse to write documentation

2. **(Multiple choice)** A release contains 40 changes and fails. What is the most important diagnosis problem compared with a one-change release?
   a) the logs are encrypted  b) there are many more suspects and more good changes to roll back  c) the database is bigger  d) the failure is always security related

3. **(Conceptual)** Explain, in your own words, what the "wall of confusion" is and name two things that are lost when work crosses it.

4. **(Scenario)** A team says "we have no problem with big releases; we test them very thoroughly". Using the model in section 4.3 and the idea of feedback, explain two reasons the claim is incomplete.

5. **(Calculation)** Using the formula in section 4.3 with a 1 percent chance of a faulty change, what is the probability that a release of 30 changes contains at least one faulty change? Round to one decimal place of a percent. Show the working.

6. **(Calculation)** A feature earns 250 extra orders a week at a margin of 2.40 per order. The release process delays it by 7 weeks. How much margin is forgone, and what assumption does this calculation make?

7. **(Conceptual)** What does a traditional change advisory board optimise for, and what does DORA research report about the effect of external approval on delivery speed and failure rates? State how sure you can be.

8. **(Scenario)** A manager announces "we are doing DevOps: we created a DevOps team and bought a pipeline tool." Give three questions you would ask to find out whether anything has actually changed.

9. **(Conceptual)** Give two reasons why "DevOps means operations disappears" is a myth.

## 12. Practical assignment

**Scenario.** Read this short case and write a one-page diagnosis.

> *Harbor Books* is a fictional online bookshop with 25 developers and 8 operations engineers. Features take about two weeks to write. After that they wait for a quarterly release. A release contains around 120 changes. It is deployed over a weekend from a 40-page document. The last three releases each needed rollbacks, and the one before that was delayed by a month. The head of Development is measured on features delivered; the head of Operations on uptime. A manager proposes buying a new deployment tool for £150,000.

**Tasks.**

1. Identify at least **four** causes of slow or risky delivery in the case. For each, name the mechanism from this lesson (hand-offs, batch size, conflicting incentives, delay in feedback, manual process).
2. Using the formula in section 4.3 with a 1 percent per-change defect chance (state it as an assumption), compute the probability that a release of 120 changes has at least one defect. Then compute it for a monthly release of 40 and a weekly release of 10.
3. Explain in one paragraph whether the £150,000 tool is likely to solve the problem on its own, and what else is needed.
4. Recommend **three** changes in priority order. Each needs a measure of success.
5. Name one myth from section 4.7 that the manager's proposal suggests and explain why it is a myth.

**Acceptance criteria.** The diagnosis lists four distinct causes with a named mechanism each; the three probabilities are correct to one decimal place of a percent; the tool paragraph does not claim a certainty it cannot have; each recommendation has a measure; and the myth is identified correctly. Length: 400 to 700 words.

Hints are in `exercises/L01_hints.md` and a reference solution is in `exercises/L01_solution.md`; try the task before opening them.

## 13. Lesson summary

- Development is rewarded for change and operations for stability. Measured separately, the two groups can each win by making the other lose.
- Hand-offs, queues and lost information (the wall of confusion) make most of the elapsed time waiting, not working.
- Large batches carry more risk (`1 - (1 - p)^n`), are harder to diagnose and give feedback late. Small batches fix all three, but they are practical only when the release process is cheap, which means automation.
- Finished but unreleased software delivers no value, and the cost of delay is real even when nobody budgets for it.
- Traditional change management exists to prevent bad changes and to provide an audit trail. DORA research reports an association between heavyweight external approval and slower delivery without better stability; automated checks and peer review did better.
- DevOps grew from Agile, Lean manufacturing ideas and operations automation, with milestones such as the 2009 Flickr talk, DevOpsDays Ghent in 2009, *Continuous Delivery* (2010), *The Phoenix Project* (2013) and *Accelerate* (2018).
- DevOps is a set of practices and a culture, not a tool, a team name or a job title. SRE, platform engineering and DevSecOps are related ways of applying the same ideas.

**Next:** C10-L02 maps the path of one change through an organisation as a value stream and measures how much of its lead time is waiting.

## 14. Further learning

All optional.

- **DORA capabilities catalog and metrics** (DORA, Google Cloud): the research programme's list of practices linked to delivery performance, including streamlining change approval. https://dora.dev/capabilities/
- **Atlassian DevOps Guide** (Atlassian): a beginner-friendly overview of DevOps culture and the lifecycle; the content references the vendor's own tools. https://www.atlassian.com/devops
- **Continuous Delivery** (Jez Humble): a free summary site of the principles behind the book. https://continuousdelivery.com/
- **The Phoenix Project** (Gene Kim, Kevin Behr and George Spafford, IT Revolution): a paid novel that dramatises the problems in this lesson. https://itrevolution.com/product/the-phoenix-project/

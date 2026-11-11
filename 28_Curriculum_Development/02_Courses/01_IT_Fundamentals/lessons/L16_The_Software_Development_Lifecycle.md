---
id: C01-L16
course: C01
module: C01-M6
title: The software development lifecycle
level: foundation
type: concept
estimated_minutes: 90
prerequisites: [C01-L12]
environment: local
cost: "Free"
tools: ["A plain-text editor (Notepad, TextEdit in plain-text mode, or gedit)", "Python 3 (optional, only to repeat the demonstration in section 7)"]
diagrams: [C01-D13]
labs: []
deprecations: []
status: draft
last_reviewed: 2026-11-11
validated_on: null
---

# The software development lifecycle

## 1. Lesson introduction

In C01-L12 you ran `brewbase-mini` and added a `/hours` endpoint yourself. You decided what to build, wrote it, tried it, and it was "live" the moment you restarted the server. Nobody else was involved, and if it broke, only you noticed.

Now imagine the real Brewbase: a coffee-shop chain whose customers order from their phones while baristas work through a queue in fifty shops. The manager of one busy shop asks for something simple: "Customers keep asking how long their drink will take. Can the order page show an estimated wait time?" Between that sentence and a number appearing on thousands of phones, many things must happen. Someone has to decide exactly what "estimated wait time" means. Someone has to write the code. Someone has to check it gives sensible numbers and does not break ordering. Someone has to put it on the production servers without interrupting the morning rush, watch that it behaves, and fix it if it does not. Then the shops will say what they think, and the cycle starts again.

That sequence of activities, from an idea to running software and back to the next idea, is the **software development lifecycle (SDLC)**. Every organisation that builds software has one, whether it is written down or not. DevOps, the career this programme prepares you for, exists largely to make that lifecycle faster and safer, so you need to know its stages, the people involved at each one and where it usually goes wrong.

**The problem this lesson solves:** without a map of the lifecycle, job adverts and team conversations full of words like "sprint", "staging", "UAT", "change approval" and "release train" are noise. With the map, each word has a place, and you can see where an engineer like you adds value.

## 2. Prerequisites

- You can describe a client and a server and how a request travels between them (C01-L10).
- You have run, extended and broken `brewbase-mini`, so you know what "the code", "the server" and "a deployment" look like at small scale (C01-L12).
- Helpful but not required: you have used a to-do list or a sticky-note board to organise work.

**Self-check:**
1. In C01-L12, how did you know your new `/hours` endpoint worked? Would that check be enough if 10,000 customers depended on it?
2. If two people both changed the `brewbase-mini` server file on their own laptops, how would you combine their work?
3. Who would you tell if `brewbase-mini` stopped working at 7 a.m. on a Monday in a real coffee shop?

Keep your answers. Section 4 turns each of them into a stage of the lifecycle.

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** the stages of the SDLC from requirement to operation and feedback, and the output of each stage.
2. **Compare** waterfall, iterative and agile delivery (including Scrum and Kanban in outline) and **identify** when each is used.
3. **Write** a user story with testable acceptance criteria, and **name** the testing levels (unit, integration, end-to-end, user acceptance) that check it.
4. **Explain** the purpose of development, test, staging and production environments, and why they drift apart.
5. **Map** a Brewbase feature ("show estimated wait time") through each stage, naming who is involved and where handoffs slow it down.

## 4. Conceptual explanation

### 4.1 What a lifecycle is, and why "just write the code" is not enough

**Software** is a set of instructions plus its configuration and data (C01-L01, C01-L09). A **lifecycle** is the repeating sequence of stages a piece of work goes through. For software, the work starts as a need ("customers want to know how long they will wait") and ends as a change running in **production**, the environment real users rely on. Then it continues: running software must be operated, watched and improved, so the end of one change is the start of the next.

Writing code is one stage among nine, and in many teams it is not the longest. Ask an experienced engineer where time goes and you will often hear "waiting": for a decision, for a test environment, for an approval, for a release window. Knowing the stages lets you see those waits.

### 4.2 The nine stages

Different books and companies cut the lifecycle into five, seven or ten stages with different names. The names matter less than the activities. This programme uses nine:

| Stage | Question it answers | Typical output |
|---|---|---|
| **1. Plan** | What should we build, for whom, and why now? | Requirements, user stories, a priority order |
| **2. Design** | How will it work? What changes in which component? | Sketches, a short design note, an agreed API or data change |
| **3. Build** | Write it | Code, configuration and tests, committed to version control |
| **4. Test** | Does it do what was asked, and did it break anything? | Test results; defects sent back to build |
| **5. Release** | Is this version ready, and who agrees? | A numbered version, release notes, an approved change |
| **6. Deploy** | Put it where users can reach it | The new version running in staging, then production |
| **7. Operate** | Keep it running for users | Support answers, incident handling, routine maintenance |
| **8. Monitor** | Is it healthy? Is it used? | Metrics, logs, alerts, dashboards |
| **9. Feedback** | What did we learn? | New requests, bug reports, incident reviews, which feed **Plan** |

Two terms need care:

- A **requirement** is a statement of something the software must do ("show the wait time on the order page") or a quality it must have ("the order page must still load within two seconds"). The first kind is a **functional** requirement; the second, about speed, security, reliability and so on, is a **non-functional** requirement. Operations engineers care a great deal about the second kind.
- A **defect** (or bug) is a difference between what the software does and what it should do. Defects found in testing go back to build; defects found in production arrive through operate, monitor and feedback.

### 4.3 Requirements and user stories

Vague requirements are the most expensive mistake in the whole lifecycle, because everything later is built on them. "Show wait time" leaves dozens of questions open: in minutes or as a time of day? For every order or only when the queue is long? What if the estimate is wrong?

Many teams write requirements as **user stories**: one-sentence descriptions from the point of view of the person who benefits, in the form

> As a *who*, I want *what*, so that *why*.

For Brewbase:

> As a **customer who has just ordered**, I want **to see roughly how many minutes until my drink is ready**, so that **I can decide whether to wait in the shop or step outside**.

A story on its own is still a conversation starter, not a specification. It becomes testable when it has **acceptance criteria**: short, checkable statements that must all be true before the story counts as done. A common style is *Given* (the starting situation), *When* (the action), *Then* (the observable result):

1. **Given** 5 orders ahead of mine and 2 baristas on shift, **when** I open my order status page, **then** I see "Ready in about 9 minutes".
2. **Given** my order is already marked ready, **when** I open the page, **then** no estimate is shown.
3. **Given** the estimate cannot be calculated (for example, no barista is recorded on shift), **when** I open the page, **then** I see "Wait time unavailable" and ordering still works.
4. **Given** the busiest morning load seen last month, **when** the estimate is shown, **then** the order page still loads within 2 seconds.

Notice criterion 3: it describes what happens when something goes wrong. Criterion 4 is a non-functional requirement. Good acceptance criteria include both, and they are written *before* the code, so builders and testers aim at the same target.

A team keeps its stories in a **backlog**: an ordered list of everything it might work on, most valuable first. The person who orders the backlog is usually called the **product owner** or **product manager**.

### 4.4 Design

Design answers "how" before anyone spends days building. For a small change, design can be a ten-minute conversation and a sketch; for a large one, a written design document reviewed by other engineers. For the wait-time story, design decides things like:

- **Where the calculation lives.** In the `orders-api` (Node.js), which already knows the queue, rather than in the web front end.
- **The formula.** Orders ahead plus one, times average minutes per drink, divided by baristas on shift, rounded up to a whole minute.
- **What data is needed.** The number of baristas on shift is not stored anywhere yet, so a small database change is needed.
- **How the front end gets it.** A new field, `estimated_wait_minutes`, in the existing `GET /orders/{id}` JSON response (C01-L11).
- **Operational design.** How engineers will know if it misbehaves: a log line when the estimate cannot be calculated, and a metric counting how often that happens.

The last point is where operations engineers should be involved early. A feature that cannot be monitored will be hard to run.

### 4.5 Build, and version control as the team's shared memory

In the build stage, developers write the code, the configuration and the automated tests together. Every change is recorded in a **version control system**.

**Refresher (taught in depth in C09):** a version control system such as Git keeps the complete history of a set of files: who changed what, when and why. Developers work on separate **branches** (parallel lines of change), and a change is merged into the main line after another person has reviewed it in a **pull request** (also called a merge request). Because everything is recorded, the team can see exactly which change introduced a problem and return to any earlier version.

Version control is the team's shared memory. It answers your self-check question 2: you do not combine work by emailing files; you merge recorded changes. In DevOps teams, not only application code but also server configuration, infrastructure definitions and pipeline definitions live in version control, so the whole system can be rebuilt from it.

### 4.6 Testing levels

Testing checks two things: that the change does what was asked, and that it did not break anything that already worked (a broken old feature is called a **regression**). Tests are grouped into levels, from small and fast to large and slow:

| Level | What it checks | Wait-time example | Who usually writes or runs it |
|---|---|---|---|
| **Unit test** | One small piece of code (a function) on its own | `estimate_wait_minutes(5, 2)` returns 9 | Developer, automatically on every change |
| **Integration test** | Several pieces working together, such as code plus a real database or another service | `orders-api` reads the barista count from a test database and puts the estimate into the JSON response | Developer or tester, automatically |
| **End-to-end test** | A whole user journey through every component | A script places an order in the web page and checks the status page shows "Ready in about ..." | Tester or automation engineer |
| **User acceptance test (UAT)** | Whether real users or their representatives accept it as meeting the need | A shop manager tries it during a quiet hour on the staging site and says "yes, that's useful" | Business users, product owner |

There are many more unit tests than end-to-end tests in a healthy project, because unit tests take milliseconds and pinpoint the broken function, while end-to-end tests take minutes and break for many reasons. That shape (many small tests at the bottom, few large ones at the top) is often drawn as a **test pyramid**.

Testing also covers non-functional requirements: **performance tests** (criterion 4 above), **security tests** (C21) and accessibility checks. Automated tests are run by a **continuous integration (CI)** system on every change; designing those pipelines is Course C11.

### 4.7 Environments: dev, test, staging, production

An **environment** is a complete place where the software runs: servers (or VMs, or containers), configuration, a database, network settings. Teams keep several, so that mistakes are found where they cannot hurt customers:

| Environment | Purpose | Data | Who uses it |
|---|---|---|---|
| **Development (dev)** | Where a developer writes and tries code; often their own laptop or VM, as your C01-L05 VM is for you | Small, made-up | One developer |
| **Test (QA)** | Shared place where automated and manual tests run against combined changes | Made-up test data, reset often | Testers, CI system |
| **Staging (pre-production)** | A rehearsal: as close to production as the team can afford, for final checks, UAT and practising the deployment itself | Realistic, with personal data removed or masked (C01-L13) | Testers, product owner, operations |
| **Production (prod)** | The real thing that customers use | Real customer data | Customers; operations keeps it running |

Smaller teams may merge test and staging into one; large ones add more (performance testing, training, disaster recovery). The principle is the same: a change **moves forward** through environments, gaining confidence at each step, and the same version that passed staging is the one that reaches production. This is called **promotion**.

**Why environments drift.** **Drift** means environments that should be alike become different over time. Common causes:

- **Manual changes.** Someone fixes production by editing a setting directly on the server at 3 a.m. and never repeats it in staging.
- **Different versions.** Staging runs PostgreSQL 17 because nobody upgraded it when production moved to 18; or the operating system patches differ.
- **Different configuration.** Settings such as connection limits, memory sizes or feature switches have different values per environment, sometimes intentionally, sometimes by accident.
- **Different data.** Production has millions of orders and unusual characters in names; staging has 50 tidy test orders.
- **Different scale.** Production has six servers behind a load balancer; staging has one.

Drift is why "it worked in staging" is one of the most frustrating sentences in operations. The cures are taught later: describe environments as code so they are built identically (C13, C14), package software with its dependencies (C12), and keep the differences small and written down. The Twelve-Factor App guidance calls this keeping "dev/prod parity".

### 4.8 Release and deploy, and change approval

These two words are often used as if they were the same. They are related but different:

- **Deploy** means putting a version of the software onto an environment's servers so that it is running there.
- **Release** means making a version, or a feature, available to its users, and the decision that it is ready.

They can be separated. A team can deploy the wait-time code to production with the feature switched off, then release it to one shop by turning on a setting called a **feature flag**, and to all shops a week later. Separating them makes deployments small and routine and turns the risky moment ("customers see it") into a switch that can be turned off again.

A release usually has a **version number** (for example `orders-api 2.14.0`, using the semantic versioning scheme taught in C09) and **release notes** describing what changed.

**Change approval.** In most organisations a change to production must be approved, because production failures cost money and trust. How approval works varies widely:

| Change type | Example | Typical approval |
|---|---|---|
| **Standard** | A routine, low-risk change done the same way many times (adding a menu item, a monthly patch with a tested procedure) | Pre-approved; just recorded |
| **Normal** | A new feature such as wait time | Reviewed before it happens, by a peer or a **change advisory board (CAB)**: a group from development, operations, security and the business |
| **Emergency** | A fix for something already broken in production | Fast-tracked approval, reviewed afterwards |

A good change request answers: what is changing, why, when, what could go wrong, how we will know it worked, and how we will **roll back** (return to the previous version) if it did not. Many modern teams replace slow meeting-based approval with evidence gathered automatically: peer review in the pull request, all tests passing, and a deployment tool that records everything. The aim is the same (no unchecked change reaches production); the method is faster. IT service management of changes across a whole organisation is covered in C01-L17.

### 4.9 Operate, monitor and incidents

Once a change is live, the longest stage begins: operating it. Most software spends far more of its life running than being built. Operating includes answering support questions, applying patches, renewing certificates, scaling servers, restoring from backups, and handling incidents.

**Monitoring** collects measurements (metrics such as response time and error rate), records events (logs) and raises **alerts** when something crosses a threshold, so people find out about problems before customers complain. Course C25 teaches the tools.

An **incident** is an unplanned interruption or degradation of a service: the order page is down, or it loads in 20 seconds instead of 2. Incident handling, in outline:

1. **Detect:** an alert fires, or a user reports a problem.
2. **Respond:** the engineer **on call** (the person responsible for responding outside normal hours this week) acknowledges it and judges how severe it is.
3. **Mitigate:** stop the harm quickly, often by rolling back or turning off a feature flag, even before the cause is understood.
4. **Resolve:** find and fix the cause properly.
5. **Learn:** write a short incident review that focuses on what in the system allowed the problem, not on blaming a person. Its actions go into the backlog: this is one of the main routes by which **feedback** reaches **plan**.

You will practise this on a small scale in C01-L18 and write your first incident note; Course C22 teaches incident management in depth.

### 4.10 Delivery models: waterfall, iterative and agile

The stages are always there. What differs between organisations is **how much work passes through them at once** and **how often** the loop goes round.

**Waterfall (sequential, plan-driven).** All requirements for the whole project are gathered first, then the whole system is designed, then built, then tested, then delivered, each phase finishing before the next starts, often with a formal sign-off ("stage gate") between them. The name comes from the picture of work flowing down a staircase. The model is commonly traced to a 1970 paper by Winston Royce, which in fact warned of the risk of testing only at the end.

- *Strengths:* predictable scope, budget and documentation; suits work where requirements are fixed and well understood, change is very expensive, or regulators require each phase to be documented and signed off (for example, embedded software in medical devices, or a contract with a fixed specification).
- *Weaknesses:* users see nothing until the end; a misunderstood requirement is discovered months later, when it is costly to fix; it copes badly with change.

**Iterative and incremental.** The system is built in several passes. Each **iteration** goes round the full loop for part of the system and produces something that works (an **increment**), and what is learned shapes the next iteration. Many large projects mix the two: a plan-driven overall structure with iterative delivery inside it.

**Agile.** A family of approaches built on short iterations, close collaboration with users, working software as the main measure of progress, and welcoming changing requirements. The term comes from the *Manifesto for Agile Software Development* written by a group of practitioners in 2001. Two agile approaches you will meet everywhere:

- **Scrum** organises work into fixed-length **sprints** of one month or less (two weeks is common). A small team has three accountabilities: the **product owner** (orders the backlog), the **Scrum Master** (helps the team use Scrum well and removes obstacles) and the **developers** (everyone who builds the increment, including testers and engineers). Each sprint has planning at the start, a short **daily scrum** to coordinate, a **sprint review** to show the result to stakeholders, and a **retrospective** to improve how the team works. At the end of each sprint there should be a usable increment.
- **Kanban** has no fixed iterations. Work items flow across a board with columns such as *To do → In progress → Review → Done*. Its core practices are making all work visible on the board, **limiting work in progress (WIP)** (for example "no more than 3 cards in In progress"), and measuring and improving how smoothly work flows. Because new work can start whenever capacity frees up, Kanban suits teams with a steady stream of unplanned work, such as operations and support teams.

**When each is used:**

| Situation | Usually a good fit |
|---|---|
| Fixed, well-understood requirements; costly or regulated changes; contract with a fixed specification | Waterfall, or plan-driven with stage gates |
| Large system whose parts can be delivered and learned from one at a time | Iterative/incremental |
| Product teams whose users' needs are uncertain or changing (most web and mobile products, Brewbase) | Agile, often Scrum |
| Teams handling a continuous flow of varied requests and incidents (operations, platform, support) | Kanban |

Two warnings. First, "agile" is not "no planning" or "no documentation": agile teams plan constantly, just in smaller pieces. Second, a team that holds daily stand-ups but still releases once a year has adopted the vocabulary, not the short loop. What matters is how quickly an idea reaches users safely and how quickly the team learns from them.

### 4.11 Handoffs, and where DevOps fits

A **handoff** happens whenever work passes from one person or team to another: business analyst to developer, developer to tester, tester to operations. Each handoff costs something:

- **Waiting:** the work sits in a queue until the next team has time.
- **Lost context:** the next team does not know why decisions were made. The deployment notes say "run the migration" but not what to do if it fails.
- **Diluted responsibility:** each team optimises its own part. Developers are rewarded for shipping features, operations for keeping things stable, so each sees the other as the problem. The classic picture is developers "throwing code over the wall" to operations.

**Refresher (taught in depth in C10):** **DevOps** is a set of cultural practices and technical habits that bring development and operations together around a shared goal: delivering changes to users quickly *and* reliably. It shortens the SDLC loop by reducing handoffs (shared teams and shared responsibility), automating the repeatable stages (build, test, deploy, as CI/CD pipelines in C11), making environments reproducible (C12-C14), and feeding production evidence back into planning quickly (monitoring in C25, SRE practices in C22). DevOps does not replace the lifecycle; it changes how fast and how safely you can go round it.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| SDLC | The repeating stages from idea to running software and back: plan, design, build, test, release, deploy, operate, monitor, feedback | A specific method such as Scrum (one way of moving through the SDLC) |
| Requirement | Something the software must do (functional) or a quality it must have (non-functional) | A solution ("add a column"), which belongs in design |
| User story | "As a ..., I want ..., so that ..." description of a need, plus acceptance criteria | A task (a piece of technical work needed to deliver a story) |
| Acceptance criteria | Testable conditions that must all be true for a story to be done | Test cases (detailed steps that check the criteria) |
| Backlog | Ordered list of work the team may do | A bug list only |
| Unit / integration / end-to-end test | Tests of one function / several components together / a full user journey | Each other: the difference is scope |
| UAT | User acceptance testing: users confirm the change meets their need | QA testing by the engineering team |
| Environment | A complete place where software runs (servers, config, data) | A server (an environment usually has several) |
| Staging | Production-like environment for final checks and rehearsal | Test environment (less production-like) |
| Drift | Environments that should match becoming different over time | A bug in the code |
| Deploy | Put a version onto an environment's servers | Release (make it available to users) |
| Change approval / CAB | The check that a production change is understood, planned and allowed / the group that does it | A code review alone |
| Rollback | Returning to the previous working version | Fixing forward (deploying a new fix instead) |
| Incident | Unplanned interruption or degradation of a service | A defect (a defect may cause an incident, or never be noticed) |
| Waterfall / iterative / agile | Sequential phases / repeated passes over parts / short iterations with continuous user feedback | Tools (Jira, a board): methods are ways of working, not software |
| Scrum / Kanban | Agile framework with fixed sprints and set roles / flow-based method with visible work and WIP limits | Each other; many teams mix them |
| Handoff | Work passing between people or teams, with waiting and lost context | Collaboration (working on it together) |

## 5. Architecture and working principles

```mermaid
%% C01-D13 The software development lifecycle as a loop
flowchart LR
    PLAN["1 Plan<br/>requirements,<br/>user stories"] --> DESIGN["2 Design<br/>how it will work"]
    DESIGN --> BUILD["3 Build<br/>write code and<br/>configuration"]
    BUILD --> TEST["4 Test<br/>unit, integration,<br/>end-to-end, UAT"]
    TEST --> RELEASE["5 Release<br/>version, notes,<br/>change approval"]
    RELEASE --> DEPLOY["6 Deploy<br/>staging, then<br/>production"]
    DEPLOY --> OPERATE["7 Operate<br/>run, support,<br/>handle incidents"]
    OPERATE --> MONITOR["8 Monitor<br/>metrics, logs,<br/>alerts"]
    MONITOR --> FEEDBACK["9 Feedback<br/>users, data,<br/>incident reviews"]
    FEEDBACK --> PLAN
    TEST -. "defect found" .-> BUILD
    VCS[("Version control<br/>shared history of<br/>code and config")]
    VCS -.- BUILD
    VCS -.- TEST
    VCS -.- RELEASE
```

*Figure C01-D13: the software development lifecycle as a loop.*

1. **Plan** turns a need into prioritised, testable work: user stories with acceptance criteria in a backlog.
2. **Design** decides how the change will work and which components, data and monitoring it touches.
3. **Build** produces code, configuration and automated tests, all recorded in version control.
4. **Test** checks the change at several levels; a failed test sends the work back to build (the dashed arrow) rather than forward.
5. **Release** fixes a version, writes release notes and gets the change approved.
6. **Deploy** promotes that same version through staging to production.
7. **Operate** keeps it running for users and handles incidents.
8. **Monitor** measures health and use and raises alerts.
9. **Feedback** from users, data and incident reviews becomes new work in **plan**, and the loop starts again.

Version control sits beside the loop: build writes to it, and test and release read exactly the version that was recorded, so everyone works from the same history.

*Alt text: A loop of nine stages, plan, design, build, test, release, deploy, operate, monitor and feedback, with feedback leading back to plan. A dashed arrow returns from test to build when a defect is found, and version control is linked to build, test and release as the shared record of every change.*

### 5.1 Tracing "show estimated wait time" through the loop

Here is the whole Brewbase feature, stage by stage, with the people involved. (Job titles vary between companies; what matters is the responsibility.)

| Stage | What happens to the wait-time feature | Who is involved | Output |
|---|---|---|---|
| **Plan** | The shop manager's request reaches the product owner, who talks to baristas and customers, writes the user story and its four acceptance criteria, and places it near the top of the backlog | Shop manager, baristas, product owner | Story with acceptance criteria |
| **Design** | Developers and an operations engineer agree the formula, that `orders-api` calculates it, the new `estimated_wait_minutes` field, a new `baristas_on_shift` value stored per shop, and a log line plus a metric for "estimate unavailable". A designer sketches how it looks on the status page | Back-end and front-end developers, designer, operations/DevOps engineer | Short design note, API field agreed |
| **Build** | Developers write the calculation with unit tests, the database change, and the React display. Each change goes through a pull request reviewed by another developer | Developers, reviewers | Merged changes in version control |
| **Test** | The CI system runs unit and integration tests on every change; a tester runs an end-to-end check in the test environment and finds that the page shows "Ready in about 0 minutes" for already-finished orders, so it goes back to build. After the fix, the shop manager tries it in staging (UAT) | CI system, tester, shop manager | Passing tests, UAT sign-off |
| **Release** | The team tags `orders-api 2.14.0` and `web 3.6.0`, writes release notes, and records a normal change: deploy Tuesday 15:00 (a quiet time), feature flag off; rollback by redeploying the previous versions | Product owner, release or change approver, operations | Approved change, release notes |
| **Deploy** | The deployment pipeline promotes the same versions to staging, runs a quick check, then to production. The operations engineer turns the flag on for one pilot shop | Operations/DevOps engineer, pipeline | Feature live in one shop |
| **Operate** | Baristas at the pilot shop are told what customers will see. On day two the support desk receives a question: a customer saw "Wait time unavailable"; support finds no barista was signed in at opening time | Support desk, operations, shop staff | Answered tickets, a known issue |
| **Monitor** | Dashboards show the order page still loads in about the same time; the "estimate unavailable" metric is high only in the first 30 minutes of opening | Operations, developers | Evidence |
| **Feedback** | The pilot shop says estimates are usually a few minutes too optimistic when large group orders arrive. Two new stories enter the backlog: "use drink type in the estimate" and "remind staff to sign in at opening". After one more week the flag is turned on for all shops | Shop staff, product owner, whole team | New backlog items |

Look at the handoffs in that table: request to product owner, design to build, build to test (and back), release to deploy, deploy to operations, operations to support. In a slow organisation, each arrow might add days of waiting. In a team practising DevOps, the developers who built it are also involved in deploying and watching it, the tests and deployment are automated, and the feedback loop takes days rather than months.

## 6. Real-world engineering examples

These are illustrative scenarios, not descriptions of particular companies.

**A plan-driven project that fits.** A company is writing software for an airport baggage-handling system to a contract with a fixed specification, independent safety review and a go-live date set years in advance. Requirements are signed off before design, each phase is documented, and testing includes formal acceptance against every numbered requirement. Change is possible but goes through a formal process because each change triggers new safety analysis. The team uses short internal iterations to build, but the overall project is plan-driven, and that is the right choice for its constraints.

**"It worked in staging."** A retail team deploys a new search feature on Friday afternoon. It passed every test in staging. In production, search is slow and then times out. The incident review finds three kinds of drift: production's database had 40 times more products than staging; a database index existed in staging because a developer had added it by hand during testing, but not in production; and production's connection-pool size was configured differently. The fixes go into the backlog: create the index with a versioned migration, load staging with realistic (masked) data volumes, and keep all environment settings in version control with differences listed explicitly. They also stop deploying on Friday afternoons when few people are around to help.

**An operations team on Kanban.** A platform team receives a steady stream of requests ("new test database", "open a firewall port", "why is this server full?") plus incidents. Two-week sprints never worked because half the sprint plan was overturned by urgent work. They move to a Kanban board with columns *Requested → In progress (WIP limit 4) → Waiting for requester → Done*, a separate lane for incidents, and a weekly look at how long items take. The WIP limit makes them finish work before starting more, and the board shows managers where requests are stuck, usually in "waiting for requester". After a few months they automate the three most common request types, the kind of improvement Course C23 calls platform engineering.

## 7. Technical demonstration

This lesson is mainly conceptual, but one stage is easy to see for yourself on your own computer: a **unit test** catching a defect before it reaches anyone. The example is the wait-time calculation from the Brewbase story, written in Python. (Python is optional here; if you don't have it yet, read along. It is installed properly in C05.)

**Tested on:** Windows 11 with Python 3.13 (works the same on macOS and Linux with Python 3.10 or later).

Create a folder called `wait-time-demo` and, in a plain-text editor, save this as `wait_time.py`:

```python
import math


def estimate_wait_minutes(orders_ahead, baristas_on_shift, minutes_per_drink=3):
    """Estimated minutes until a new order is ready, rounded up."""
    if baristas_on_shift < 1:
        raise ValueError("at least one barista must be on shift")
    drinks_to_make = orders_ahead + 1          # the orders ahead, plus yours
    return math.ceil(drinks_to_make * minutes_per_drink / baristas_on_shift)
```

This is the design decision from section 4.4 turned into code: orders ahead plus one, times 3 minutes per drink, divided by baristas on shift, rounded **up** (`math.ceil`) so the estimate errs on the side of "a bit longer". It refuses to calculate with no baristas, which matches acceptance criterion 3.

Now save the tests as `test_wait_time.py` in the same folder. Each test is one acceptance criterion or edge case written as code:

```python
import unittest

from wait_time import estimate_wait_minutes


class EstimateWaitTests(unittest.TestCase):
    def test_empty_queue_one_barista(self):
        self.assertEqual(estimate_wait_minutes(0, 1), 3)

    def test_busy_queue_two_baristas(self):
        self.assertEqual(estimate_wait_minutes(5, 2), 9)

    def test_rounds_up_to_whole_minutes(self):
        self.assertEqual(estimate_wait_minutes(2, 2), 5)

    def test_no_baristas_is_an_error(self):
        with self.assertRaises(ValueError):
            estimate_wait_minutes(3, 0)


if __name__ == "__main__":
    unittest.main()
```

Run the tests from a terminal opened in that folder (Windows: `py`; macOS/Linux: `python3`). `-m unittest` runs Python's built-in test runner; `-v` (verbose) lists each test by name.

```bash
python3 -m unittest -v test_wait_time
```

```text
test_busy_queue_two_baristas (test_wait_time.EstimateWaitTests.test_busy_queue_two_baristas) ... ok
test_empty_queue_one_barista (test_wait_time.EstimateWaitTests.test_empty_queue_one_barista) ... ok
test_no_baristas_is_an_error (test_wait_time.EstimateWaitTests.test_no_baristas_is_an_error) ... ok
test_rounds_up_to_whole_minutes (test_wait_time.EstimateWaitTests.test_rounds_up_to_whole_minutes) ... ok

----------------------------------------------------------------------
Ran 4 tests in 0.001s

OK
```

The time (0.001s here) will differ on your machine. The numbers in the tests come from the formula: (5 + 1) × 3 ÷ 2 = 9 exactly; (2 + 1) × 3 ÷ 2 = 4.5, rounded up to 5.

**Now introduce a defect,** as a developer might when "tidying up". In `wait_time.py`, replace `math.ceil(` with `round(` and run the tests again without `-v`:

```text
...F
======================================================================
FAIL: test_rounds_up_to_whole_minutes (test_wait_time.EstimateWaitTests.test_rounds_up_to_whole_minutes)
----------------------------------------------------------------------
Traceback (most recent call last):
  File ".../wait-time-demo/test_wait_time.py", line 14, in test_rounds_up_to_whole_minutes
    self.assertEqual(estimate_wait_minutes(2, 2), 5)
    ~~~~~~~~~~~~~~~~^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
AssertionError: 4 != 5

----------------------------------------------------------------------
Ran 4 tests in 0.009s

FAILED (failures=1)
```

(The file path is shortened here; yours shows your full folder path. Older Python versions do not print the `~~~^^^` marker line.)

**What to notice:**
- Each dot in `...F` is a passing test; `F` is a failure. The report names the failing test, the line, and the values: the function returned 4, the test expected 5.
- Python's `round(4.5)` gives 4, because it rounds exact halves to the nearest even number. Nobody would spot that by trying the page once with a short queue, but the unit test catches it in milliseconds. In a real team, the CI system runs these tests on every pull request (C11), so this defect would be sent back to build before a reviewer even looked at it.
- The test file is the acceptance criteria in executable form. That is why well-run teams write criteria first: they become the tests.

Change `round(` back to `math.ceil(` and confirm all four tests pass again.

**Common errors:** `ModuleNotFoundError: No module named 'wait_time'` means the terminal is not in the folder containing both files, or the file was saved as `wait_time.py.txt` (on Windows, choose "All files" in Notepad's save dialog). `Ran 0 tests` means the test file name does not start with `test` or the methods do not start with `test_`. `NameError: name 'math' is not defined` means the `import math` line is missing.

## 8. Hands-on lab

This lesson has no separate lab folder. Instead, do this short desk exercise on your own computer; it practises the planning side of the lifecycle that the rest of the programme assumes.

- **Objective:** turn a vague request into a user story with testable acceptance criteria, and run it across a small Kanban board with a WIP limit.
- **Environment and cost:** your own computer and a plain-text editor; free; about 20 minutes.
- **Prerequisites and tools:** sections 4.3, 4.6 and 4.10 of this lesson; any plain-text editor.

**Steps**

1. Create a folder `c01-l16` and in it a file `board.md`.
2. The request: *"Baristas want to mark a menu item as sold out so customers stop ordering it."* In `board.md`, write one user story in the "As a ..., I want ..., so that ..." form. Decide whose story it is (the barista's or the customer's) and say why in one line.
3. Under the story, write at least three acceptance criteria in Given/When/Then form. Include one about what the customer sees, one about the item becoming available again, and one about failure (for example, the barista marks an item sold out while a customer is checking out).
4. Below that, write a Kanban board as four headings, `To do`, `In progress (WIP limit 2)`, `Review`, `Done`, and split the story into at least five small tasks (for example: add a `sold_out` value to menu items, API change, barista button, customer display, tests, release note). Put all tasks under `To do`.
5. "Work" the board: move tasks one at a time by cutting and pasting them. Never put more than two tasks under `In progress`. Each time you move one, add a dated line at the bottom such as `day 1: API change -> Review`.
6. For each acceptance criterion, write which testing level (unit, integration, end-to-end, UAT) would check it best.
7. Finally, write which environments the change passes through before customers see it, and one way staging might differ from production for this feature.

**Validation:** your work is complete when

- [ ] the story names a user, a need and a benefit;
- [ ] every acceptance criterion could be checked by someone else with a clear yes/no, with no words like "fast" or "nice" left undefined;
- [ ] the move log never shows more than two tasks in `In progress` at once;
- [ ] every criterion has a testing level, and the environments are listed in order ending with production.

Compare your criteria with the wait-time examples in section 4.3; they follow the same pattern.

**Troubleshooting:** if your criteria keep sounding like tasks ("add a column"), ask "what would a user see or be able to do?"; tasks go on the board, criteria describe results. If one task seems to need everything else first, it is too big: split it.

**Cleanup:** move `board.md` into your lab notebook folder (it is a useful portfolio note) or delete the `c01-l16` folder. If you did section 7, you can delete `wait-time-demo` too.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| A finished feature "isn't what we asked for" | Requirement was vague; no acceptance criteria agreed before building | Write user stories with Given/When/Then criteria and review them with the requester before design |
| "It worked in staging" but fails in production | Environment drift: different versions, configuration, data volume or manual changes | Compare versions and settings between environments; keep configuration in version control; rebuild environments from code (C13, C14) |
| A small change takes weeks to reach users | Work waits in queues between teams; large batched releases; slow manual approvals | Make changes smaller; automate tests and deployments; use pre-approved standard changes for routine work |
| A deployment breaks production and nobody knows how to undo it | No rollback plan in the change request | Every change records how to roll back; practise rollbacks in staging |
| Tests pass but users find obvious bugs | Only unit tests, no integration or end-to-end tests; or tests don't reflect acceptance criteria | Add a few tests at higher levels for the key journeys; derive tests from the criteria |
| End-to-end test suite takes hours and fails randomly | Too many large tests, too few unit tests | Push checks down to unit and integration level; keep end-to-end tests for the essential journeys |
| The team's board shows 15 items "in progress" and few done | No WIP limit; people start new work when blocked | Set and respect a WIP limit; help unblock existing work before starting more |
| A production bug fix is lost in the next release | Someone fixed production by hand and never put the fix in version control | Every change, including emergency fixes, goes through version control, even if approval is retrospective |
| An incident review turns into finding who to blame | Culture treats errors as personal failure | Run blameless reviews: ask what in the system made the mistake possible and how to prevent it |

**Security mistakes to avoid from day one:** copying real customer data into dev or test environments (mask or generate it; C01-L13 covers personal data); storing passwords in code that goes into version control (C11 and C21 cover secrets properly); and skipping review for "small" production changes.

## 10. Best practices

- **Write acceptance criteria before code.** They align the product owner, developer and tester, and they become tests.
- **Make changes small.** A small change is easier to review, test, deploy, and roll back. Teams that deploy small changes often generally have fewer and shorter incidents than teams that bundle months of work into one release.
- **Promote the same build.** Build a version once, and move that exact version from test to staging to production. Rebuilding for each environment invites drift.
- **Keep everything in version control:** code, tests, configuration, infrastructure definitions and deployment scripts.
- **Automate the repeatable stages** (build, test, deploy) so people spend their time on design, review and learning, not on manual steps.
- **Separate deploy from release** with feature flags when the risk is high, and always have a rollback plan.
- **Involve operations early.** Monitoring, logging, capacity and rollback are design questions, not afterthoughts.
- **Close the loop.** Turn incident reviews and user feedback into backlog items, or the same problems return.

## 11. Knowledge check

1. **(Multiple choice)** Which environment should be the closest copy of production, used for final checks and rehearsing the deployment?
   a) Development b) Test c) Staging d) A developer's laptop
2. **(Multiple choice)** A test calls one function, `estimate_wait_minutes(5, 2)`, and checks that it returns 9, without a database or network. What level of test is this?
   a) Unit b) Integration c) End-to-end d) User acceptance
3. **(Multiple choice)** Which practice is most characteristic of Kanban?
   a) Fixed two-week sprints b) A limit on work in progress c) A formal sign-off between phases d) Gathering all requirements before design
4. **(Conceptual)** Explain the difference between *deploying* and *releasing* a feature, and give one reason a team might deploy without releasing.
5. **(Practical)** Rewrite this requirement as a user story with two testable acceptance criteria: "The Brewbase menu page should be faster."
6. **(Scenario)** A firm is building control software for a hospital infusion pump. Requirements are fixed by a contract and a regulator must see documented evidence that each phase was completed and reviewed. Which delivery model fits best, and why? What is its main risk?
7. **(Scenario)** A change to `orders-api` passed every test in staging but fails in production with database timeouts. Give three likely kinds of environment drift to investigate and how you would check each.
8. **(Scenario)** In the wait-time trace in section 5.1, list every handoff between people or teams, and say which two you would try to remove or shorten first, and how.

Answers with explanations: [`../exercises/L16_answers.md`](../exercises/L16_answers.md)

## 12. Practical assignment

**Plan a Brewbase feature end to end.** Brewbase wants to show **allergen information** (for example milk, nuts, gluten) for every item on the customer menu. Shop managers will enter allergens for each item in an admin page. A wrong or missing allergen is a safety issue for customers.

Produce a short plan (one text or Markdown file, 1-2 pages) with:

1. **Two user stories**, one for a customer and one for a shop manager, each with at least three Given/When/Then acceptance criteria. At least one criterion must cover a failure or missing-data case, and at least one must be non-functional.
2. **A stage table** covering all nine SDLC stages for this feature: what happens, who is involved, and the output of each stage.
3. **A test plan** with at least one specific test at each of the four testing levels, each linked to an acceptance criterion.
4. **An environment and release plan:** the environments the change passes through, one realistic way staging could drift from production for this feature, the change type (standard, normal or emergency) with justification, and a rollback plan.
5. **A delivery-model choice:** would you run this work with Scrum, Kanban or a plan-driven approach? Justify in three to five sentences, considering that allergen data is safety-related.

**Acceptance criteria:**
- Every acceptance criterion is checkable with a yes/no by someone who did not write it.
- All nine stages appear in order, each with at least one named role.
- Each of the four testing levels has a concrete test, not just the level's name.
- The rollback plan says what is restored and how you would know it worked.
- The delivery-model justification refers to at least one property of this feature (for example, safety, uncertainty, size).

Hints (open only after a real attempt): [`../exercises/L16_hints.md`](../exercises/L16_hints.md) · Reference solution (open last): [`../exercises/L16_solution.md`](../exercises/L16_solution.md)

## 13. Lesson summary

- The **SDLC** is a loop: plan, design, build, test, release, deploy, operate, monitor, feedback, and back to plan. Most software spends most of its life in operate and monitor.
- Good work starts with clear **requirements**: **user stories** with testable **acceptance criteria**, including failure cases and non-functional needs.
- **Version control** is the team's shared memory for code, configuration and infrastructure (C09).
- Tests come in levels: **unit**, **integration**, **end-to-end** and **user acceptance**; many small fast tests, a few large slow ones.
- **Dev, test, staging and production** environments let changes gain confidence before reaching users; **drift** between them causes "it worked in staging" failures.
- **Deploy** puts a version on servers; **release** makes it available to users. Production changes need **approval** and a **rollback** plan.
- **Waterfall** suits fixed, regulated requirements; **iterative** and **agile** (Scrum's sprints, Kanban's WIP-limited flow) suit uncertain, changing needs.
- **Handoffs** add waiting and lose context. **DevOps** shortens and automates the loop and shares responsibility for running software (C10, C11).

## 14. Further learning

Optional. Our lesson is complete without these.

- [Atlassian DevOps Guide](https://www.atlassian.com/devops) (Atlassian): readable guides to the DevOps lifecycle, agile practices and incident management. Vendor content that mentions its own tools.
- [The Twelve-Factor App](https://12factor.net/) (Adam Wiggins (Heroku); community-maintained): read factor X, "Dev/prod parity", for a short argument about keeping environments alike.
- [Cloud Native Glossary](https://glossary.cncf.io/) (Cloud Native Computing Foundation): plain-language definitions of DevOps, continuous delivery and related terms you will meet next.

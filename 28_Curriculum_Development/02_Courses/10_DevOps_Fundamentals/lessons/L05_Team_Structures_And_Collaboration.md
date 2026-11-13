---
id: C10-L05
course: C10
module: C10-M2
title: Team structures and collaboration
level: intermediate
type: mixed
estimated_minutes: 120
prerequisites: [C10-L04]
environment: local
cost: "Free"
tools: ["Python 3.8 or newer (examples recorded with CPython 3.13.17)", "Bash (Git Bash on Windows)", "A text editor"]
diagrams: [C10-D05]
labs: [C10-LAB05]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Team structures and collaboration

## 1. Lesson introduction

At 20:36 on a Friday, checkout stops working in a coffee-shop chain's ordering system. Customers cannot pay by card. The cause is a database change that locked the main orders table. It takes 185 minutes to recover. Nothing about the change was exotic. What was exotic was the amount of time spent finding the right person: the developers who wrote the change could not see production; the operations engineer who ran it did not know what it did; the database engineer who could have diagnosed it had never been told it was happening, and was reached through a queue that is staffed in business hours only. When it was all over, four teams emailed leadership, each naming a different team as the cause.

That story, which you will investigate in the lab, is not mainly about a bad script. It is about **how the organisation was shaped**. The shape decided who could see, who could decide and who could act, and so it decided how long the outage lasted. DevOps began as an attempt to fix exactly this: to rearrange people, responsibilities and communication so that the team that changes a system can also see it, run it and fix it.

This lesson gives you the vocabulary and the reasoning tools. You will meet **Conway's law**, which links the structure of an organisation to the structure of the systems it builds. You will learn the four team types and three interaction modes of the Team Topologies approach, the idea of **cognitive load** as a limit on what a team can own, and the common models for splitting work between development and operations. You will see why a separate "DevOps team" is usually an anti-pattern, what shared on-call needs before it is fair, how chat can help or hurt during an incident, and how a platform team can work as a product team. Finally you will use these tools to diagnose a collaboration breakdown from an incident timeline.

**The problem this lesson solves:** teams rarely fail because individuals are careless. They fail because the structure makes the right action slow, invisible or impossible. If you can read a structure and predict its effects, you can recommend changes that last longer than any reminder to "communicate better".

## 2. Prerequisites

- C10-L04: flow, feedback loops and blameless review. This lesson applies them to team design.
- C10-L03: CALMS and generative culture. Structure and culture reinforce each other.
- Comfort reading a table of timestamps and subtracting times.
- Python 3.8 or newer and a Bash shell for the demonstration and lab (no installation beyond that).

**Self-check:**

1. What is a feedback loop in delivery? (A path from an action to information about its result, such as a test failing within minutes of a commit, or a customer complaint arriving days after a release.)
2. What does "blameless" mean in a review? (The review looks for the conditions that made a mistake likely, instead of looking for a person to hold responsible.)
3. What is a hand-off? (A point where work or information moves from one person or team to another and waits to be accepted.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain Conway's law and predict how a team structure will shape a system's architecture.
2. Compare stream-aligned, platform, enabling and complicated-subsystem teams and their interaction modes.
3. Evaluate common DevOps team models, including the separate "DevOps team" anti-pattern and embedded SRE.
4. Diagnose a collaboration breakdown from an incident timeline and recommend structural and practice changes.

## 4. Conceptual explanation

### 4.1 Conway's law and the inverse Conway manoeuvre

In 1968 the programmer Melvin Conway published a short paper, "How do committees invent?". Its central claim, later nicknamed **Conway's law**, can be put in one sentence of our own: *the systems an organisation designs tend to mirror the communication structure of that organisation.*

The reasoning is simple. Two parts of a system can only be designed to fit together if the people building them talk to each other. If two teams do not talk, their parts will meet at a thin, stable, well-documented boundary, or at a clumsy, accidental one. If three teams exist, the system tends to have three major parts. The structure of the system is, in effect, a map of who talks to whom.

Consider Brewbase. Suppose the company has a front-end team, a back-end team, a database team and a testing team. A single change to "add a pickup time to an order" now needs the front end to show a time, the back end to accept it, the database to store it and testing to verify it. The feature crosses four teams, so it needs four hand-offs, four queues and four sets of priorities. The architecture will drift toward layers (a UI layer, a service layer, a data layer) because those are the boundaries along which the teams are cut, even though customers care about the vertical slice "ordering".

Now reverse the logic. If you want a system with a clean boundary between "ordering" and "inventory", you should create an ordering team and an inventory team, each owning everything for its part, and give them a deliberate way to communicate. Choosing the team structure first, in order to get the architecture you want, is called the **inverse Conway manoeuvre**. It is a manoeuvre, not a law: it does not guarantee anything, and reorganising people is expensive. But it turns the observation into a design tool.

Two cautions keep this honest.

- **Conway's law is a tendency, not a physical law.** Strong architecture practices, good interfaces and deliberate effort can push against it. Treat it as a strong prior: when a system's shape puzzles you, look at the organisation chart.
- **Communication structure is not the same as the org chart.** Who actually talks to whom (and who waits on whom through tickets) is the real structure. A formal chart showing one team may hide a de facto division if the members never speak.

For delivery, the practical lesson is that **hand-offs between teams are where lead time and risk accumulate**. Each boundary adds a wait (the work sits in a queue until someone picks it up), a loss of context (the receiver knows less than the sender), and a divergence of goals (the receiver is measured on something else). You saw these in C10-L01 and C10-L02 as the wall of confusion; Conway's law explains why the wall rebuilds itself in the system's architecture.

### 4.2 Cognitive load as a design constraint

If the answer were just "give every team full ownership of everything", teams would drown. A team has a limited capacity to understand, build and operate things. **Cognitive load** is the total mental effort a team must spend to do its job. The Team Topologies authors, Matthew Skelton and Manuel Pais, borrow a distinction from learning research and describe three kinds:

| Kind | What it is | Example for a Brewbase ordering team | What to do about it |
|---|---|---|---|
| Intrinsic | Effort inherent to the task itself | How orders, discounts and payment states work | Keep: this is the team's real work; train for it |
| Extraneous | Effort that does not relate to the problem the team is solving | How to hand-build a production server, a 23-step release runbook, three different logging formats | Remove: automate it, or provide it as a platform |
| Germane | Effort of learning and building skill that helps the team do better in future | Understanding why the checkout slows down under load | Protect time for it |

The design rule is: **a team's responsibilities should fit within its cognitive capacity**. If a team owns orders-api, a message queue, a database, its pipeline, its Kubernetes manifests, its monitoring stack and its compliance evidence, it will do some of these badly or not at all. Two responses are possible. You can reduce the scope of what the team owns, or you can make the extraneous work cheaper by providing services that the team consumes without having to understand their internals (the job of a platform team, sections 4.3 and 4.8).

Cognitive load is also why "you build it, you run it" is not an unconditional instruction. It works when the team has enough support, tooling and time to run what it builds. Without those, it becomes "you build it, you run it, and you also do everything else", and people burn out.

### 4.3 The four team types

Team Topologies proposes that most software organisations need only four fundamental kinds of team. Naming them gives you a precise vocabulary for conversations that otherwise stay vague. The vocabulary below is the approach's own; this lesson explains it in its own words and examples.

**Stream-aligned team.** A team aligned to a continuous flow of work tied to a business domain or a type of customer, able to deliver changes in that flow without waiting for other teams. It is the main team type; the others exist to help stream-aligned teams go faster. At Brewbase: an *ordering team* that owns orders-api from idea to production and the support of it; an *inventory team* that owns inventory-api and the worker; a *storefront team* that owns the web front end and the barista board. A stream-aligned team has the skills to design, build, test, release, operate and improve its part of the system, and the authority to decide how.

**Platform team.** A team that provides internal services (a deployment pipeline, environments, observability, a way to run a container) that stream-aligned teams use in order to reduce their cognitive load. The platform's customers are the other teams, and the platform is judged by whether they get faster and safer, not by how clever it is. At Brewbase: the team that maintains the shared pipeline templates, the staging and production clusters, the logging and alerting stack, and the documented "golden path" for creating a new service. (C23 covers platform engineering in depth.)

**Enabling team.** A team of specialists that helps stream-aligned teams acquire a capability they lack, then moves on. An enabling team for testing, security or release practice does not do the work for others; it coaches until the other team is self-sufficient. At Brewbase: a small group that spends six weeks with the ordering team introducing contract tests and trunk-based development, then rotates to the storefront team.

**Complicated-subsystem team.** A team that owns a part of the system that needs rare, deep expertise, so that the stream-aligned teams do not each have to acquire it. The subsystem is "complicated" in the sense of requiring specialist knowledge such as signal processing or a fraud-scoring model, not just being large. Brewbase might one day have a small team that owns a fraud-scoring engine consumed by orders-api. Many organisations have none, and the authors suggest being sparing: an internal component needs a specialist team only if the specialist knowledge is genuinely scarce.

The pattern in these four is that **three of them exist to reduce the load on the fourth**. The diagram in section 5 shows how they relate. A reorganisation that creates a fifth kind, for example a "release team" that takes over deployments from every stream, is usually creating a new hand-off boundary, which is the thing DevOps tries to remove.

### 4.4 The three interaction modes

Teams must work together. Team Topologies names three ways of doing so, and the key idea is that a team pair should use **one mode on purpose, for a stated period**, instead of drifting into undefined chatter.

| Mode | What it means | When it fits | Cost |
|---|---|---|---|
| Collaboration | Two teams work closely together on a shared problem, with shared goals and blurred boundaries | Discovering something new, such as a first version of a new service or an unclear boundary | High: it uses much of both teams' attention, and it spreads responsibility, so keep it short and time-boxed |
| X-as-a-Service | One team provides something that another consumes with minimal collaboration, through a clear interface and documentation | A stable need that many teams share: the pipeline, the logging service, a library | Low for the consumer; the provider must treat the service like a product |
| Facilitating | One team helps another learn or adopt something, by coaching, pairing and removing obstacles | An enabling team introducing a practice; a temporary gap in skills | Medium, and it should end when the capability exists |

Look at the Brewbase picture in the diagram. The three stream-aligned teams consume the platform *as a service*: they do not file tickets to get a deployment pipeline, they use one. The enabling team *facilitates* the inventory team for a few weeks. The ordering and storefront teams *collaborate* while they design the new pickup-time feature, then return to a service interface once the boundary is clear. Fraud scoring is delivered *as a service* to orders-api.

The mode tells you what to expect. If two teams are meant to be in X-as-a-Service mode but you see constant meetings and shared tickets, the interface is not good enough (or the provider is not behaving as a product team). If two teams are meant to collaborate but they communicate only through tickets, the work will stall.

### 4.5 DevOps team models

"We want to do DevOps" can lead to very different structures. The most commonly described models, and what each one is good and bad at, are below. Real organisations mix them; the point is to recognise the pattern.

**Model 1: Dev and ops collaboration.** Separate development and operations teams remain, but with shared goals, shared tooling, joint planning and operations involved from the start. This is the smallest change from the traditional structure. It works where the teams build trust and genuinely share goals. It tends to fail where the incentives remain opposed (developers measured on features, operations on stability) and collaboration depends on the goodwill of individuals. The hand-offs still exist; they are just friendlier.

**Model 2: Embedded operations expertise.** Operations engineers join stream-aligned teams, or developers take on operational duties, so the team has both skills. This removes hand-offs inside the stream and is close to "you build it, you run it". Its risks are inconsistency (every team runs things differently) and isolation of the embedded person, which is why it works best with a platform that supplies the common tools.

**Model 3: SRE team.** A site reliability engineering team, a model from Google, takes responsibility for the reliability of a service, usually through explicit service level objectives, error budgets and a limit on repetitive operational work (C22 covers this in depth). A common arrangement is that the SRE team supports services that meet standards, and hands back responsibility to the developers if the service does not. Google describes the relationship with the phrase "class SRE implements interface DevOps": DevOps states a set of principles; SRE is one concrete implementation of them. SRE can be centralised, or embedded with a service.

**Model 4: Platform team.** A team builds and runs the internal platform that stream-aligned teams use to deploy and operate their own services (section 4.8). The stream-aligned teams keep ownership of their services; the platform removes the extraneous load.

**Model 5: The "DevOps team".** A new team is created and named "DevOps", sits between development and operations, and owns the pipelines, the deployments or the cloud account. In small doses, as a temporary team that builds the first pipeline and then hands it over, it can help. As a permanent middle layer it is usually an **anti-pattern**.

### 4.6 Anti-pattern: the DevOps silo

The reason a separate DevOps team goes wrong is predictable from Conway's law. Take the Brewbase teams and add a DevOps team that "does deployments":

- Developers still write code and throw it to the DevOps team. The wall has moved; it did not disappear. There are now three groups to coordinate instead of two.
- The DevOps team becomes a bottleneck. Every team that wants a pipeline change files a ticket and waits, which reproduces the queue DevOps was meant to remove.
- Developers stop learning how their software runs, because "that is the DevOps team's job". Ownership of operations moves away from the people who could prevent the problems.
- The DevOps team is measured on tickets closed or stability, not on delivery flow for the streams, so its incentives are no better than those of the old operations team.

Signs that you have a DevOps silo: "DevOps" appears as a job title on a team of people who only receive tickets; developers say "ask the DevOps team" about their own service's behaviour in production; the team's backlog has weeks of waiting requests; the stream-aligned teams cannot release without that team.

What to do: have the team turn into a **platform team** with a product mindset (self-service, documentation, customers) or into an **enabling team** that coaches and leaves, and move deployment and runtime ownership back into the stream-aligned teams. Remember the test: *does this team reduce the number of hand-offs on the path to production, or add one?*

### 4.7 Shared on-call and its preconditions

"You build it, you run it" means the team that writes a service takes part in its on-call rota. The reason is feedback: a developer who is woken at 3am by a flaw in their own code has a strong incentive, and a precise view, to fix its cause. But on-call can also be a harm. Before asking developers to share on-call, check that these preconditions hold:

1. **The service is operable.** There are dashboards, alerts that point to symptoms customers feel, and a runbook for the likely failures. If the first step of an incident is "read the code", the rota is not ready.
2. **Alerts are actionable.** Every page needs a person to do something. A rota that wakes people for noise teaches them to ignore pages.
3. **There is access.** The on-call engineer must be able to see production state and perform the common recovery actions (restart, roll back, scale, toggle a feature flag). In the lab's story, the developers could not see production at all.
4. **There is a support path.** A secondary on-call, a clear escalation route to specialists (for example the database team), and an incident commander role for serious events.
5. **The load is fair and humane.** A rota with enough people so that nobody is on call too often; time off after a night of incidents; compensation or time back according to local policy and law.
6. **Management accepts the trade-off.** When a service pages constantly, the team gets time to fix the cause rather than being told to cope.

On-call that lacks these is not "shared ownership"; it is shared blame at night.

### 4.8 ChatOps and incident communication

During an incident, communication is part of the system. **ChatOps** means doing operational work through a shared chat channel, often with a bot that runs commands and posts the results (deployments, status checks, rollbacks), so that everyone sees what is happening and what was done. Its value is a shared, time-stamped record and a low barrier to asking for help. Its risks are noise, unclear decisions and actions taken by someone who is not allowed to take them.

Good incident communication has a few habits:

- **One channel per incident** (or a clearly named incident thread), so that information is in one place and late joiners can read back.
- **Named roles.** An **incident commander** coordinates and decides; a **communications lead** updates stakeholders and support; subject-matter experts diagnose. One person may hold more than one role in a small incident, but the roles are named.
- **State changes are posted, with times.** "21:30 ordering lead joined; migration suspected; asking DBA" lets the timeline for review write itself.
- **A regular update rhythm** to stakeholders, such as every 15 or 30 minutes, even if the update is "no change".
- **Separate the diagnosis channel from the status channel**, so that leadership questions do not interrupt people who are debugging.
- **Bots run commands, humans decide.** A bot that deploys is excellent; a bot that decides to deploy needs the same authority checks as a human.

In the lab timeline, chat did exist: there were channels for releases, support, operations and database on-call. The failure was that the *right people were not in the same channel at the same time*, and the one message that would have mattered most (the "small tweak" in T05) was posted where its reader never looked.

### 4.9 Platform engineering as a product approach (overview)

A platform that is a pile of scripts and a ticket queue is a hand-off in disguise. The product approach to platform engineering says the platform has **customers** (the stream-aligned teams), a **roadmap** based on their problems, **documentation**, **support** and a way to measure whether it helps (time to first deployment of a new service, adoption, satisfaction). Its aim is a **golden path**: a well-supported, opinionated way to do a common thing, such as creating a service with a pipeline, logging and alerts already wired. Teams may step off the path, but they then carry the load of that choice. C23 covers building such a platform. For now, the points that matter for team design are:

- The platform team is in **X-as-a-Service** mode with its customers. If it is in constant collaboration with every team, it is not yet a platform.
- It reduces **extraneous** cognitive load. If it adds its own complexity, it increases load instead.
- It should be **optional enough to be earned**: a platform that teams must use but dislike produces workarounds. A research report from the DORA programme in 2024 found associations between internal platforms and higher individual productivity, together with some signs of lower software delivery throughput and stability in the organisations studied; the point to take is that a platform helps when it is designed with its users and measured, not when it is declared. Check the current DORA report before quoting figures.

## 5. Architecture and working principles

### 5.1 Reading a team structure like a system diagram

Use the same habits you would use to read a system diagram: who calls whom, what is synchronous, where are the queues. For an organisation, the equivalent questions are:

1. **Who owns each outcome end to end?** Pick one customer-visible outcome (card payment works) and list everyone whose work can break it. If the list spans several teams with no single owner, the outcome is orphaned.
2. **Who can see?** For each team, what telemetry and production state can it see?
3. **Who can act?** What is each team allowed to change, restart or approve? Where does action require another team's permission?
4. **Who knows?** What does each team know about changes in flight? Where does that knowledge enter (a ticket, a chat, a meeting)?
5. **Where are the hand-offs, and how long does each wait?** Every queue is a delay. Compute it from timestamps.

The mismatch to look for is **knowledge, visibility and authority held by different teams**. In the lab: the people who knew the migration (Ordering) could not see production; the people who could see production (Ops) did not know what the migration did; the people who could diagnose it (DBA) knew nothing of the release. An incident forces them to meet, and the time it takes to move knowledge across those boundaries becomes downtime.

### 5.2 The Brewbase team picture

The diagram below shows a target structure for Brewbase: three stream-aligned teams that each own a flow of value, a platform team that serves them, an enabling team that facilitates, and a complicated-subsystem team that provides a component.

```mermaid
%% C10-D05 Team types and interaction modes
%% Used in: C10-L05. Alt text: Three stream-aligned Brewbase teams (ordering, inventory, storefront) are served by a platform team, which they use as a service. An enabling team facilitates the inventory team for a limited time, ordering and storefront collaborate for a limited time, and a complicated-subsystem team (fraud scoring) provides its component as a service.
flowchart TB
    subgraph streams["Stream-aligned teams (own a flow of value end to end)"]
        S1["Ordering team<br/>orders-api"]
        S2["Inventory team<br/>inventory-api and worker"]
        S3["Storefront team<br/>web and barista board"]
    end
    EN["Enabling team<br/>(testing and release coaching)"]
    CS["Complicated-subsystem team<br/>(fraud scoring engine)"]
    PL["Platform team<br/>(pipelines, environments, observability, golden paths)"]
    PL -->|"X-as-a-Service"| S1
    PL -->|"X-as-a-Service"| S2
    PL -->|"X-as-a-Service"| S3
    CS -->|"X-as-a-Service"| S1
    EN -.->|"Facilitating (time-boxed)"| S2
    S1 <-->|"Collaboration (time-boxed)"| S3
```

*Figure C10-D05. Team types and interaction modes for Brewbase.*

How to read it:

1. The three boxes at the top are **stream-aligned teams**. Each owns one flow of customer value, including running it. Together they cover the product.
2. The **platform team** serves all three through **X-as-a-Service**: the arrows mean "provides a service consumed through a clear interface", not "gives orders".
3. The **complicated-subsystem team** serves orders-api as a service, because fraud scoring is specialist work that the ordering team does not need to understand in detail.
4. The **enabling team** has a dotted arrow to the inventory team: **facilitating** for a limited time, until the inventory team can do the practice alone.
5. The two-way arrow between ordering and storefront is **collaboration**, time-boxed, for example while they design the pickup-time feature that crosses both.

*Alt text: Three stream-aligned Brewbase teams (ordering, inventory, storefront) are served by a platform team, which they use as a service. An enabling team facilitates the inventory team for a limited time, ordering and storefront collaborate for a limited time, and a complicated-subsystem team (fraud scoring) provides its component as a service.*

### 5.3 Measuring the breakdown from a timeline

An incident timeline is evidence about structure. Four numbers tell you most:

| Measure | How to compute it | What a bad value says |
|---|---|---|
| Time to detect | First sign of impact to first alert | Monitoring does not see what customers feel |
| Time to the owning team | First sign of impact to when someone who owns the change engages | The alert did not reach the people who can act |
| Waiting time in hand-offs | Sum of (accepted minus opened) over incident tickets | Queues and approvals sit inside the response path |
| Number of teams and hand-offs during the outage | Count distinct teams and `handoff` events | Ownership is split; coordination is costing time |

None of these measures a person. All of them measure the system. Be careful when you compute them: a "wait" is the time before work started, not the time the work took.

### 5.4 From diagnosis to recommendation

A recommendation is structural if it changes who owns, sees, can act or is told, or changes the team shape. "Everyone should check the script" is not structural, because it relies on memory. Compare:

| Weak recommendation | Structural recommendation |
|---|---|
| "Developers must tell Ops about script changes" | The migration is part of the release package; the pipeline deploys the approved bytes and rejects anything else |
| "DBA should be on the CAB mailing list" | Database review happens in the pull request by an engineer on the owning team's rota; the weekly board is replaced by automated checks and peer review |
| "Ops should watch the mailbox more" | Alerts page the owning team's on-call; developers have the dashboards |
| "Be more careful on Fridays" | The owning team can release small changes any day, with a fast rollback, so the Friday release is no longer special |

Two more principles help when you recommend changes. **Change one boundary at a time and measure**: reorganising everything produces confusion without evidence. And **prefer structures that remove hand-offs over processes that manage them**: a form to improve a hand-off is weaker than a design in which the hand-off does not exist.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

### 6.1 The layers that mirrored the org chart

A retailer organised its engineers into a web team, a services team and a database team. Over three years its system became a web tier, a services tier and a data tier, with a different ticket queue between each. A feature as small as a new field on an order went through all three queues and took weeks. The team boundaries were not wrong when they were drawn; they simply fixed the system's seams in a direction that cut across every customer-visible feature. The remedy was an inverse Conway manoeuvre: three stream-aligned teams, each owning a vertical slice (orders, inventory, storefront) end to end, and a small platform team for the shared data stores and pipeline. It took more than a year for the code to follow the new team lines, and the first months were slower, because teams had to learn the parts they had not owned.

What to take from it: structure changes take effect slowly, and the system's shape lags the organisation chart. Expect a dip, and measure whether lead time falls afterwards.

### 6.2 The DevOps team that became a queue

A company created a four-person "DevOps team" to speed up deployments. In the first quarter, it built a shared pipeline, and release times fell. By the third quarter, every team filed tickets with it for pipeline changes, new environments and access requests. The backlog held three weeks of work. Developers stopped touching their own deployment configuration "because the DevOps team owns it", and when a deployment failed at night the developers did not know how to interpret it. The team was working harder than anyone and the delivery was slower than before the pipeline.

The fix was a change of role, not of people. The team documented the pipeline as a product with templates anyone could use, wrote self-service guides, made the common tasks (new service, new environment) one-command operations, and handed deployment ownership back to the stream-aligned teams. The ticket queue shrank because the common requests no longer needed a person.

### 6.3 Shared on-call without the preconditions

A team of six developers was told to run what it built, starting next Monday. The service had no dashboards, its alerts fired on CPU load rather than customer symptoms, and there was no runbook. In the first fortnight, five engineers were paged during the night. Two threatened to leave. The manager's decision to pause the rota for a month, fund two weeks of work on alerts, dashboards and runbooks, and restart with a secondary on-call, brought the page count down to a level people could live with.

The shared on-call idea was right. The mistake was to introduce it before the preconditions in section 4.7, and to treat the first pages as a test of the developers instead of a test of the system.

### 6.4 Enabling team that finished its job

An enabling team of three spent six weeks with a team that kept shipping broken releases. It did not write the tests for them. It paired with them to introduce a basic automated test suite, showed how to run it in the pipeline, wrote a one-page guide, and checked three weeks later that the team had added tests on its own. Then it moved on. The measure of success was that the team no longer needed the enabling team, which is how you tell facilitating from doing the work for somebody else.

## 7. Technical demonstration

You will measure the waiting time in hand-offs, the single most informative number in a collaboration breakdown. The commands work in Bash (Linux, macOS, WSL2 or Git Bash) and the Python is standard library only.

### 7.1 Compute the waiting time in hand-offs

Create a folder and a small ticket export. Each row is a hand-off: when a ticket was opened by one team, and when the receiving team accepted it.

```bash
mkdir -p ~/c10-l05-demo && cd ~/c10-l05-demo
cat > tickets.csv <<'EOF'
ticket,opened,accepted,to_team
CHG-101,2026-03-02T09:00,2026-03-02T15:30,CAB
REQ-207,2026-03-03T10:00,2026-03-05T10:00,Ops
INC-312,2026-03-04T21:45,2026-03-04T22:30,DBA
EOF
```

Then a script that subtracts the times:

```bash
cat > waits.py <<'EOF'
import csv
from datetime import datetime

rows = list(csv.DictReader(open("tickets.csv", newline="")))
total = 0
for r in rows:
    wait = datetime.fromisoformat(r["accepted"]) - datetime.fromisoformat(r["opened"])
    minutes = int(wait.total_seconds() // 60)
    total += minutes
    print(f"{r['ticket']:8} waited {minutes:5d} min ({minutes / 60:5.1f} h) in the {r['to_team']} queue")
print(f"total wait: {total} min ({total / 60:.1f} h) across {len(rows)} hand-offs")
EOF
python3 waits.py        # on Windows Git Bash, use: python waits.py
```

Expected output:

```text
CHG-101  waited   390 min (  6.5 h) in the CAB queue
REQ-207  waited  2880 min ( 48.0 h) in the Ops queue
INC-312  waited    45 min (  0.8 h) in the DBA queue
total wait: 3315 min (55.2 h) across 3 hand-offs
```

What it does and why:

- `csv.DictReader` reads each row as a dictionary keyed by the header, so `r["opened"]` is readable.
- `datetime.fromisoformat` turns `2026-03-02T09:00` into a date-time; subtracting two gives a `timedelta`.
- `total_seconds() // 60` converts to whole minutes (integer division, so seconds are dropped).
- Note the second line: 48 hours is exactly two days between 10:00 on the 3rd and 10:00 on the 5th. A ticket that waits two days is not slow work; it is a queue.

What the numbers mean: the work behind these three tickets may need only minutes of effort each, but 55.2 hours pass in queues. That is the **cost of the structure**, and it is what you reduce by removing the hand-off, not by asking the receiving team to be faster.

### 7.2 Map knowledge, visibility and authority

For the incident in the lab, fill in a table like this. It needs no program, only the evidence.

| Team | Knew about the change (when) | Could see production | Could act on production |
|---|---|---|---|
| Ordering (authors) | Wrote it (T01, T03) | No | No |
| Ops (release) | Ran what was attached (T07) | Yes | Yes |
| DBA | Never told (T15) | Yes | Yes, with Ops approval |
| CAB | Approved a different version (T02) | No | Approves, does not act |
| Support | Not told | No | No |

Every row has at least one "No", and the only team with "Yes, Yes" lacked the knowledge. When you see a table like this, you are looking at a structure that will stretch an incident.

### 7.3 Use the lab's analysis script

The lab ships `analyse.py`, which does the same for the whole incident and also reports the time to detect, the time to the owning team and the number of hand-offs. Run it as step 1 of the lab.

```bash
python3 ~/c10-lab05/analyse.py ~/c10-lab05
```

```text
outage: 2026-10-30T20:36 to 2026-10-30T23:41 = 185 minutes (3 h 5 min)
first alert: T09 after 16 min, seen by nobody (routed to an Ops mailbox)
first Ordering engagement: T12 after 54 min
first DBA action: T15 after 114 min
teams involved during the outage: 5 (Ops, Support, Ordering, DBA, CAB)
hand-offs during the outage: 3 (T13, T14, T16)
...
waiting in incident tickets: 60 min of 185 min (32%)
```

Read these as questions, not as a verdict: why did the owning team arrive 54 minutes in? Why did the first DBA action come after 114 minutes? The structure in section 5.1 predicts the answers.

## 8. Hands-on lab

**C10-LAB05: The release night that went wrong** (tier: local, free, about 90 minutes, broken start). Instructions: `labs/LAB05_The_Release_Night_That_Went_Wrong/README.md`.

You start from the symptom: Brewbase's Friday release caused a 3-hour checkout outage and every team blames another. Using the provided timeline, chat log, ticket history and org chart, you diagnose the collaboration and structural causes (hand-offs, unclear ownership, missing feedback) and write a **blameless incident summary** with three structural recommendations. `setup.sh` copies the evidence and no summary exists, so `check.sh` fails until you write one. `check.sh` verifies the structure, evidence citations and blameless wording mechanically; you check the quality of your reasoning against the rubric in the README. The lab is **automated for setup, reference solution and checking**, but the content is judged by a person, so it is validated by running the scripts and by a rubric review.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The summary names a person as the cause | Hindsight makes the last person to touch the system look responsible | Describe the condition that made the action reasonable at the time: what did they know, see and have permission to do? |
| Recommendations say "communicate better", "be more careful" | They rely on memory and goodwill | Make them structural: change ownership, interfaces, tooling, alert routing, team shape |
| A new "DevOps team" is created and delivery gets slower | It added a hand-off between development and operations | Turn it into a platform or enabling team; move ownership to the stream-aligned teams |
| Teams collaborate for months with no end | Collaboration mode is costly and never time-boxed | Set an end date and a stated outcome, then move to X-as-a-Service |
| A platform team gets ticket requests for everything | It is not self-service, or its interfaces are unclear | Treat it as a product: documentation, templates, one-command common tasks |
| Developers refuse on-call | The preconditions of section 4.7 do not hold | Fix operability and alert quality first; secure fair rota rules |
| A reorganisation changes names but not delivery | The communication structure and the system architecture did not change | Reorganise around the flow of work and change interfaces and ownership too (inverse Conway) |
| Incident chat is chaotic | No roles, many channels | One incident channel, an incident commander, a communications lead, regular updates |
| Timeline waits are miscalculated | Counting work time as wait time | A wait is from "opened" to "accepted", not to "done" |
| Lab `check.sh` fails on "names no individual" | A first name appears in your summary | Use roles (developer, release engineer, DBA) |

## 10. Best practices

1. **Organise around flows of value, not skills.** Stream-aligned teams that own a customer-visible flow end to end remove more hand-offs than any process.
2. **Align ownership, visibility and authority.** The team that changes a service should be able to see it in production and act on it, with support behind it.
3. **Limit what a team owns to what it can carry.** Watch cognitive load; remove extraneous work with a platform rather than by working harder.
4. **Use an interaction mode on purpose and for a stated time.** Collaboration and facilitating end; X-as-a-Service is the steady state.
5. **Do not create a permanent middle layer called "DevOps".** Build a platform product or an enabling team that leaves.
6. **Prepare before you share on-call.** Operable service, actionable alerts, access, a support path and a fair rota.
7. **Route alerts and dashboards to the people who can fix the problem.**
8. **Prefer designs that remove a hand-off over processes that manage it.** Compute waits from timestamps to find which hand-off to remove first.
9. **Run incidents with named roles, one place to talk and a regular update rhythm.** Record times as you go.
10. **Review structure blamelessly.** Ask what the system made likely; write recommendations that change the system, with an owner for each.

## 11. Knowledge check

Answers in `exercises/L05_answers.md`.

1. **(Multiple choice)** Which statement best describes Conway's law?
   a) Larger teams ship faster than smaller teams
   b) Systems tend to mirror the communication structure of the organisations that build them
   c) Every service should be owned by exactly one developer
   d) Architecture decisions should be made by managers

2. **(Conceptual)** Name the four team types of the Team Topologies approach, and say which one the other three exist to support and why.

3. **(Multiple choice)** The Brewbase platform team provides a deployment pipeline that stream-aligned teams use through documentation and templates, without asking the platform team for help. Which interaction mode is this?
   a) Collaboration  b) X-as-a-Service  c) Facilitating  d) Escalation

4. **(Conceptual)** Explain the inverse Conway manoeuvre with a Brewbase example, and give one reason it may not deliver the expected architecture.

5. **(Scenario)** A company renames its operations team to "DevOps" and moves all deployments and cloud accounts to it. Developers file tickets for every change. Using three observations, explain why this is the "DevOps silo" anti-pattern and propose what the team should become.

6. **(Scenario)** The ordering team is told to join the on-call rota starting next week. Their service has no dashboards, alerts fire on CPU use, and developers have no production access. List four preconditions that are missing and the first two things you would fix.

7. **(Practical)** From these ticket rows, compute the waiting time of each hand-off in minutes and the total, and say which one you would investigate first. `A-1 opened 09:00 accepted 09:20`; `A-2 opened 10:00 accepted 14:30`; `A-3 opened 11:15 accepted 11:45` (all on the same day).

8. **(Conceptual)** Give one recommendation that is structural and one that is not for this finding: "the alert went to an operations mailbox and the owning team found out from support 54 minutes after impact began". Explain why the second is weaker.

9. **(Practical)** Complete lab C10-LAB05 and paste your three recommendations, each with its owner and the timeline event that supports it.

## 12. Practical assignment

**Scenario.** You are asked to review the Friday release incident and propose how Brewbase's engineering teams should be organised, so that the next Friday release is boring.

Complete **C10-LAB05** and submit one file, `incident_summary.md`, with two parts.

**Part A: blameless incident summary** (the lab's deliverable) with the sections Summary, Impact, Timeline, Contributing causes, What went well and Recommendations.

**Part B: target structure** (add as a final section `Target structure`, 80 to 150 words): list the teams you propose with each team's type (stream-aligned, platform, enabling, complicated-subsystem), what it owns, and the interaction mode between each pair that must work together. Do not name individuals.

**Acceptance criteria:**

1. `bash check.sh` passes on the summary (sections, at least 6 real event IDs, outage length 185 minutes, at least 3 recommendations each with an Owner and event evidence, no names, no blaming language).
2. Each contributing cause is a property of the system and is supported by at least one cited timeline event.
3. The causes include at least one cause of why the failure was likely and at least one cause of why recovery took 185 minutes.
4. At least three recommendations are structural (they change ownership, visibility, authority, interfaces or team shape) and none is "be more careful".
5. The target structure uses only the four team types and states an interaction mode for each pair, with a reason for any collaboration and an end condition.
6. The target structure removes at least two of the three recovery hand-offs (T13, T14, T16) and says how.

Hints: `exercises/L05_hints.md`. Reference solution and marking notes: `exercises/L05_solution.md`.

## 13. Lesson summary

- **Conway's law:** systems tend to mirror the communication structure of the organisation. The inverse Conway manoeuvre designs the teams to get the architecture you want; it works slowly and is not guaranteed.
- **Cognitive load** limits what a team can own. Remove extraneous load (platform, automation) and protect time for germane learning.
- **Four team types:** stream-aligned (the main type), platform, enabling, complicated-subsystem. Three exist to reduce the load on the first.
- **Three interaction modes:** collaboration, X-as-a-Service, facilitating. Use one on purpose, time-box the costly ones.
- **DevOps models:** dev and ops collaboration, embedded operations, SRE, platform team. A permanent separate "DevOps team" between development and operations is usually a silo that adds a hand-off.
- **Shared on-call** needs an operable service, actionable alerts, access, a support path and a fair rota first.
- **ChatOps and incident communication:** one channel, named roles, posted state changes, a regular update rhythm.
- **Platform engineering** as a product: customers, a golden path, self-service, measured by whether teams get faster and safer.
- **Diagnosing:** find where knowledge, visibility and authority sit in different teams, measure waits and hand-offs from timestamps, and recommend structural changes with owners, in blameless language.

**Next:** C10-L06 turns from people to practice: continuous integration, delivery and deployment.

## 14. Further learning

All optional.

- **Team Topologies: key concepts** (Matthew Skelton and Manuel Pais): the four team types, three interaction modes and cognitive load; the book is paid, the key-concepts pages are free. https://teamtopologies.com/key-concepts
- **Atlassian DevOps Guide** (Atlassian): free, readable guides on DevOps practice and team structures; the examples lean toward Atlassian tools. https://www.atlassian.com/devops
- **Site Reliability Engineering** (Google, free online): the chapters on being on-call and on incident management show shared on-call and incident roles from the SRE model. https://sre.google/sre-book/table-of-contents/
- **DORA capabilities catalog** (DORA, Google Cloud): research-backed capabilities, including team and culture capabilities. https://dora.dev/capabilities/

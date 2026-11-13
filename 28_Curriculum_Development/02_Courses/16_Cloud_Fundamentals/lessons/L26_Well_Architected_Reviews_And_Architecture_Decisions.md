---
id: C16-L26
course: C16
module: C16-M7
title: Well-architected reviews and architecture decisions
level: intermediate
type: mixed
estimated_minutes: 105
prerequisites: [C16-L22, C16-L17, C16-L24]
environment: local
cost: "Free"
tools: ["A text editor", "Python 3.9 or newer for the lab checker (recorded with CPython 3.13.17)", "Bash (Linux, macOS, or Git Bash on Windows)", "A Mermaid-capable Markdown viewer (optional, for the diagram)"]
diagrams: [C16-D18]
labs: [C16-LAB26]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Well-architected reviews and architecture decisions

## 1. Lesson introduction

Six weeks ago one engineer built Brewbase's production system by hand: one VM, Docker Compose, a nightly database dump onto the same disk. It works, the shops are using it, and the owner asks a fair question: "Is it good enough?" Nobody can answer, because "good enough" has never been defined. One engineer worries about backups, another about the open SSH port, a third about the cost, and the discussion goes round in circles until the loudest voice wins.

A **well-architected review** is a structured way to answer that question. Instead of arguing from instinct, you walk the design through a fixed list of **pillars**, quality areas that every cloud provider's framework agrees matter: operational excellence, security, reliability, performance efficiency, cost optimisation and sustainability. For each pillar you ask review questions, record what you find as **risks** with a severity and an owner, order the fixes into an improvement backlog, and for the big, contested changes you write an **architecture decision record (ADR)** that states what you chose, what you gave up and which alternatives you rejected.

Nothing in a review requires a cloud account. It requires a design on paper, honest questions and the discipline to write decisions down. This lesson teaches the pillars, how AWS, Azure and Google Cloud frame them, how to run a review, how to handle the trade-offs between pillars, how to write an ADR, and what an operational readiness review is. In the lab you review the single-VM Brewbase design: at least twelve risks, three ADRs and a ranked backlog.

**The problem this lesson solves:** a design has no shared definition of "good", so risks are found by accident (usually in an outage) and decisions are made by whoever argues hardest, then forgotten.

## 2. Prerequisites

- C16-L22 and C16-L17: the reliability, availability and security building blocks (you will use RTO, RPO, availability and the shared responsibility model in review questions). C16-L24: costs and the hidden-cost list.
- You have seen the Brewbase single-VM design (C16-LAB12) and the two-zone design priced in C16-L24.
- Comfortable reading and writing short Markdown and CSV files.

**Self-check:**
1. Define RTO and RPO in one sentence each.
2. Name two hidden costs from C16-L24 that grow when you add a second zone.
3. What does "shared responsibility" mean for a VM that you rent?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** the pillars shared by the AWS, Azure and Google Cloud well-architected frameworks.
2. **Run** a structured review of a design and record risks with severity and owner.
3. **Write** architecture decision records that state trade-offs between pillars.

## 4. Conceptual explanation

### 4.1 Why frameworks exist

Each major provider publishes a **well-architected framework**: a set of design principles, questions and best practices distilled from reviewing many customer systems. They differ in wording and detail but share the same idea: a good design is not only "it works", it is a **balance** across several qualities, and different workloads weight them differently. A hobby site and a payment system should not make the same trade-offs.

A framework is a **checklist for thinking**, not a certification and not a guarantee. It does not tell you what your recovery target is or how much risk the owner accepts; it makes sure you ask. A review is valuable because it surfaces risks while they are cheap to fix and makes the remaining risks **explicit and owned** instead of accidental.

### 4.2 The six pillars, in the language of Brewbase

| Pillar | The question it asks | Brewbase example question |
|---|---|---|
| **Operational excellence** | Can we deploy, observe, change and recover the system routinely and safely? | Can we roll back a bad release? Would we know about an outage before the shops call? Can we rebuild the VM from code? |
| **Security** | Are data, identities and access protected, and can we detect and respond to misuse? | Who can log in, with what? Where do secrets live? What is exposed to the internet? |
| **Reliability** | Does the system do its job correctly and recover from failure within the agreed time? | What happens if the VM or zone fails? Have we restored a backup? What is the RTO and RPO? |
| **Performance efficiency** | Do we use resources effectively to meet demand, and keep doing so as demand changes? | Has anyone load-tested the peak? Do services contend for memory? |
| **Cost optimisation** | Do we deliver business value at the lowest reasonable price, with visibility of spend? | Is there a budget, a tag set, an owner for the bill? Is the VM the right size? |
| **Sustainability** | Do we minimise the environmental impact of running the workload? | Are we running oversized machines all night? Did we consider region energy mix? |

Three habits make the table useful. Ask the question in terms of **your** workload, not in the abstract. Write the **evidence** (a configuration, a screenshot, a test result) next to each answer, because "yes we have backups" is not the same as "we restored last month's backup in 25 minutes". And remember that the pillars **interact**: improving one often costs another.

### 4.3 How the three providers frame it (and where they differ)

The details below describe the frameworks at the time of writing and **change**; open the current pages before quoting them (the links are in section 14).

- **AWS Well-Architected Framework** has six pillars: operational excellence, security, reliability, performance efficiency, cost optimization and sustainability. It adds the notion of *lenses* for particular workload types (for example serverless or SaaS) and a self-service review tool.
- **Microsoft Azure Well-Architected Framework** is organised around five pillars: reliability, security, cost optimization, operational excellence and performance efficiency. Sustainability is addressed through guidance within and across those pillars rather than as a separate pillar. It adds workload and service guides and assessments.
- **Google Cloud** publishes its Well-Architected Framework within the Architecture Center, with pillars covering operational excellence, security and compliance, reliability, cost optimization and performance optimization, plus a foundation of system design principles, and it has addressed sustainability within its guidance. The structure and names have been revised over time.

**Differences in emphasis, not in kind.** Typical readers observe that the AWS material is the most extensive on review practice and per-service best practices; Azure's material leans on reliability patterns, workload guides and the trade-offs between pillars; Google's material leans on reference architectures, system design and security and compliance foundations. These are impressions of emphasis and not rules: for a beginner the sensible conclusion is that **the pillars are common across providers**, so the skill you learn in one transfers. Do the review against the pillars; pick the provider's wording when you know which provider you use.

### 4.4 Running a review: the loop

The review is a loop (diagram below) rather than a one-off audit: you describe the workload, ask the questions, record risks, rank them, decide the changes, implement and measure, and come back when something changes.

```mermaid
%% C16-D18 Well-architected review loop
%% Used in: C16-L26. Alt text: A loop with six steps: describe the workload and its goals, ask the review questions pillar by pillar, record risks with severity and owner in a risk register, rank an improvement backlog, decide the important changes and write architecture decision records, then implement and measure; a trigger such as a release, an incident or a time interval sends the team back to describe the workload again, and a note says high-severity risks must be fixed or accepted explicitly.
flowchart TD
    A["1. Describe the workload<br/>goals, traffic, RTO/RPO, budget"] --> B["2. Ask the review questions<br/>one pillar at a time:<br/>operations, security, reliability,<br/>performance, cost, sustainability"]
    B --> C["3. Record risks<br/>pillar, impact, likelihood,<br/>severity, owner"]
    C --> D["4. Rank the improvement backlog<br/>High first, effort noted"]
    D --> E{"Is the fix a trade-off<br/>between pillars?"}
    E -->|"yes"| F["5. Write an ADR<br/>context, decision, consequences,<br/>rejected alternatives"]
    E -->|"no"| G["5. Add to sprint<br/>as a normal task"]
    F --> H["6. Implement and measure<br/>alerts, tests, cost, restore drill"]
    G --> H
    H --> I["Trigger for next review:<br/>release, incident, growth,<br/>or a fixed interval"]
    I --> A
    C -.-> R["High risk: fix it<br/>or accept it explicitly,<br/>in writing, with an owner and a date"]
    R -.-> D
```

*Figure C16-D18. The well-architected review loop.*

1. **Describe the workload.** Write down what the system is for, its traffic, its recovery targets (RTO and RPO), its compliance needs and its budget. Without this, "reliable enough" has no meaning.
2. **Ask the review questions**, one pillar at a time, with the people who built and run it, and write the evidence beside each answer.
3. **Record risks** in a register: pillar, description, impact, likelihood, severity, owner, mitigation.
4. **Rank the backlog** of improvements: severity first, then effort; quick wins early.
5. **Decide the changes.** Where a change trades one pillar against another, write an ADR; where it is just a task, put it in the normal backlog.
6. **Implement and measure**, and come back at the next trigger: a release, an incident, growth or a fixed interval (many teams use a quarter or a year for stable systems).

Alt text: a loop from describing the workload through asking questions, recording risks, ranking a backlog, deciding with ADRs, implementing and measuring, and back to describing the workload when a trigger occurs; high risks must be fixed or explicitly accepted.

### 4.5 Review questions, the risk register and the improvement backlog

**Review questions.** A good question is specific enough to answer with evidence. Compare:

| Vague | Specific |
|---|---|
| "Is it secure?" | "Which ports are reachable from the internet, and which of those need to be?" |
| "Is it reliable?" | "What happens, step by step, if the VM disappears at 06:00? How long until the first order is accepted again?" |
| "Is it cheap?" | "Who receives an email when spend passes 80 percent of the monthly estimate?" |
| "Can we operate it?" | "How was the last release rolled back, and how long did it take?" |

**The risk register** is a table with one row per risk. The columns used in the lab are `id, pillar, risk, impact, likelihood, severity, owner, mitigation`.

- **Risk:** a condition plus its consequence: "backups are on the same disk, so a disk failure loses both data and backups".
- **Impact** and **likelihood:** rate each High, Medium or Low. **Severity** is your combined judgement. A simple rule that works: High impact and at least Medium likelihood is High; Low impact and Low likelihood is Low; everything else Medium. Do not pretend precision: three levels are enough.
- **Owner:** a role or person who can act and who agreed to own the risk. A risk with no owner is a complaint.
- **Mitigation:** the action that reduces the risk, or an explicit decision to **accept** it (with a date to revisit).

**The improvement backlog** orders the mitigations. Order by severity first, then by effort: a High risk that takes an hour goes before one that takes a week. Record the effort (a rough estimate is fine). Review the backlog with the owner of the budget, because some fixes cost money.

### 4.6 Trade-offs between pillars

The core skill of an architect is not knowing the best practices, it is knowing **which one to relax, and when, and writing that down**. Typical pulls:

| Trade-off | The tension | How a Brewbase decision might go |
|---|---|---|
| Reliability vs cost | A second zone, a standby database and a load balancer raise availability and raise the bill several times (C16-L24) | Stay single-zone until an availability target or the owner's tolerance requires more; invest first in tested backups and a fast rebuild |
| Security vs speed | Per-person keys, bastion access, secret stores and review gates slow engineers down | Accept the friction for access and secrets; keep deployment friction low by scripting it |
| Performance vs cost | Bigger instances and caches reduce latency and cost money | Measure before sizing; scale on evidence |
| Operational excellence vs cost | Monitoring, logs and on-call tools cost money and time (log ingestion is billed per GB) | Start with three alerts and bounded log retention |
| Sustainability vs availability | Redundant capacity that idles uses energy | Use the smallest redundancy that meets the RTO; scale non-production to zero at night |
| Security vs reliability | Strict firewalls and rotating secrets can break things if automation is missing | Automate rotation and test it |

When you accept a trade-off, say which pillar you are **protecting** and which you are **paying with**. That sentence goes into the ADR.

### 4.7 Architecture decision records (ADRs) and lightweight design documents

An **architecture decision record** is a short document, usually one page, capturing one decision, so that in a year someone can tell *why* the system is the way it is. They are kept in the repository next to the code (for example `docs/adr/ADR-003-...md`), numbered, and never deleted: when a decision changes, a new ADR **supersedes** the old one. The widely used lightweight structure has five parts:

1. **Status:** proposed, accepted, deprecated or superseded, with date and owner.
2. **Context:** the forces: the risk or requirement, constraints, numbers, which pillars pull against each other.
3. **Decision:** what you will do, in the active voice.
4. **Consequences:** what becomes easier and what becomes harder, including new costs and new risks.
5. **Rejected alternatives:** the other options and the reason each was not chosen. This is the part that saves future arguments.

A **lightweight design document** is a slightly longer version for a bigger change: problem, goals and non-goals, the proposed design with a diagram, alternatives, risks, rollout and measurement plan. Both are written to be **short and honest**: if an ADR takes more than a page, the decision is probably two decisions.

When to write one: when a decision is expensive to reverse, when it trades one pillar against another, when reasonable people disagree, or when a new engineer would ask "why did we do it this way?". Not for obvious tasks like "enable log rotation".

### 4.8 Operational readiness reviews (concept)

An **operational readiness review (ORR)** is a checklist-driven review done **before a system goes live** (or before a major change), to check that the people and processes around the software are ready, not only the software. Typical questions: Is there monitoring and are the alerts actionable? Who is on call and do they have a runbook? Has the backup been restored? Has the deploy been rolled back in a rehearsal? Is there a capacity plan, a security review and a communications plan for incidents? An ORR can be a section of a well-architected review. Depth (incident management, SLOs, readiness templates) belongs to C22; for now remember that **"it works on my machine" and "it is ready to be operated" are different statements**.

### Key terms

- **Pillar:** one of the quality areas used to review a design.
- **Well-architected review:** a structured review of a workload against the pillars.
- **Risk register:** table of risks with severity, owner and mitigation.
- **Severity:** judged combination of impact and likelihood.
- **Improvement backlog:** ordered list of mitigations.
- **ADR:** architecture decision record: status, context, decision, consequences, rejected alternatives.
- **Trade-off:** a choice that improves one pillar at the expense of another.
- **Risk acceptance:** explicit, owned and dated decision not to fix a risk now.
- **Operational readiness review (ORR):** pre-launch review of operability.

## 5. Architecture and working principles

### 5.1 Where a review fits in the life of a design

```text
requirements -> design -> REVIEW -> build -> operate -> incident/growth -> REVIEW ...
                           ^                                              |
                           +------------ ADRs and risk register ----------+
```

A review is cheapest early (a diagram and a conversation) and most expensive late (a migration). But a review of a system already in production is still valuable, as this lesson's single-VM exercise shows, because the register tells you what to fix first.

### 5.2 Review preparation checklist

1. A one-page description of the workload with numbers (traffic, orders per month, data size).
2. Written recovery targets: RTO, RPO and the maximum monthly downtime the owner will accept. If nobody has written them, **writing them is the first finding**.
3. The design: a diagram (C16-D18 shows the review loop, the Brewbase diagrams come in the capstone), a list of components and the ports and permissions in use.
4. The people: someone who built it, someone who runs it, and someone who owns the budget or the business outcome.
5. A time box: 90 minutes is typical for a small system; stop and schedule a follow-up rather than reviewing for a day.

### 5.3 Working principles

- **Evidence over opinion.** Replace "I think it is fine" with a command output, a screenshot or a test.
- **Blameless.** Review the design, not the person who built it.
- **Proportional.** A small shop's ordering system does not need the controls of a bank; record the decision to skip, and why.
- **Findings must be owned and scheduled.** A register with no owners and no dates is decoration.
- **Re-review on triggers.** A new region, a new data type, an incident or a doubling of load.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The review that found the restore problem.** A team of five reviews its single-VM service for the first time. Reading the backup question "when did we last restore?" aloud, they realise the answer is never. The first restore attempt fails because the dump excluded a schema. The fix takes an hour; discovering it in a real incident would have cost the business. The review's value was a **question**, not a tool.

**The ADR that ended a recurring argument.** Every quarter, someone proposed moving the service to a multi-zone design and someone else objected to the cost. The team wrote one ADR with numbers: the bill difference, the downtime they had suffered in two years, the owner's tolerance and three triggers for revisiting. Afterwards the conversation was "has a trigger fired?", which takes thirty seconds.

**The security pillar that needed the cost pillar.** A team wants a managed secret store and a bastion host. The cost estimate is small but nonzero, and the owner is cautious. The ADR states the exposure that remains without them (a shared key in a chat folder), which makes the cost easy to approve. Writing the risk next to the price reframed it from "tooling" to "insurance".

## 7. Technical demonstration

This demonstration shows a review artefact set and the lab checker. Commands work in Linux, macOS and Git Bash; the checker uses Python 3.9 or newer (recorded with CPython 3.13.17).

### 7.1 One risk, written well

A risk row from the reference review (`risks.csv`, shown as a table):

| Field | Value |
|---|---|
| id | R05 |
| pillar | reliability |
| risk | Backups are a nightly pg_dump on the same disk as the database, never restored |
| impact | Disk loss destroys both data and backups; an untested backup may not restore |
| likelihood | Medium |
| severity | High |
| owner | platform-engineer |
| mitigation | Send dumps to object storage in another location; run a restore test monthly; set retention (see ADR-001) |

Notice the pattern: **condition, consequence, owner, concrete action**. Compare with a bad row: "backups: not great".

### 7.2 One ADR, in short

```markdown
# ADR-003: Stay on one VM for now, with a documented rebuild and a decision trigger for a second zone

## Status
Proposed (2026-11-13), owner: engineering-manager. Addresses R04 and R09.

## Context
A single VM in one zone is a single point of failure. A two-zone design removes it but costs several
times more per month (C16-L24). The owner accepts about two hours of downtime ... Trade-off: reliability vs cost.

## Decision
Do not build the second zone yet. Write down RTO 2 hours and RPO 24 hours; capture the VM build as a
script so a replacement can be restored within the RTO; add an uptime alert. Re-open when a trigger occurs ...

## Consequences
- Positive: keeps the bill low; recovery becomes real and tested.
- Negative: a zone failure still means up to two hours of downtime ...

## Rejected alternatives
- Two zones with a load balancer and managed database now: ...
- A warm standby VM in a second zone kept stopped: ...
- Do nothing: ...
```

The full text is in the lab folder (`files/reference_review/adr/`). Look at the last section: it records **why not** the obvious alternatives, so nobody re-proposes them without new facts.

### 7.3 The checker: structure, not wisdom

The lab's `check.sh` validates the structure of your review, not the quality of your thinking. Start the lab and run the check on the empty workspace:

```bash
cd labs/LAB26_Review_The_Single_VM_Brewbase_Design
bash setup.sh
bash check.sh
```

```text
PASS risks.csv has the required columns
FAIL 0 risks recorded (need at least 12)
FAIL pillars with no risk: ['operational-excellence', 'security', 'reliability', 'performance-efficiency', 'cost-optimization', 'sustainability']
PASS all severities are High/Medium/Low
PASS every risk has an owner and a mitigation
PASS risk ids are unique
FAIL 0 High risks (need at least 2; a real single-VM design has several)
FAIL 0 ADR files (need at least 3)
```

After `bash solution.sh` installs the reference review the checker prints 25 `PASS` lines and exits 0, with lines such as:

```text
PASS 15 risks recorded (need at least 12)
PASS every pillar has at least one risk
PASS ADR-003-Stay-single-zone-with-a-fast-rebuild-for-now.md lists 3 rejected alternatives (need at least 2)
PASS backlog is ordered by severity (High, then Medium, then Low)
```

A checker cannot judge whether your risk is *true*, which is why the reference solution and the marking notes exist, and why a peer or mentor should read your review.

### 7.4 Sketching the backlog order

Ranking by severity and then by effort, the reference backlog starts: restore-tested off-VM backups (1 day), restrict SSH and add MFA (half a day), move secrets (1 day), uptime check with three alerts (half a day), write RTO/RPO and a rebuild script (2 days). The point is not that these are the only right choices; it is that every High risk appears **before** any Low one, and every item names an effort so the owner can plan.

## 8. Hands-on lab

The full lab is in [`../labs/LAB26_Review_The_Single_VM_Brewbase_Design/README.md`](../labs/LAB26_Review_The_Single_VM_Brewbase_Design/README.md). Summary:

- **Level:** full automation (local, free, offline). It validates the structure of your review.
- **Starting state:** `setup.sh` creates `~/c16-lab26` with `design_single_vm.md` (the system under review), an empty `risks.csv`, an empty `backlog.csv` and an ADR template.
- **Your task:** review the design against all six pillars, record at least twelve risks with severity and owner, write three ADRs for the most important changes, each with rejected alternatives, and order the improvement backlog.
- **Validation:** `bash check.sh` checks pillar coverage, risk count and fields, ADR sections and counts, and backlog ordering.
- **Cleanup:** `bash cleanup.sh`. Nothing is created in any cloud.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Review produces a long list but nothing changes | Risks have no owners, severities or dates | Give every risk an owner and put High risks on a dated backlog |
| Everything is rated High | No impact/likelihood discipline | Apply the rule in 4.5; reserve High for serious impact and at least medium likelihood |
| One pillar is empty | The reviewers only think about what they know | Ask the question list for every pillar; sustainability and operational excellence are most often skipped |
| ADRs read like a design essay | Mixed several decisions or no clear decision | One decision per ADR; start with the decision sentence |
| ADR has no rejected alternatives | The decision seemed obvious | List at least two options considered and why not; if there were none, the decision may not be an ADR |
| `check.sh`: "unknown pillar names" | Different spelling of a pillar | Use the lab names: `operational-excellence, security, reliability, performance-efficiency, cost-optimization, sustainability` (the British spelling "optimisation" is accepted) |
| `check.sh`: backlog order | A Medium risk ranked above a High one | Reorder; if you disagree with the severity, change the severity, not the order |
| Review stays at "we should" statements | No evidence recorded | Add a command output, screenshot or test next to each answer |

## 10. Best practices

- **Write the recovery targets first.** RTO, RPO and the downtime the owner will accept make every reliability discussion concrete.
- **Review with the builders and the operators together**, in a time box, blamelessly.
- **Record evidence**, not impressions.
- **Make each risk actionable and owned**; accept risks explicitly with a revisit date.
- **Rank by severity, then effort**, and put quick wins first.
- **Write an ADR for trade-offs between pillars**, and include rejected alternatives.
- **Keep ADRs in the repository**, numbered, immutable; supersede instead of editing.
- **Re-review on triggers** (release, incident, growth, new data type) and at a fixed interval.
- **Use provider frameworks as question banks**, not as scorecards to be gamed.

## 11. Knowledge check

Answers are in [`../exercises/L26_answers.md`](../exercises/L26_answers.md).

1. **(Multiple choice)** Which set lists the six pillars used in this lesson? a) security, networking, storage, compute, cost, support  b) operational excellence, security, reliability, performance efficiency, cost optimisation, sustainability  c) availability, durability, latency, throughput, price, brand  d) design, build, test, deploy, run, retire
2. **(Multiple choice)** In a risk register, the best definition of an "owner" is: a) the person who found the risk  b) the person most likely to cause it  c) a role or person who can act and has agreed to own the mitigation  d) the manager of the department
3. **(Conceptual)** Why does a review start by writing RTO and RPO?
4. **(Scenario)** The reviewers list "backups: not great". Rewrite it as a proper risk row (all eight fields).
5. **(Scenario)** The owner says "we cannot afford a second zone". Which pillar are you protecting and which are you paying with if you stay single-zone? What two cheaper measures would you recommend?
6. **(Conceptual)** Name the five parts of a lightweight ADR and say which one prevents repeated arguments.
7. **(Scenario)** Which of these deserve an ADR: (a) enabling log rotation, (b) choosing single-zone versus two-zone, (c) moving secrets to a secret store at the cost of slower access, (d) fixing a typo in a README?
8. **(Practical)** Order these by severity and then effort: R-A High, 3 days; R-B Low, 1 hour; R-C High, 1 hour; R-D Medium, 1 day.
9. **(Conceptual)** What is an operational readiness review, and how does it differ from a well-architected review?
10. **(Conceptual)** Give one difference in emphasis you have noticed between provider frameworks, and say why you must still check the current pages.

## 12. Practical assignment

**Scenario.** The Brewbase owner wants a written review of the current single-VM production design before the next shop joins.

**Task.** Complete the lab and add a one-page summary for the owner: the top five risks in plain language, the cost of the first three fixes (use your estimates from C16-L24 where relevant), and the trigger conditions for moving to the two-zone design.

**Acceptance criteria.**

- All six pillars are covered with at least twelve risks in total, each with severity, owner and mitigation.
- Three ADRs, each with status, context, decision, consequences and at least two rejected alternatives, each naming the pillars it trades.
- The backlog is ranked, every High risk is on it, and every item has an effort.
- The summary names the recovery targets and says whether the current design meets them.
- `bash check.sh` passes.

Hints: [`../exercises/L26_hints.md`](../exercises/L26_hints.md). Reference solution: [`../exercises/L26_solution.md`](../exercises/L26_solution.md).

## 13. Lesson summary

- A well-architected review walks a design through six pillars: operational excellence, security, reliability, performance efficiency, cost optimisation and sustainability. The providers' frameworks share the pillars and differ in emphasis and wording (Azure has five named pillars; check each current page).
- A review is a loop: describe, ask, record risks, rank, decide, implement and measure, repeat on a trigger.
- A risk has a condition, a consequence, severity, an owner and a mitigation; the backlog is ordered by severity and effort.
- Pillars trade off against each other; say which you protect and which you pay with.
- An ADR records one decision with status, context, decision, consequences and rejected alternatives; keep them in the repository.
- An operational readiness review checks that the system can be operated before it goes live.
- Evidence, blamelessness and owners turn a list of worries into improvements.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the six pillars with design principles and questions for each.
- [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) (Microsoft): pillars, checklists, trade-off guidance and workload assessments.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): the Well-Architected Framework, reference architectures and landing-zone guidance.

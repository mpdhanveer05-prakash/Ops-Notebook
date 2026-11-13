---
id: C10-L08
course: C10
module: C10-M3
title: The DevOps family - security, reliability and operations
level: intermediate
type: concept
estimated_minutes: 90
prerequisites: [C10-L07]
environment: local
cost: "Free"
tools: ["Python 3.8 or newer (examples recorded with CPython 3.13.17)", "A text editor"]
diagrams: []
labs: []
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# The DevOps family - security, reliability and operations

## 1. Lesson introduction

At Brewbase, every production change must be approved by the weekly change advisory board. The board meets on Thursdays. A one-line typo fix to the menu, ready on Friday, waits six days. A database migration with eleven pages of paperwork, ready on Wednesday, is approved on Thursday because the forms are complete, and breaks checkout on Friday night (the story of C10-LAB05). The board is full of sensible people who are trying to protect the business, and the process does not protect it very well.

Meanwhile three other groups have appeared in the company, each with its own vocabulary and its own claim to the word "DevOps". The security team talks about **DevSecOps** and wants scans in the pipeline. A new group of engineers talks about **SRE** and service level objectives. A third group is building a **platform** and talks about golden paths. A new hire asks: are these different things, rivals, or the same thing under new names?

This lesson answers that. DevSecOps, SRE and platform engineering are not alternatives to DevOps. Each takes one part of the DevOps idea (build security in, run services reliably, make the right way the easy way) and develops it in depth. You will learn where each one's responsibilities begin and end, how observability supports all of them, and what the research says about change approval: **change advisory boards versus peer review versus automated controls**. You will learn the **incident lifecycle** and how incident learning must feed the delivery backlog to count as learning, why **operability belongs in the definition of done**, and how a pipeline can produce the audit trail that compliance needs. By the end you will be able to evaluate a proposed change-management policy for its effect on speed and stability.

The depth lives in later courses: C21 (DevSecOps), C22 (SRE), C23 (platform engineering) and C25 (observability). This lesson gives you the shape of each and how they fit together.

**The problem this lesson solves:** organisations adopt the language of DevOps, security, SRE and platform work without understanding how they relate, and then set up controls (like the weekly board) that slow delivery without making it safer. A clear map lets you tell practice from ceremony.

## 2. Prerequisites

- C10-L07: infrastructure and everything as code, pipelines and drift. Several practices here (policy as code, audit trails) build on it.
- C10-L06: continuous integration and delivery. Automated controls live in the pipeline.
- C10-L05: team types and interaction modes. The relationships between these disciplines are team-structure questions.
- C10-LAB05's incident (helpful but not required): the examples refer to it.

**Self-check:**

1. What is a pipeline gate? (An automated check in the pipeline that a change must pass to go further.)
2. What is a platform team? (A team that provides internal services, such as pipelines and environments, to other teams as a product.)
3. What does blameless mean? (Looking for conditions that made a mistake likely, not for a person to blame.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how DevSecOps, SRE and platform engineering extend DevOps and where their responsibilities differ.
2. Compare change advisory boards with peer review and automated controls, using DORA research findings.
3. Describe the incident lifecycle and how incident learning feeds the delivery backlog.
4. Evaluate a proposed change-management policy for its effect on speed and stability.

## 4. Conceptual explanation

### 4.1 DevSecOps: security as part of delivery

**DevSecOps** extends DevOps by making security a shared, continuous responsibility of the whole delivery process, instead of a separate review at the end. The slogan is **shift left**: find and fix security problems as early (leftward on the timeline from idea to production) as possible, when they are cheapest to fix.

In the traditional model, security reviews a finished system shortly before release. Findings arrive late, the release date is under pressure, and the review becomes a negotiation. In a DevSecOps model, security is built into each stage:

| Stage | Security practices (examples) |
|---|---|
| Plan and design | Threat modelling of a new feature; security requirements in the backlog |
| Code | Peer review including security concerns; secret scanning to stop credentials entering Git; static analysis |
| Build | Dependency scanning for known vulnerable libraries; a software bill of materials (SBOM) listing what is inside the artifact; signing artifacts |
| Test | Dynamic testing of a running system; checks of infrastructure code for risky settings |
| Deploy | Policy as code (rules checked automatically); least-privilege credentials for the pipeline |
| Operate | Monitoring for suspicious behaviour; patching; incident response |

Two ideas carry the approach:

- **Security as code.** Security rules, checks and configurations are written as code, kept in version control, reviewed and run automatically (L07's policy as code). A written security standard that nobody can run is weak; a rule that blocks a public storage bucket automatically is strong.
- **Shared responsibility with expertise.** Developers take on more security work because the tools make it practical, and security engineers shift from being gatekeepers to building tools, coaching and handling the hard cases. A **security champion** (a developer in each team with extra security training) is a common bridge. In the language of C10-L05, the security team often works as an *enabling team* and a *platform* (secure defaults) more than as an approval queue.

Frameworks give structure. NIST's Secure Software Development Framework (SSDF, publication SP 800-218) and the SLSA supply-chain levels are widely cited; C21 covers them. The point for this lesson: security is a property of the whole flow, and the pipeline is the place where it can be enforced consistently and recorded.

### 4.2 SRE: reliability as engineering

**Site reliability engineering (SRE)** is an approach to operations that began at Google and is described in the free book *Site Reliability Engineering*. It applies software engineering to the problem of running systems reliably. Google's own description of the relationship to DevOps is a one-line joke that is also a precise idea: "class SRE implements interface DevOps". DevOps names a set of principles (shared ownership, automation, measurement, learning); SRE is one specific, opinionated way to carry them out.

Key SRE ideas:

- **Service level indicator (SLI):** a measurement of how well a service behaves from the user's point of view, such as the share of checkout requests that succeed, or the share served in under 300 milliseconds.
- **Service level objective (SLO):** a target for an SLI over a period, such as "99.9% of checkout requests succeed over 30 days".
- **Error budget:** the amount of unreliability the SLO allows: 100% minus the SLO. If the SLO is 99.9%, the budget is 0.1%. Over 30 days that is 43.2 minutes of full outage (30 × 24 × 60 × 0.001), or, for a count, 1,000 failed orders out of a million. You will compute these in section 7.1.
- **Toil:** manual, repetitive, automatable operational work that grows with the service and produces no lasting improvement. SRE teams try to keep it below a limit (the SRE book suggests no more than about half of an engineer's time) and spend the rest on engineering that removes it.
- **The error budget as a decision tool.** If the service has budget left, the team can take risks and ship quickly. If the budget is spent, the team slows feature work and spends effort on reliability until it recovers. This replaces an argument between "ship" and "be stable" with a shared number agreed beforehand.

Reliability is therefore a feature with a measurable target, not an aspiration, and the target is *not* 100%: perfect reliability costs more than users can notice and stops all change. SRE can be organised as a central team, as embedded engineers, or as consulting; C22 covers the models. Note how neatly the error budget answers the "dev wants change, ops wants stability" conflict of C10-L01.

### 4.3 Platform engineering and golden paths

**Platform engineering** builds and runs an internal platform: the pipelines, environments, runtime, observability and tooling that other teams use to deliver their services. As you saw in C10-L05, the product approach matters: the platform has customers (the engineering teams), a roadmap driven by their needs, documentation and support, and it is measured by how much faster and safer teams become.

A **golden path** (or paved road) is the platform's supported way to do a common task: create a service with a pipeline, logging, alerts, a security baseline and a deployment target already wired, in a few minutes. It is *optional but attractive*: teams can leave it, but then carry the extra load themselves. A good golden path is where DevSecOps and SRE concerns get delivered at scale: secure defaults, SLO dashboards and alert rules arrive with the template, so the stream-aligned team does not have to rebuild them.

DORA's 2024 report examined internal platforms and reported mixed findings: associations with higher individual productivity and organisational performance, and also with some drops in throughput and stability in the data it analysed. The practical reading is cautious: a platform helps when it is built around its users' needs and measured, and it can hurt when it adds a layer without removing the work. Check the current report before quoting numbers. C23 covers building and measuring a platform.

### 4.4 Observability as a delivery capability

**Monitoring** tells you whether known things are wrong (an alert fires when checkout latency passes a threshold). **Observability** is the ability to ask new questions about a system's behaviour from the outside, using the data it emits, without shipping new code to find out. The usual data types are:

- **Metrics:** numbers over time (requests per second, error rate, queue length): cheap, good for alerting and trends.
- **Logs:** records of events (a line per request or error): detailed, good for the story of one event.
- **Traces:** the path of one request through many services with timings: good for finding where time or errors arise in a distributed system.

For delivery, observability is the feedback loop of C10-L04 at its longest. A team that deploys often needs to know within minutes whether a deployment helped or harmed customers; otherwise small frequent releases are just small frequent gambles. Observability also supports SRE (SLIs are computed from it), security (detection) and the platform (golden paths ship dashboards and alerts). Teams therefore treat it as part of the system they deliver, not an afterthought. C25 covers metrics, logs and traces in depth.

### 4.5 Change approval: CAB, peer review or automated controls

Every organisation wants safe changes. The question is what mechanism provides the safety, and what it costs in speed. Three mechanisms are common.

**Change advisory board (CAB).** A group, meeting on a schedule, that reviews proposed changes and approves or rejects them. It comes from IT service management practice (ITIL), where *change management* (renamed *change enablement* in ITIL 4) aims to control risk. A board can provide oversight across teams and a record. Its weaknesses in a high-frequency delivery model are structural:

- **Delay.** A weekly board adds, on average, half a week of waiting for every change (a change becomes ready at a random point in the week, and the next meeting is on average 3.5 days away; the worst case is a full week). You will simulate this in section 7.2.
- **Distance.** The reviewers are usually far from the code and judge the paperwork, not the change. In C10-LAB05 the board approved a ticket, but the script that ran was a different one.
- **Batching.** Waiting for the meeting encourages bundling changes together, which increases the size and risk of each release (C10-L01).

**Peer review.** Another engineer on or near the team reviews the change (the pull request) before it merges. The reviewer knows the code and the context, the feedback arrives in hours, and the review is part of the normal flow. It does not provide oversight of cross-team risk by itself, and it depends on the reviewer's skill and on a culture where reviewers are not rubber stamps.

**Automated controls.** The pipeline enforces rules: tests pass, security scans pass, the artifact is signed, policy checks pass, the deployment is staged and monitored with automatic rollback. The checks are consistent, immediate and leave a record. They only catch what someone has thought to test.

**What the research says.** The DORA research programme (reported in the book *Accelerate* and its annual reports) examined approval practices. It found that heavyweight approval by an external body, such as a CAB, was not associated with lower change failure rates, and was associated with slower delivery; in contrast, peer review within the team combined with automated checks was associated with better delivery performance. DORA's capabilities catalogue lists streamlining change approval as a capability for this reason. As with all survey research, this is an association across many organisations, not a guarantee for yours, and the authors do not argue that review is unnecessary, only that *where the review happens and who does it* matters. ITIL 4 itself allows a change to be authorised by the person closest to the change in low-risk cases, so the heavy board that this lesson criticises is one implementation, not a requirement of the framework.

A practical policy, often described as **risk-tiered change**, uses all three:

| Change type | Examples | Approval |
|---|---|---|
| Standard (pre-approved, low risk, well understood) | Routine release through the pipeline with all checks green; a config flag flip | Automated controls plus peer review; no board |
| Normal (higher risk or unfamiliar) | A new database engine; a change to the payment flow; a big migration | Peer review plus targeted expert review early, in the pull request; board only for cross-team coordination if needed |
| Emergency | Restoring service during an incident | Fast path with after-the-fact review within a defined time |

The test of any policy is whether it **improves speed and stability together**. If it adds delay without catching failures, or adds approvals to feel safe, it is ceremony.

### 4.6 The incident lifecycle and learning

An **incident** is an unplanned event that reduces or threatens the quality of a service. The lifecycle has four phases:

1. **Detect:** discover that something is wrong, ideally through your own monitoring before customers tell you. Measure the time to detect.
2. **Respond:** assemble the right people, assign roles (incident commander, communications), diagnose and decide. Measure the time to engage the right team.
3. **Recover:** restore service, often by the fastest safe action (rollback, flag off, failover), not by a perfect fix. Measure the time to restore.
4. **Learn:** after the event, run a blameless review that writes down the timeline, the contributing factors and the actions. Learning is complete only when the actions are **done**.

The step that fails most often is the last. A review produces a document with ten actions; nobody owns them; the next quarter brings the same incident. For incident learning to **feed the delivery backlog**:

- Each action has an **owner, a due date and a ticket** in the same backlog as feature work, visible to the people who prioritise.
- Actions are **structural**, in the sense of C10-L05: they change a system, a process, ownership or feedback, not "be more careful".
- The review checks **last time's actions** at the start of the next review.
- Reliability work competes with features on a **fair basis**, which is exactly what an error budget policy provides: when the budget is spent, reliability actions go first.

In the DevOps view, an incident is a source of information that is unusually rich and unusually expensive. It is worth the effort to extract it. (C22 covers incident management and blameless postmortems in depth.)

### 4.7 Operability requirements in the definition of done

A team's **definition of done** is its shared checklist of what must be true before a piece of work counts as complete. Many teams list "code reviewed and tests passing" and stop. A DevOps team adds **operability requirements**, because a feature that cannot be run safely is not done:

- **Observable:** logs, metrics and, where useful, traces exist; a dashboard and alert rules cover the new behaviour; the SLI still measures what users feel.
- **Deployable and reversible:** the change goes through the pipeline, behind a flag where it makes sense, and there is a tested way to roll back or switch off.
- **Documented for operation:** a short runbook or a note in the service's operations page: what could break, how to tell, what to do.
- **Capacity and cost considered:** expected load, resource use and any new cost.
- **Secure:** scans pass; new secrets are in the secrets manager; permissions are least-privilege; data handling is understood.
- **Owned:** a team is named for it and is on the rota for it.

Putting these in the definition of done moves operations concerns to the left, to the point where the people who know the code can address them cheaply. It is the practical expression of "you build it, you run it".

### 4.8 Compliance in continuous delivery

Regulated industries have good reasons for controls: approvals, separation of duties, evidence. A common belief is that continuous delivery conflicts with compliance. The more accurate view is that the *manual* way of satisfying controls conflicts with continuous delivery, while an **automated** way can satisfy them better:

- **Audit trails from pipelines.** Every change flows through version control and the pipeline, which records who proposed it, who reviewed it, which checks ran with which results, which artifact (by checksum) was deployed, and when. This record is more complete and harder to forge than a spreadsheet filled in after the fact. Section 7.3 shows one.
- **Separation of duties.** The pipeline can enforce that the author of a change is not its only approver, and that production credentials belong to the pipeline, not to individuals.
- **Policy as code.** The rules an auditor cares about run on every change, and their results are evidence.
- **Evidence by default.** Reports for an auditor are queries over records the pipeline already keeps, not a scramble at year end.

Whether a particular regulator accepts a given arrangement is a question for the organisation's compliance and legal advisers; this lesson does not give compliance advice. What the practice offers is a way to make the controls cheaper and the evidence stronger, and to involve compliance people early in designing the pipeline.

## 5. Architecture and working principles

### 5.1 How the family fits together

The three disciplines are best understood by the question each one asks of the same flow of delivery.

| | DevOps (the shared base) | DevSecOps | SRE | Platform engineering |
|---|---|---|---|---|
| Core question | How do we deliver change quickly, safely and learn from it? | How do we make delivery secure by construction? | How reliable must this service be, and how do we run it to that target? | How do we make the right way the easy way for every team? |
| Typical artifacts | Pipelines, flags, small batches, blameless reviews | Scans, SBOMs, signed artifacts, policy rules, threat models | SLIs, SLOs, error budgets, on-call rotas, runbooks, postmortems | Golden paths, templates, self-service portals, shared pipelines |
| Typical team form | Every stream-aligned team | Enabling team and security champions; secure defaults in the platform | Embedded or central SRE team, or SRE practice inside teams | Platform team in X-as-a-Service mode |
| Measure of success | Delivery performance (the DORA metrics) | Fewer exploitable weaknesses reaching production; speed of fixing them | SLO attainment; toil share; incident learning | Adoption, time to first deployment, team satisfaction |
| Owned in this programme | C10 and most of the course | C21 | C22 | C23 (and C25 for observability) |

Three observations follow from the table.

1. **They overlap by design.** The pipeline serves all of them, observability data feeds SRE and security, the platform ships the defaults. If you try to draw sharp walls between them you recreate the silos DevOps was meant to remove.
2. **They differ in focus and in the dominant artifact.** Security is about adversaries and weaknesses; SRE is about user-perceived reliability and the economics of failure; platform is about developer experience and cognitive load. A team asked to do all three will do none well, which is why the specialisms exist.
3. **None replaces the shared base.** SRE does not make development teams free of operational responsibility (a common misreading: "SREs will run it"). DevSecOps does not mean that developers become security specialists. A platform does not remove ownership from the stream-aligned team. Each depends on the DevOps base of shared ownership, automation, measurement and learning.

### 5.2 Where the responsibilities differ in practice

Take one event: Brewbase's checkout slows down after a release.

- **The stream-aligned team** owns the service: it is paged first, can see its dashboards, and can roll back or switch off the flag (shared ownership).
- **SRE practice** defined the SLO that says checkout latency matters and calculates the error budget that this event is consuming; if the budget is exhausted, reliability work takes priority. SRE may help with incident command and coach on alert design.
- **The platform team** provides the pipeline that made rollback a single action, the dashboard template and the alert routing, and fixes platform faults if the cause lies there.
- **Security** is involved only if the slowdown looks like abuse (many failed logins, a burst from one source) and, afterwards, checks whether the cause was a vulnerable dependency or a new attack surface.
- **Observability** is the set of tools and habits that let all of them see the same data.

Responsibilities are *shared with a primary owner*, a pattern worth remembering: for every concern, ask who owns the outcome, who provides the tooling and who advises.

### 5.3 Evaluating a change-management policy

When someone proposes a change policy ("all production changes go to the weekly board", or "no approvals, ship on merge"), evaluate it with five questions, each answerable from evidence.

1. **What does it cost in speed?** Compute the added wait: for a weekly board, an average of 3.5 days and a worst case of 7 days per change, before any review work (section 7.2). Compare with the target lead time.
2. **What does it catch?** Look at the last year's failed changes: would this control have stopped them? In how many cases did a person at the board have information the author did not? If you cannot show any catches, the control is an assumption.
3. **Where does the review happen and who does it?** Closer to the code and sooner is better. Distant review of paperwork is weak.
4. **Does it encourage large batches?** Controls with a long cycle encourage bundling; bundling raises risk.
5. **Does it leave evidence, and is the evidence real?** A pipeline record of what actually ran beats a form describing what should run.

Then compare against alternatives, as in the risk-tiered table in section 4.5. Often the best policy is a combination: a very fast path for standard changes, early expert review for risky ones, and an emergency path, each producing automatic evidence. Measure the result after introducing it: change lead time, change failure rate and time to recover (L09 teaches these) should improve together; if speed rises and failures rise with it, the controls were removed too fast; if neither moves, the controls were not the constraint.

### 5.4 Worked evaluation: the Brewbase proposal

Brewbase's head of engineering proposes: *"Replace the weekly board with peer review plus a pipeline that enforces tests and a security scan. Keep a board only for changes labelled high risk, which need an expert review in the pull request first. Emergency fixes go ahead and are reviewed within two working days."*

Apply the five questions:

1. **Speed:** the weekly board's average wait of 3.5 days disappears for standard changes (minutes to hours instead); high-risk changes still wait for the board but are expected to be few.
2. **Catches:** the proposal moves expert review to the start (in the pull request), where in the C10-LAB05 story it would have involved the database engineer when the script changed; and automatic checks would have rejected a script that differed from the approved one.
3. **Where and who:** in the pull request, by an engineer who knows the code and, for risky changes, an expert.
4. **Batching:** small changes ship immediately, which reduces batch size.
5. **Evidence:** the pipeline records who reviewed, which checks ran and which artifact was deployed.

Remaining risks to name: reviewers may become rubber stamps (measure review depth and defect escapes); the "high risk" label may be abused (define criteria and audit a sample); the emergency path may be overused (report its use). A policy with named risks and a way to measure them is more credible than one that claims to have none.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

### 6.1 The board that approved everything

A company's weekly board approved over ninety-five percent of the changes it saw, usually with minor questions. When the team looked back over a year of failed changes, none had been predicted by the board, and the median change waited five days from ready to approved. They moved ordinary changes to peer review plus pipeline checks, kept a board for a short list of cross-team, high-risk change types, and tracked change failure rate for the next two quarters. The failure rate did not rise, and lead time fell. (Illustrative figures; the important step was to look at the evidence before and after.)

### 6.2 Security as a gate versus security as a service

A security team ran a manual review before every release. It was always late, always under pressure, and found the same classes of problems repeatedly. They rewrote their role: they added dependency and secret scanning to the shared pipeline, wrote secure project templates, trained champions in each team, and kept manual reviews for new designs and high-risk changes. Findings dropped in each review, because the common problems were now caught when the code was written, and the team spent its time on the hard cases.

### 6.3 An error budget changes the argument

A team's checkout service had a 99.9 percent monthly SLO. In the third week, a series of releases burned most of the budget. Under the old way, the product owner and the on-call engineers would have argued about whether the releases were "too risky". Under the policy they had agreed in advance, the remaining budget was low, so feature releases paused and the team spent a week on the two reliability issues that had caused the failures. The conflict between speed and stability was resolved by a rule agreed when nobody was under pressure.

### 6.4 Learning that never reached the backlog

A team held excellent blameless reviews and published detailed documents. Six months later, two of the same incidents recurred, and the documents showed the same recommended action both times. Nobody had owned it; it had been written into the review document, not the backlog. They changed the process: every review ends with actions entered as tickets with an owner and a date, and the first item in the next review is the status of those tickets. Unfinished actions are surfaced to the people who set priorities.

## 7. Technical demonstration

Three small Python programs make the numbers concrete: an error budget calculator, a simulation of the waiting time introduced by a weekly board, and a pipeline evidence record. They use only the standard library; run them in Linux, macOS, WSL2 or Git Bash on Windows.

### 7.1 Error budgets

```bash
mkdir -p ~/c10-l08-demo && cd ~/c10-l08-demo
cat > budget.py <<'EOF'
def error_budget_minutes(slo_percent, days=30):
    total_minutes = days * 24 * 60
    return total_minutes * (1 - slo_percent / 100)

for slo in (99.0, 99.9, 99.95, 99.99):
    print(f"SLO {slo:>5}% over 30 days -> {error_budget_minutes(slo):7.1f} minutes of allowed failure")

# Brewbase checkout: 1,000,000 order attempts in the month, SLO 99.9% succeed
attempts = 1_000_000
allowed_failures = round(attempts * (1 - 0.999))
print(f"checkout: {allowed_failures} failed orders allowed out of {attempts}")
spent = 640
print(f"after {spent} failures, budget left: {100 * (allowed_failures - spent) / allowed_failures:.0f}%")
EOF
python3 budget.py     # python on Windows Git Bash
```

```text
SLO  99.0% over 30 days ->   432.0 minutes of allowed failure
SLO  99.9% over 30 days ->    43.2 minutes of allowed failure
SLO 99.95% over 30 days ->    21.6 minutes of allowed failure
SLO 99.99% over 30 days ->     4.3 minutes of allowed failure
checkout: 1000 failed orders allowed out of 1000000
after 640 failures, budget left: 36%
```

Check one by hand: 30 days × 24 hours × 60 minutes = 43,200 minutes; 0.1% of that is 43.2 minutes. Each extra "nine" cuts the budget by ten (roughly), which is why 99.99% is much more expensive to reach than 99.9%. The 36% left after 640 of 1,000 allowed failures is (1,000 − 640) ÷ 1,000. Note that the numbers are *time-based* for an outage and *count-based* for requests; both are valid ways to express a budget, and the choice depends on how the SLI is defined.

### 7.2 What a weekly board costs in waiting time

```bash
cat > cab_wait.py <<'EOF'
import random

random.seed(7)
DAY = 24 * 60            # minutes
CADENCE = 7 * DAY        # the board meets once a week

def wait_for_next_meeting(ready_minute):
    return (-ready_minute) % CADENCE

samples = [wait_for_next_meeting(random.uniform(0, CADENCE * 52)) for _ in range(100_000)]
mean_days = sum(samples) / len(samples) / DAY
print(f"simulated mean wait for a weekly board: {mean_days:.2f} days (theory: 3.50)")
print(f"worst case: just missed the meeting -> {max(samples) / DAY:.2f} days")
for name, cadence_days in (("daily stand-up approval", 1), ("weekly board", 7), ("fortnightly board", 14)):
    print(f"{name:24} expected wait {cadence_days / 2:4.1f} days, worst case {cadence_days:2d} days (before any review work)")
EOF
python3 cab_wait.py
```

```text
simulated mean wait for a weekly board: 3.50 days (theory: 3.50)
worst case: just missed the meeting -> 7.00 days
daily stand-up approval  expected wait  0.5 days, worst case  1 days (before any review work)
weekly board             expected wait  3.5 days, worst case  7 days (before any review work)
fortnightly board        expected wait  7.0 days, worst case 14 days (before any review work)
```

The model assumes changes become ready at random times and that the meeting covers every ready change, so the wait is uniform from zero to the cadence, with a mean of half the cadence. Real boards may also send changes back or cancel meetings, which only makes it worse. `(-ready_minute) % CADENCE` is the number of minutes until the next multiple of the cadence. The seed makes the simulation repeatable; with another seed the mean differs slightly from 3.50. The point is the order of magnitude: a board that meets weekly adds days of waiting to every change, before anyone has looked at the change.

### 7.3 A pipeline evidence record

This script shows the kind of record a pipeline can write for each deployment, and one rule it enforces (separation of duties).

```bash
cat > evidence.py <<'EOF'
import hashlib
import json

artifact = b"menu-1.4.0 archive bytes"
record = {
    "change": "PR 412: add oat latte behind a flag",
    "author": "dev-a",
    "reviewer": "dev-b",
    "tests": {"unit": "pass", "integration": "pass", "policy": "pass"},
    "artifact_sha256": hashlib.sha256(artifact).hexdigest()[:16],
    "deployed_to": "production",
    "approved_by_policy": "peer review + all checks green",
}
assert record["author"] != record["reviewer"], "separation of duties"
print(json.dumps(record, indent=2))
EOF
python3 evidence.py
```

```text
{
  "change": "PR 412: add oat latte behind a flag",
  "author": "dev-a",
  "reviewer": "dev-b",
  "tests": {
    "unit": "pass",
    "integration": "pass",
    "policy": "pass"
  },
  "artifact_sha256": "33c25779c4df944a",
  "deployed_to": "production",
  "approved_by_policy": "peer review + all checks green"
}
```

The `assert` stops the script if the author and reviewer are the same person: a simple separation-of-duties rule. A real pipeline would write the record to an append-only store and fill it from the actual events of the pipeline, not from literals. The digest is the first 16 hex characters of the SHA-256 of the artifact bytes: it ties the record to exactly what was deployed. Everything here is fake data; the person names and the artifact are invented.

## 8. Hands-on lab

This lesson has **no lab**, by design: it is a concept lesson and the practice of these disciplines belongs to C21, C22, C23 and C25. To practise, run the three demonstrations, change the SLO and cadence values, and complete the practical assignment, which asks you to evaluate a proposed change-management policy against evidence.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| "SRE will run it for us" | SRE misread as operations outsourcing | SRE supports services that meet standards; the owning team stays on the rota and responsible |
| Security scans in the pipeline, still a pre-release security review | DevSecOps tools added without changing the process | Move findings into pull requests; shift the security team's role to enabling and design review |
| A 100% SLO | Reliability treated as absolute | Choose a target users can perceive and the business will fund; use the error budget |
| Scores or SLOs nobody uses | No policy attached to the budget | Agree what happens when the budget is low, before it is low |
| The board approves everything and catches nothing | The control is distant and checks paperwork | Measure catches; move review to the pull request; keep the board for cross-team coordination |
| "No approvals" is declared, and failures rise | Controls removed without replacement | Replace approvals with automated checks and peer review first; monitor change failure rate |
| Postmortem actions never happen | Actions live in a document, not the backlog | Tickets with owner and date in the delivery backlog; review last time's actions first |
| Platform becomes a ticket queue | Treated as a service desk, not a product | Self-service golden paths, documentation, measure time to first deployment |
| Compliance blocks continuous delivery | Controls satisfied manually | Automate evidence from the pipeline; involve compliance early; confirm acceptance with the regulator through your compliance advisers |
| Observability is a purchase, not a practice | Tool installed, no questions asked of it | Define SLIs, dashboards and alert rules per service; use them in reviews |
| Operability only checked at release | Not in the definition of done | Add observable, reversible, documented, secure, owned to the definition of done |

## 10. Best practices

1. **Treat DevSecOps, SRE and platform engineering as extensions of DevOps**, not replacements. Keep one shared base of ownership, automation, measurement and learning.
2. **Shift security left and automate it:** secret and dependency scanning, policy as code, signed artifacts; keep manual review for new designs and high-risk changes.
3. **Give every service SLIs and an SLO below 100%**, compute the error budget and agree in advance what happens when it runs low.
4. **Measure and cap toil;** use the time it frees for engineering that removes more toil.
5. **Build the platform as a product** with customers and golden paths that ship secure, observable defaults; measure adoption and time to first deployment.
6. **Make every deployment observable within minutes**, so a bad change is found by your own signals and not by customers.
7. **Choose change controls by evidence:** price their delay, count what they catch, move review close to the code, and prefer peer review plus automated checks for standard changes.
8. **Use risk-tiered change:** standard, normal and emergency paths, each with its own approval and automatic evidence.
9. **Run the incident lifecycle to the end:** detect, respond, recover and learn, with review actions as owned, dated tickets in the delivery backlog.
10. **Put operability and security in the definition of done,** and let the pipeline produce the audit trail.

## 11. Knowledge check

Answers in `exercises/L08_answers.md`.

1. **(Multiple choice)** Which statement best describes the relationship between SRE and DevOps?
   a) SRE replaces DevOps in mature organisations
   b) SRE is a specific, opinionated way to put DevOps principles into practice
   c) SRE is the job title for the people who run the pipeline
   d) SRE and DevOps are unrelated

2. **(Conceptual)** Define SLI, SLO and error budget and compute the monthly error budget in minutes of full outage for a 99.95% SLO over 30 days.

3. **(Conceptual)** What does "shift left" mean in DevSecOps? Name three security checks that can run in a pipeline and say at which stage each belongs.

4. **(Scenario)** A weekly change advisory board approves every change. Compute the average and worst-case waiting time it adds, and give two other weaknesses of this mechanism for frequent small changes.

5. **(Conceptual)** Summarise, with appropriate caution, what the DORA research found about external change approval compared with peer review and automated checks. What can and cannot be concluded from it?

6. **(Scenario)** Your team holds a blameless review after an outage and lists eight actions in a document. Three months later nothing has changed. What process change makes the learning feed the delivery backlog?

7. **(Practical)** List five operability requirements you would add to a team's definition of done and say what each prevents.

8. **(Scenario)** A regulated company believes continuous delivery is incompatible with its audit requirements. Give three ways the pipeline can produce evidence, and say who should confirm whether the arrangement is acceptable.

9. **(Practical)** For a platform team, give two measures of success and one sign that the platform has become a ticket queue.

## 12. Practical assignment

**Scenario.** Brewbase's head of engineering proposes: *"Abolish the change advisory board. Every change deploys to production automatically when its pull request merges. Emergency fixes need no review at all."* The CEO asks you for an independent evaluation.

**Data (fictional, last 12 months).**

- 240 production changes, all taken to the Thursday weekly board: 190 routine releases through the pipeline, 38 configuration and flag changes, 12 database migrations.
- The board approved 236 and deferred 4 for missing paperwork.
- Median time from "ready" to "approved": 4.0 days; 90th percentile: 6.5 days.
- 18 changes caused a production failure: 7 migrations or data changes, 5 configuration changes, 4 code defects, 2 environment changes.
- The board raised a question before approval on 1 of those 18.
- All code changes had pull request review. The 5 failing configuration changes were made directly on servers and had no review.
- The pipeline currently runs unit tests only. It has no security scan and no policy check.

**Tasks.**

1. Compute the change failure rate, the board's catch rate for failures, and the failure rate by change type (failing changes divided by changes of that type, where the data allow; say where it does not).
2. Answer the five evaluation questions of section 5.3 for the head of engineering's proposal, citing the data.
3. Write your verdict: accept, reject or modify. If you modify, specify a risk-tiered policy with the three paths (standard, normal, emergency), who approves each, what the pipeline must enforce and what evidence it records.
4. Name the three biggest risks that remain in your policy and how you would measure each.
5. Specify three measures you will track for two quarters (use L09's metrics by name) and what result would make you change the policy. Include one safeguard against gaming the measures.

**Acceptance criteria:**

1. The three calculations are correct and the method is shown (for example, 18 ÷ 240 = 7.5%).
2. All five questions are answered with at least one figure from the data each.
3. The verdict is stated, and any modified policy contains the three paths with approvers, pipeline controls and recorded evidence.
4. The proposal's weak points are found: for instance, that migrations account for a large share of failures and need expert review early, that configuration changes outside Git had no review, and that the pipeline has no security or policy gate yet.
5. The remaining risks have measures, and three metrics with decision thresholds are named.
6. The evaluation recommends controls and measurements, and does not blame any individual or team.

Hints: `exercises/L08_hints.md`. Reference solution and marking notes: `exercises/L08_solution.md`.

## 13. Lesson summary

- **DevSecOps, SRE and platform engineering extend DevOps.** Security is built into every stage and enforced by the pipeline; SRE treats reliability as an engineering problem with SLIs, SLOs, error budgets and toil limits ("class SRE implements interface DevOps"); platform engineering makes the right way the easy way with golden paths. They overlap by design and none replaces shared ownership.
- **Observability** is the delivery feedback loop at its longest: metrics, logs and traces that let a team find within minutes whether a change helped or harmed.
- **Change approval:** a weekly board adds on average 3.5 days of waiting and works at a distance from the code; DORA research reported that external approval was not associated with lower change failure and was associated with slower delivery, while peer review with automated checks was associated with better performance (association, not proof). Use risk-tiered change: standard, normal, emergency.
- **Incident lifecycle:** detect, respond, recover, learn. Learning counts only when review actions become owned, dated tickets in the delivery backlog.
- **Operability** (observable, reversible, documented, secure, owned) belongs in the definition of done.
- **Compliance in continuous delivery:** the pipeline can provide a better audit trail, separation of duties and policy evidence than manual forms; whether a regulator accepts it is a question for your compliance advisers.
- **To evaluate a change policy:** price its delay, count what it catches, ask where and by whom the review happens, whether it encourages batching, and whether the evidence is real.

**Next:** C10-L09 begins the measurement module: calculating the DORA metrics from raw data.

## 14. Further learning

All optional.

- **DORA capabilities catalog** (DORA, Google Cloud): research-backed capabilities, including streamlined change approval and monitoring and observability. https://dora.dev/capabilities/
- **DORA research programme and annual reports** (DORA, Google Cloud): the reports behind the findings summarised here; some downloads need a form. https://dora.dev/research/
- **Site Reliability Engineering** (Google, free online): SLOs, error budgets, toil, incident management and postmortem culture. https://sre.google/sre-book/table-of-contents/
- **How They SRE** (Unmesh Gundecha and community): a curated list of first-hand articles from many organisations about SRE, incidents and on-call. https://github.com/upgundecha/howtheysre

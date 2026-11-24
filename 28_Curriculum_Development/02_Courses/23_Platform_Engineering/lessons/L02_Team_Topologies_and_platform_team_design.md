---
id: C23-L02
title: "Team Topologies and platform team design"
course: C23
module: C23-M1
lesson_number: 2
status: draft
validated_on: null
level: specialist
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

The most common failure mode in platform engineering is not technical — it is organisational. Teams that build excellent technology but design the wrong team structure end up with a platform no one uses, a platform team that becomes a bottleneck, or a platform that collapses when key engineers leave. This lesson uses Team Topologies to design a platform team that can sustain itself, scale, and earn adoption.

## 2. Prerequisites

- C23-L01: What platform engineering is and when you need it

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the four team types and three interaction modes and identify them in a sample organisation
2. Design a platform team charter with scope, interfaces, support model, and non-goals
3. Apply Conway's law to predict how a proposed platform architecture will shape team communication
4. Use the CNCF platform engineering maturity model to locate an organisation and choose next steps

## 4. Conceptual explanation

### The four team types (Team Topologies)

Matthew Skelton and Manuel Pais introduced four fundamental team types in Team Topologies (2019):

| Type | Purpose | In Brewbase |
|---|---|---|
| **Stream-aligned** | Delivers a flow of business value end-to-end for a stream of work | orders team, inventory team, payments team |
| **Platform** | Provides a compelling internal service to accelerate stream-aligned teams; reduces their cognitive load | Brewbase Platform team |
| **Enabling** | Helps stream-aligned teams acquire missing capabilities temporarily; coaching and uplift | SRE consultants (C22-L22 consulting model), security guild |
| **Complicated-subsystem** | Manages a system where deep specialisation is required; minimises cognitive load on stream-aligned teams | ML model team (if Brewbase adds recommendations) |

The platform team's job is to make the stream-aligned teams **faster** — not to control them, approve their releases, or audit their code.

### The three interaction modes

| Mode | Description | When to use |
|---|---|---|
| **Collaboration** | Two teams work closely together, shared goals, frequent interaction | During discovery and design; temporary |
| **X-as-a-Service** | One team provides a service (API, golden path) to another; minimal interaction needed | The steady state for platform → stream-aligned |
| **Facilitating** | An enabling team coaches a stream-aligned team to adopt a practice or tool | For capability uplift; temporary |

The platform team's interaction mode with stream-aligned teams should evolve from **collaboration** (while building the first capabilities) to **X-as-a-Service** (when capabilities are stable). If the platform team is permanently in collaboration mode, the platform is not mature enough — it still requires hand-holding.

### Cognitive load as a design constraint

John Sweller's cognitive load theory classifies load as:
- **Intrinsic** — the inherent complexity of the domain (building the orders service is intrinsically complex)
- **Extraneous** — complexity added by poor tooling, unclear interfaces, bad documentation (managing Kubernetes manually is extraneous)
- **Germane** — the effort required to build a mental model (learning the golden path is germane, worth doing once)

The platform team's goal is to **eliminate extraneous cognitive load** for stream-aligned teams. Every ticket process, every undocumented API, every inconsistent tool choice adds extraneous load. Every golden path, every self-service API, every standard reduces it.

### Conway's law and platform architecture

Conway's law: "Any organisation that designs a system will produce a design whose structure is a copy of the organisation's communication structure."

For platform engineering: if the platform team is organised around technical layers (a Kubernetes team, a CI team, a secrets team), their APIs and tools will reflect those layers. Stream-aligned teams will need to interact with 3 teams to onboard a new service. This is extraneous load.

**The inverse Conway manoeuvre**: Design the team structure to match the architecture you want. If you want a unified onboarding experience, have one platform team own the entire golden path — not three separate teams.

**Brewbase application:** The Brewbase platform team should own the full golden path: template → CI → Helm chart → GitOps → monitoring → SLO stub. If the team is split (a "GitOps team" and a "monitoring team"), the golden path breaks at the boundary.

### Platform team charter

A platform team charter defines scope and non-goals before work begins:

```markdown
## Brewbase Platform Team Charter

**Mission:** Reduce stream-aligned team cognitive load by providing
self-service infrastructure, golden paths, and observability defaults.

**Scope (what we own):**
- Developer portal (Backstage)
- Software templates and golden paths
- Self-service infrastructure APIs (Crossplane)
- Multi-tenant Kubernetes platform (kind → production)
- GitOps platform (Argo CD, ApplicationSets)
- Platform metrics and scorecard

**Non-goals (explicitly NOT our job):**
- Approving releases (stream-aligned teams own their release)
- Writing application code for other teams
- Managing cloud billing (FinOps team owns this)
- Providing L1 support for Kubernetes (SRE owns incidents)

**Support model:**
- Self-service: docs + runbooks for all golden paths
- Office hours: Tuesdays 10–11 IST for async questions
- Escalation: #platform-help Slack channel; response SLA: 1 business day

**Success metric:** Stream-aligned team lead time for a new service
  < 2 hours from template to running in dev (measured quarterly).
```

### Support models for platform teams

| Model | Description | When to use |
|---|---|---|
| **Self-service with docs** | Teams read docs and use the platform independently | Mature platform; well-tested golden paths |
| **Office hours** | Regular time slot for async Q&A with platform team | Early adoption; new capabilities |
| **Embedded engineers** | Platform engineers temporarily embed in stream-aligned teams | Complex migrations; major version upgrades |
| **On-call support** | Platform team is on-call for platform incidents | Production platform affecting all teams |

For a GCC platform team (4–6 engineers), the right model is: self-service docs + office hours + #platform-help Slack channel. Dedicated on-call for platform incidents when the platform is in production.

### CNCF platform engineering maturity model

The CNCF model has 5 levels across multiple aspects (provisioning, development, observability, security, artifact):

| Level | Description | Brewbase indicator |
|---|---|---|
| **Level 1: Provisional** | Manual processes; teams depend on heroics | Ticket for every new namespace |
| **Level 2: Operational** | Repeatable processes; not yet self-service | Terraform modules, documented steps |
| **Level 3: Scalable** | Self-service abstractions; teams don't need to understand internals | Crossplane APIs, golden paths |
| **Level 4: Optimising** | Platform measures itself; continuous improvement | DORA metrics, platform adoption metrics |
| **Level 5: Leading** | Platform as a product; industry-leading practices | Full CNCF capability map, scorecard |

For most GCCs starting platform engineering: current level is 1–2; target for year 1 is level 3 on 1–2 capability areas.

### Platform team staffing in India

**Indian IT services context:** Platform teams at Indian IT service companies (Infosys, TCS, Wipro) often originated as DevOps CoEs. They face the challenge of transitioning from project-based to product-based delivery. The platform is often treated as a project (funded for 6 months), which causes the "build everything before shipping" anti-pattern.

**Indian product company and GCC context:** Platform teams at Flipkart, Swiggy, Zepto, and GCCs are more likely to be run as products with dedicated headcount. The GCC platform team typically owns the internal tooling for the GCC's portion of a global product, often including adaptations for Indian infrastructure (Mumbai region, Jio/Airtel connectivity patterns).

## 5. Architecture and working principles

```mermaid
graph TD
    ST1["Stream-aligned: Orders team"]
    ST2["Stream-aligned: Inventory team"]
    ST3["Stream-aligned: Payments team"]
    PT["Platform team\n(X-as-a-Service)"]
    ET["Enabling team\n(SRE consultants)"]
    CS["Complicated-subsystem\n(ML recommendations)"]

    PT -- "golden paths, APIs, portal" --> ST1 & ST2 & ST3
    ET -- "coaching (temporary)" --> ST1 & ST2
    CS -- "recommendations API" --> ST1

    style PT fill:#1565c0,color:#fff
    style ET fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The platform team that became a bottleneck:** A GCC's platform team insisted on reviewing every new service deployment. Their justification: "We need to ensure consistency." Result: they were reviewing 20 pull requests per week, each taking 1–2 days. Lead time for a new service: 3 weeks (1 week for review alone). The fix: replace review with automated policy enforcement (Kyverno) and a golden path that generates policy-compliant scaffolding by default. Lead time dropped to 2 days.

**Conway's law at a Bengaluru GCC:** A GCC had separate teams for "CI/CD," "Kubernetes," and "monitoring." A developer needing a new service had to interact with all three teams: CI team for the pipeline, Kubernetes team for the namespace and RBAC, monitoring team for the dashboard. Lead time: 2–3 weeks. After reorganisation into a single platform team with a golden path: 2 hours.

**The charter that prevented scope creep:** A platform team wrote a charter with explicit non-goals before starting work. Six months later, the security team asked the platform team to own application-level security scanning. The charter's non-goals said: "Security policy is owned by the security team; the platform enforces it, but does not design it." The request was redirected to the security team, and the platform team integrated the security team's policies into the golden path without taking ownership of the policy decisions.

## 7. Technical demonstration

```python
# cognitive_load_calculator.py — estimate cognitive load on a stream-aligned team

TASKS = [
    # (task, type, hours_per_month)
    # type: intrinsic (domain), extraneous (platform/tooling), germane (learning)
    ("Writing application code", "intrinsic", 80),
    ("Writing tests", "intrinsic", 20),
    ("Debugging production incidents", "intrinsic", 10),
    ("Setting up CI pipeline for new service", "extraneous", 6),
    ("Provisioning database via ticket", "extraneous", 4),
    ("Keeping Dockerfile up to date", "extraneous", 2),
    ("Configuring Prometheus alerts manually", "extraneous", 3),
    ("Reading Kubernetes docs for RBAC", "extraneous", 2),
    ("Learning the golden path (once)", "germane", 4),
]

intrinsic = sum(h for _, t, h in TASKS if t == "intrinsic")
extraneous = sum(h for _, t, h in TASKS if t == "extraneous")
germane = sum(h for _, t, h in TASKS if t == "germane")
total = intrinsic + extraneous + germane

print(f"Cognitive load breakdown (hours/month):")
print(f"  Intrinsic (domain work): {intrinsic}h ({100*intrinsic/total:.0f}%)")
print(f"  Extraneous (platform/tooling friction): {extraneous}h ({100*extraneous/total:.0f}%)")
print(f"  Germane (learning): {germane}h ({100*germane/total:.0f}%)")
print(f"  Total: {total}h")
print(f"\nTarget: extraneous < 10% = {0.1*total:.0f}h/month")
print(f"Current: {extraneous}h/month ({100*extraneous/total:.0f}%)")
if extraneous > 0.1 * total:
    print("ACTION: Platform investment is justified")
```

## 8. Hands-on lab

There is no technical lab for this lesson. The lab work is in C23-L03 (product brief).

**Design exercise:** For the Brewbase organisation (3 stream-aligned teams: orders, inventory, payments; 1 platform team candidate), design: (1) a platform team charter with scope, non-goals, and support model; (2) a diagram showing team types and interaction modes; (3) the inverse Conway manoeuvre — what platform architecture does the team structure suggest? Identify one place where the team structure might cause a Conway's law problem.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Platform team reviews every change | Platform becomes a bottleneck; lead time increases | Automate policy enforcement; replace review with guardrails |
| Non-goals not written down | The platform team absorbs all operational work over time | Write the charter before starting; share with all stakeholders |
| Interaction mode stays at "collaboration" | Teams cannot operate independently; platform team is overwhelmed | Invest in self-service docs; automate the hand-holding |

## 10. Best practices

1. **Write the charter before the first line of code** — scope and non-goals prevent scope creep; non-goals are as important as goals.
2. **Plan the interaction mode evolution** — start with collaboration to discover what teams need, then systematically reduce interaction needed as golden paths mature.
3. **Apply the inverse Conway manoeuvre** — if you want a seamless golden path, have one team own the full path; split ownership breaks the developer experience.
4. **Use the CNCF maturity model for roadmap** — it gives a common language with leadership and a structured path from level 1 to level 3.
5. **Measure cognitive load** — survey stream-aligned teams quarterly: "How much time do you spend on operational tasks that are not core to your product?" This is the platform team's primary KPI.

## 11. Knowledge check

1. The correct steady-state interaction mode between a platform team and stream-aligned teams is:
   a) Collaboration — the two teams work closely on every deployment
   b) X-as-a-Service — the platform team provides stable APIs and golden paths that teams can use independently with minimal interaction
   c) Facilitating — the platform team coaches the stream-aligned teams
   d) Consultation — the platform team is available for questions when needed

2. Conway's law predicts that a platform built by a "Kubernetes team" and a "CI team" will:
   a) Be faster because it has specialised owners for each layer
   b) Require developers to interact with both teams to onboard a new service, adding extraneous cognitive load — the architecture reflects the communication structure
   c) Automatically integrate Kubernetes and CI into a seamless golden path
   d) Have lower toil because each team owns its area

3. A platform team charter's non-goals are valuable because:
   a) They reduce the platform team's workload immediately
   b) They prevent scope creep: without explicit non-goals, the platform team absorbs all operational work over time — work that belongs to other teams
   c) They are required by the CNCF maturity model
   d) They define the platform team's on-call responsibilities

4. The difference between an enabling team and a platform team is:
   a) Enabling teams build technology; platform teams provide strategy
   b) Enabling teams provide temporary coaching and capability uplift for stream-aligned teams; platform teams provide permanent self-service capabilities (the interaction mode is different — facilitating vs. X-as-a-Service)
   c) Enabling teams are smaller; platform teams have more engineers
   d) Enabling teams own observability; platform teams own infrastructure

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Apply the CNCF platform engineering maturity model to your organisation (or Brewbase pre-platform): for each of the 5 capability areas (provisioning, development, observability, security, artifacts), identify the current level and the next-level requirement. Which capability area has the highest gap between current and desired level?
2. Design the platform team charter for Brewbase using the template from this lesson. Include: mission, scope, non-goals, support model, and the primary success metric. Share it with two colleagues and ask: "Is there anything you expected to be in scope that is listed as a non-goal?" Revise based on feedback.
3. Research Team Topologies case studies at Indian product companies. How is the team structure at Swiggy, Flipkart, or Razorpay organised? Do they use Team Topologies vocabulary? What team type is their SRE team (enabling or platform)?

## 13. Lesson summary

Team Topologies provides the vocabulary and patterns for designing platform team structures that work. The four team types — stream-aligned, platform, enabling, complicated-subsystem — define purpose, not technology. The three interaction modes — collaboration, X-as-a-Service, facilitating — evolve as the platform matures: start with collaboration, graduate to X-as-a-Service. Conway's law predicts that team structure shapes platform architecture; the inverse Conway manoeuvre says to design the team structure to match the architecture you want. Write the platform team charter before building — scope and non-goals prevent the platform team from becoming a bottleneck. The CNCF maturity model maps the path from manual ticket ops to a leading platform practice.

## 14. Further learning

- [Team Topologies book (Skelton & Pais)](https://teamtopologies.com/) — foundational text
- [CNCF Platform Engineering Maturity Model](https://tag-app-delivery.cncf.io/whitepapers/platform-eng-maturity-model/) — structured progression framework
- [Inverse Conway manoeuvre (Martin Fowler)](https://martinfowler.com/bliki/ConwaysLaw.html) — blog post
- [Team Topologies patterns](https://teamtopologies.com/key-concepts) — reference patterns

---
id: C22-L01
title: "What SRE is and how it implements DevOps"
course: C22
module: C22-M1
lesson_number: 1
status: draft
validated_on: null
level: intermediate
type: concept
estimated_minutes: 80
---

## 1. Lesson introduction

Google's Site Reliability Engineering team was formed in 2003 when Ben Treynor Sloss was asked to run Google's production systems. His answer was to hire software engineers and have them do what had previously been done by operations people — but to treat operations as a software engineering problem. The resulting practices, published in the SRE book (2016) and the SRE workbook (2018), have become the most widely adopted reliability model in the industry. This lesson explains what SRE is, why it exists, how it relates to DevOps and platform engineering, and how the Brewbase application is used throughout C22 to make every concept concrete.

## 2. Prerequisites

- C10-L08: DevOps culture and CALMS

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the core SRE principles and the problems they solve
2. Compare SRE, DevOps, platform engineering, and operations by responsibility and incentive
3. Evaluate SRE team topologies for a given organisation
4. Describe how SRE roles and titles appear in product companies, startups, and global capability centres

## 4. Conceptual explanation

### Why SRE exists

Before SRE, the operations team's job was to keep systems stable. The development team's job was to ship features. These goals are in direct tension: every change is a source of instability; every stability requirement slows change. The result is a wall between development and operations, long deployment cycles, and a culture where operations engineers resist changes and development engineers blame operations for slow releases.

SRE breaks this by giving operations a charter: class the work as software engineering, eliminate the toil that keeps systems running, and define reliability as a product requirement with measurable targets — not an aspiration.

### The core SRE principles

Google's SRE book defines five principles:

1. **Embracing risk** — 100% availability is the wrong target; pursuing it costs more than the marginal value. The correct target is "reliable enough to retain users."
2. **Service level objectives** — reliability is quantified as SLOs, not "it's working." SLOs create a shared language between development and operations.
3. **Eliminating toil** — work that is manual, repetitive, and automatable is called toil. SREs must spend no more than 50% of their time on toil; the rest is engineering work.
4. **Monitoring and alerting** — pages must be actionable; dashboards must answer questions. Alerting on symptoms, not causes.
5. **Automation and simplicity** — if a human must do something regularly, automate it. Complexity is the enemy of reliability.

### SRE as an implementation of DevOps

DevOps is a philosophy (CALMS: Culture, Automation, Lean, Measurement, Sharing). SRE is an opinionated implementation:

| DevOps principle | SRE implementation |
|---|---|
| Culture | Error budgets align development and SRE incentives |
| Automation | 50% toil limit drives automation investment |
| Lean | Production readiness reviews before launch |
| Measurement | SLIs, SLOs, error budgets as first-class metrics |
| Sharing | Postmortems shared openly; on-call rotations shared with development |

### SRE team topologies

| Topology | How it works | Best for |
|---|---|---|
| **Centralised SRE** | A single SRE team owns production reliability for all services | Organisations with 10–50 engineers; clear ownership |
| **Embedded SRE** | SREs are assigned to product teams and rotate back to a central team | Large organisations needing reliability culture propagation |
| **Platform-aligned SRE** | SRE is part of the platform team; defines standards and builds tools | Organisations with strong platform engineering |
| **Consulting SRE** | SRE provides consultation, review, and incident support; services are owned by teams | Mature DevOps organisations with high team autonomy |

### SRE vs DevOps vs Platform Engineering vs Operations

| Dimension | SRE | DevOps engineer | Platform engineer | Traditional ops |
|---|---|---|---|---|
| Primary mandate | Reliability of production services | Speed of delivery | Developer productivity | Uptime |
| Key metrics | SLO, error budget | Deployment frequency, MTTR | DORA metrics, platform adoption | Uptime, ticket count |
| Relationship to dev | Partner with error-budget contract | Embedded in teams | Provides tools and platforms | Separate gate |
| On-call | Yes, owns the pager | Often | Rarely | Yes |
| Career path in India | Strong demand at product cos, GCCs (Swiggy, Flipkart, Razorpay, Juspay, Myntra SRE teams) | Very common | Growing rapidly | Declining |

### SRE roles and titles in the industry

In India's tech ecosystem:
- **SRE / Site Reliability Engineer**: common at product companies and their GCCs
- **Platform SRE**: reliability focus within a platform team
- **Production Engineer**: Meta's equivalent of SRE
- **Infrastructure Engineer with SRE focus**: common in cloud-first startups
- **DevOps + SRE hybrid**: common in mid-sized companies that do not have distinct SRE headcount

### How Brewbase is used in C22

Brewbase is a coffee shop ordering application running on Kubernetes. It has:
- An `orders-api` (REST API, Node.js)
- An `inventory-api` (gRPC, Go)
- A `worker` service (order processing, Python)
- A PostgreSQL database
- Failure switches (environment variables: `FAIL_DB_POOL_SIZE`, `WORKER_CRASH_RATE`, `INVENTORY_LATENCY_MS`, `BAD_CONFIG_KEY`) that inject faults on demand

Throughout C22, every SRE concept is applied to Brewbase:
- SLIs measure the order placement and menu browsing journeys
- Error budgets are spent when Brewbase incidents occur
- Incidents are simulated with the failure switches
- Load tests measure Brewbase's breaking point
- Chaos experiments test its resilience

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "SRE feedback loop"
        SLO[SLO\nreliability target]
        BUDGET[Error budget\nquantified risk]
        ALERT[Burn-rate alert\nsymptom detection]
        INCIDENT[Incident\ndetect and mitigate]
        POSTMORTEM[Postmortem\nlearning]
        TOIL[Toil reduction\nautomation]
        PRR[Production readiness\nchange safety]
    end

    SLO --> BUDGET --> ALERT --> INCIDENT --> POSTMORTEM
    POSTMORTEM --> TOIL --> PRR --> SLO
```

## 6. Real-world engineering examples

**The 50% rule that changed hiring:** At Google, the SRE team had a strict rule: if SREs spent more than 50% of their time on toil, development teams were required to take back some of the operational work. This created a powerful incentive for development teams to build reliable, automatable systems — the alternative was doing the ops work themselves.

**The error budget meeting that unlocked a release freeze:** An Indian fintech's SRE team and product team were in conflict: product wanted to ship a new payment feature; SRE said the system had burned 60% of its monthly error budget and wanted a freeze. The resolution came from the error budget policy, which both teams had signed: at 60% budget burn, the team could ship only if they moved planned reliability improvements into the sprint. The meeting ended in 30 minutes. The policy replaced the argument.

**The embedded SRE at a global capability centre:** A GCC in Bengaluru supporting a European bank tried centralised SRE. Within 6 months, the SRE team was overwhelmed with incidents and change requests from 12 product teams. They shifted to an embedded model: one SRE per 3 product teams, with a weekly SRE chapter meeting. Alert noise dropped 40% in the first quarter as embedded SREs tuned alerts with the teams.

## 7. Technical demonstration

This is a concept lesson. The technical work begins in C22-L02.

```bash
# Preview: the Brewbase failure switches used throughout C22
# (run from the kind cluster after Brewbase is deployed)

# Inject a database pool exhaustion fault
kubectl set env deployment/orders-api FAIL_DB_POOL_SIZE=true -n brewbase-production

# After observing the effect:
kubectl set env deployment/orders-api FAIL_DB_POOL_SIZE=- -n brewbase-production

# Inject worker crash rate
kubectl set env deployment/worker WORKER_CRASH_RATE=0.5 -n brewbase-production

# Inject inventory latency
kubectl set env deployment/inventory-api INVENTORY_LATENCY_MS=300 -n brewbase-production

# Brewbase endpoints used in SLI definitions:
# GET /api/orders       → order placement SLI
# GET /api/menu         → menu browsing SLI
# GET /health           → excluded from SLIs (health check traffic)
```

## 8. Hands-on lab

No lab in this lesson. The first lab is C22-LAB02 (toil audit).

Review the Brewbase architecture diagram in the C22 course overview and explore the kind cluster setup guide. Familiarise yourself with the Brewbase endpoints and the failure switches before beginning C22-L02.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Clarification |
|---|---|---|
| Treating SRE as "ops with a better title" | SRE work devolves into ticket-queue management | SRE is defined by the 50% engineering-time rule; toil work beyond 50% must be pushed back |
| Setting SLO = SLA | Leaves no margin; every SLO breach is a customer-facing failure | SLO must be stricter than SLA to provide a warning buffer |
| Applying SRE principles without error-budget policy | No shared incentive; SRE and product teams remain in conflict | The policy is what makes the error budget actionable |

## 10. Best practices

1. **Start with one SLO, not twenty** — a team new to SRE should define one SLO for their most important user journey, build the error-budget policy, and iterate.
2. **The 50% toil limit is a forcing function** — if the team is above 50% toil, that is a signal to fix the systems, not to hire more SREs.
3. **SRE is a practice, not a team** — the best SRE outcomes come from embedding reliability practices in development teams, not from having a separate team that "does reliability."

## 11. Knowledge check

1. The SRE principle "embracing risk" means:
   a) SREs intentionally introduce faults to test system resilience
   b) 100% availability is the wrong target; reliability is a product requirement with a cost and an optimal level, not an aspiration to maximise
   c) Releasing frequently is safer than infrequent releases because each change is smaller
   d) Teams should accept incidents as unavoidable and focus only on MTTR

2. The 50% toil limit in SRE is enforced by:
   a) Automated toil detection tooling that blocks tickets above the threshold
   b) If SREs spend more than 50% on toil, development teams are required to take back operational work, creating a direct incentive for systems to be reliable and automatable
   c) A PagerDuty rule that stops routing pages after 50% of the week is consumed
   d) The SRE manager blocks new project assignments until toil drops

3. The key difference between SRE and a traditional operations team is:
   a) SRE teams use Kubernetes; operations teams use VMs
   b) SRE treats operational problems as software engineering problems, invests engineering time to eliminate toil, and uses SLOs to align incentives with development teams
   c) SRE teams do not carry pagers; operations teams do
   d) SRE is a consulting function; operations owns the production systems

4. An embedded SRE topology is best suited to:
   a) Small organisations with a single product and no dedicated SRE budget
   b) Large organisations where reliability culture needs to be propagated to product teams through direct partnership, with SREs rotating between teams and a central chapter
   c) Organisations where all services are owned by one team
   d) Startups that want to hire a single SRE to cover all reliability work

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Research how three Indian product companies (Swiggy, Razorpay, Flipkart, or others of your choice) describe their SRE or reliability engineering practices. What SRE principles do they emphasise? What topology do they appear to use? What reliability metrics do they report publicly?
2. Read Google's "My Philosophy on Alerting" (Rob Ewaschuk, available in the SRE book's appendix). List the five most important recommendations and explain how each would apply to the Brewbase application's existing monitoring.
3. For a team of 8 engineers maintaining 4 Brewbase services (orders-api, inventory-api, worker, and a new loyalty-points service), propose an SRE engagement model. Justify your choice of topology, describe the on-call rotation, and explain how the error-budget policy would work between the development team and the SRE function.

## 13. Lesson summary

SRE treats operations as a software engineering problem and resolves the development-operations conflict with error budgets: a quantified risk allowance that aligns both teams' incentives. The five core principles — embracing risk, SLOs, eliminating toil, symptom-based monitoring, and automation — form a feedback loop that continuously improves reliability. SRE is an implementation of DevOps with specific, opinionated practices. Team topologies range from centralised to embedded; the right choice depends on organisation size and maturity. In India's tech ecosystem, SRE is a rapidly growing career path at product companies and GCCs.

## 14. Further learning

- [Google SRE book](https://sre.google/sre-book/table-of-contents/) — the foundational text
- [Google SRE workbook](https://sre.google/workbook/table-of-contents/) — practical implementation
- [How SRE relates to DevOps](https://sre.google/workbook/how-sre-relates-to-devops/) — comparison essay
- [DORA State of DevOps Report](https://dora.dev/research/) — empirical data on reliability practices

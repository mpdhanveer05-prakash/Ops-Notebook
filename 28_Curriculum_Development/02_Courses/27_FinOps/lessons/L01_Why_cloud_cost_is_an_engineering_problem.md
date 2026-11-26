---
id: C27-L01
title: "Why cloud cost is an engineering problem"
course: C27
module: C27-M1
lesson_number: 1
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

In a data centre, infrastructure is a capital expense: buy servers, depreciate them over 3-5 years, budget annually with procurement. In the cloud, infrastructure is an operational expense: every API call, every byte stored, every VM running costs money right now. This change — from fixed capital to variable operational spend — means engineers make financial decisions dozens of times per day without realising it. A new S3 bucket, a debug log level left on in production, a cross-region API call added to the critical path: each is a cost decision. FinOps is the discipline that makes this visible and manageable.

## 2. Prerequisites

- C16-L24: Cloud provider overview
- Ability to explain compute, storage, and network services of at least one cloud provider

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how variable, decentralised cloud spending differs from fixed data-centre budgeting
2. Describe the FinOps principles, phases (Inform, Optimize, Operate), domains and core personas
3. Identify which engineering decisions drive the largest share of a typical cloud bill
4. Assess an organisation's FinOps maturity using the crawl-walk-run model and recommend a first step

## 4. Conceptual explanation

### From capital to operational expense

Traditional IT budgeting:
- Annual cycle: request budget → procurement → 6-month delivery → 5-year depreciation
- Finance controls spend before it happens
- Engineers request capacity; finance approves
- Over-provisioning is free (you paid for the hardware already)

Cloud budgeting:
- Spend happens the moment a resource is created
- Engineers with AWS credentials can create $100,000/month of resources in 10 minutes
- Under-utilisation is not free (you pay for idle VMs)
- Over-provisioning multiplied across 500 engineers compounds quickly

**The decentralisation problem:** In a data centre, one procurement team owns purchasing. In the cloud, every engineer with an IAM user or cloud login can spin up resources. The traditional financial control mechanism (approve-before-purchase) does not work at this speed and scale.

**Cost as a non-functional requirement:** Performance, reliability, and security are established non-functional requirements — they appear in design documents and are measured in production. Cost is not. A system that meets its SLO but costs 10× what a reasonable design would cost has a defect — an engineering defect, not a finance defect. FinOps argues that cost is a software quality attribute, the same as latency and availability.

### The FinOps Framework

The FinOps Foundation (a Linux Foundation project) maintains the FinOps Framework — a set of principles, phases, domains, and personas that describe how to do cloud financial management.

**FinOps Principles:**

1. **Teams need to collaborate** — engineering, finance, product, and procurement must work together; FinOps is not a finance-only or engineering-only activity
2. **Everyone takes ownership of their cloud usage** — the team that creates cost is responsible for understanding and optimising it
3. **A centralised team drives FinOps** — a FinOps practitioner or team coordinates, educates, and sets standards
4. **FinOps data should be accessible and timely** — cost data must reach engineers within 24-48 hours; monthly billing reviews are too late to act
5. **Business value drives decisions** — cost savings that reduce revenue or velocity are not savings; optimise for value, not pure cost reduction
6. **Take advantage of the variable cost model** — the cloud's ability to scale down (not just up) is a feature; use it

**FinOps Phases:**

| Phase | Description | Key activities |
|---|---|---|
| **Inform** | Understand current spend | Cost allocation, tagging, dashboards, anomaly detection |
| **Optimize** | Reduce waste and rate | Rightsizing, commitments, spot usage, architecture changes |
| **Operate** | Make it systematic | Automation, review cadence, KPIs, culture |

Organisations cycle through these phases continuously — Inform → Optimize → Operate → Inform (find new waste) → repeat.

**FinOps Domains:**

The FinOps Framework organises capabilities into domains:
- **Understanding cloud usage and cost** (billing data, allocation, anomaly detection)
- **Quantifying business value** (unit economics, forecasting)
- **Optimising cloud usage and cost** (rightsizing, commitments, rate optimisation)
- **Managing the FinOps practice** (cadence, culture, tools)

### FinOps Personas

FinOps requires multiple teams with different motivations:

| Persona | Role | FinOps concern |
|---|---|---|
| **FinOps Practitioner** | Central coordinator | Runs the FinOps practice; builds reports; sets standards |
| **Engineering** | Creates and owns infrastructure | Rightsizing, cost-aware design, acting on recommendations |
| **Finance** | Budgets, forecasts, accounting | Accurate allocation, commitments, chargeback |
| **Product** | Owns business metrics | Unit cost, cost per feature, ROI of cloud spend |
| **Procurement** | Negotiates contracts | Commitment purchases, enterprise agreements |
| **Leadership** | Sets strategy and culture | FinOps priority, accountability culture |

### Which engineering decisions drive cost?

For a typical cloud-native application like Brewbase:

| Decision | Typical cost driver | % of bill |
|---|---|---|
| Compute instance type and size | VM/node cost | 40-60% |
| Data storage and retention | S3, EBS, RDS storage | 15-25% |
| Data transfer (egress, cross-zone, NAT) | Network charges | 10-20% |
| Managed service choice | RDS vs self-hosted PostgreSQL | 5-15% |
| Log and observability volume | Logging ingestion and retention | 5-15% |
| Idle/over-provisioned resources | Under-utilised VMs, unattached volumes | 10-30% |

The largest controllable driver is almost always **compute over-provisioning** — instances and node pools sized for peak load running at 10-15% CPU average utilisation.

### FinOps Maturity: Crawl, Walk, Run

The FinOps Foundation describes maturity in three levels:

**Crawl:**
- Basic cost visibility (can see total spend by account)
- Some tagging (but incomplete coverage)
- Reactive — responding to budget alerts after overspend
- Monthly cost review

**Walk:**
- Full cost allocation with showback
- Regular anomaly detection (automated)
- Starting commitments (some reserved capacity)
- Weekly cost review; engineers own their cost
- Some automation (non-production scheduling)

**Run:**
- Unit economics (cost per order, cost per active user)
- Automated guardrails (expiry of ephemeral environments, auto-rightsizing)
- Commitment optimisation at portfolio level
- Real-time cost feedback in CI/CD pipelines
- Engineering teams self-serve on cost data

**Recommendation for most organisations:** Start at Crawl with one clear first step — usually tagging and a cost visibility dashboard. Do not attempt to implement all three phases simultaneously.

### FinOps in Indian IT services vs. product companies

In Indian IT services companies (Infosys, Wipro, TCS, HCL), FinOps appears as:
- **Client cost reports**: preparing monthly cloud cost summaries for clients, explaining variances
- **Managed service cost governance**: optimising client cloud environments as a service
- **Cloud migration cost estimation**: estimating TCO before and after migration projects

In product companies (Swiggy, Razorpay, Zepto, CRED):
- **Unit economics**: cost per order, cost per transaction, cost per active user
- **Internal showback**: allocating cloud cost to product teams
- **Self-service FinOps**: engineers own their team's cost

Both require the same underlying skills; the audience and reporting format differ.

## 5. Architecture and working principles

```mermaid
graph TD
    INFRA["Engineering\n(creates resources)"]
    BILL["Cloud Provider\n(meters usage)"]
    FOCUS["FOCUS billing data\n(normalised)"]
    DASH["Cost dashboards\n(Grafana / provider console)"]
    REVIEW["Weekly FinOps review"]
    ACT["Engineering action\n(rightsize, optimise)"]

    INFRA -->|"creates VMs, storage, network"| BILL
    BILL -->|"billing export"| FOCUS
    FOCUS -->|"query and aggregate"| DASH
    DASH -->|"anomaly alert"| REVIEW
    REVIEW -->|"recommendation"| ACT
    ACT -->|"infrastructure change"| INFRA

    style FOCUS fill:#e65100,color:#fff
    style REVIEW fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Monzo's FinOps culture:** Monzo (UK neobank) publishes their cloud cost breakdown annually. Their engineering team owns cost by feature team — each team sees their cloud spend weekly. Engineers are on-call for cost spikes the same way they are on-call for latency spikes. This culture was built incrementally: first, cost visibility (Inform); then, rightsizing campaigns (Optimize); then, automated guardrails on non-production environments (Operate).

**The forgotten test cluster incident:** A Brewbase engineering team created a 10-node Kubernetes cluster for a load test. The load test ran for 3 hours. The cluster was not deleted. It ran for 6 weeks before anyone noticed — $4,200 in wasted spend. The fix: a Kubernetes CronJob that sends a Slack alert for any cluster in the `staging` or `test` account not tagged with an `expires-on` date, plus an automated deletion policy after the expiry date passes.

## 7. Knowledge check

1. Cloud spending is described as an "engineering problem" rather than a "finance problem" because:

   a) Finance teams do not understand cloud pricing models
   b) Engineers make the decisions that determine cloud cost — which instance type, which storage class, whether to cache a response or query the database, whether to use cross-zone or same-zone architecture; finance can set a budget but cannot change the cost without changing the engineering decisions; a finance team that finds a 40% idle-compute cost cannot fix it — the engineering team must rightsize; FinOps argues that engineers should understand the cost implications of their technical decisions the same way they understand the performance or reliability implications
   c) Cloud providers only provide cost reports in formats that engineers can read
   d) Finance teams are blocked by IAM policies from accessing cloud billing data

2. The FinOps "Inform" phase precedes "Optimize" because:

   a) Cloud providers require a minimum of 3 months of data before optimisation recommendations are available
   b) You cannot optimise what you cannot see — without cost allocation, tagging, and dashboards, there is no way to know which resources are over-provisioned, which teams are spending the most, or whether a change made last week reduced cost; the Inform phase establishes the baseline; without it, optimisation efforts are guesswork and savings cannot be verified; the cycle repeats: after optimising, you return to Inform to find the next layer of waste
   c) Commitments and reserved instances require 12 months of historical data to calculate
   d) The Optimize phase requires a dedicated FinOps team to have been hired first

3. The crawl-walk-run maturity model recommends starting with:

   a) Purchasing 1-year reserved instances to reduce rate before optimising usage
   b) Cost visibility and tagging — a "crawl" organisation cannot even see which team is spending what; without tagging (cost centre, team, environment, service) and a cost dashboard, every FinOps action is blocked because there is no way to allocate cost to owners or verify that optimisations worked; the first step is always "see the cost clearly" before trying to optimise it
   c) Implementing automated rightsizing using VPA recommendations across all clusters
   d) Hiring a FinOps team and running weekly cost reviews before any technical changes

4. In Indian IT services companies, FinOps typically appears as:

   a) Cost per transaction reporting for internal product development
   b) Client cloud cost reports, managed-service cost governance, and cloud migration TCO estimation — IT services companies manage cloud environments on behalf of clients; they are accountable for explaining cost variances, optimising client spend as a deliverable, and estimating cloud costs in pre-sales proposals; the FinOps skills are identical to those in a product company (read billing data, allocate costs, find waste) but the stakeholder is an external client rather than an internal product team
   c) FinOps is primarily a product-company discipline; IT services companies focus on traditional data-centre cost management
   d) Procurement negotiation with cloud providers on behalf of multiple clients simultaneously

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Assess Brewbase's current FinOps maturity: given that Brewbase has (a) a single AWS account for all environments, (b) no consistent tagging, (c) a monthly billing email sent to the CTO, and (d) no rightsizing work done in the past year — place Brewbase on the crawl-walk-run scale. Identify the single highest-value first step and explain why you chose it over alternatives.
2. Research the FinOps Foundation's current list of capabilities at finops.org. How many capabilities are in the current Framework version? Pick one capability that is relevant to a 10-person startup and explain what "crawl" looks like for that capability in practice.
3. For Brewbase's order placement flow: list every cloud resource that is created, read, written, or deleted when a customer places a single order (consider: load balancer, Kubernetes node, containers, PostgreSQL, Kafka, Valkey, object storage). For each, identify the pricing dimension (hourly, per request, per GB, per GB transferred). Which three are likely the largest cost contributors at scale?

## 9. Lesson summary

Cloud computing changes infrastructure from capital expense (buy once, depreciate) to operational expense (pay per use, per second). This shift means engineers make financial decisions constantly — instance type selection, storage class choice, logging verbosity — without a finance approval step. FinOps is the discipline that makes cloud cost a shared responsibility: engineering (creates cost), finance (budgets and allocates), product (measures business value), and a central FinOps practitioner (coordinates and educates). The FinOps Framework structures the work into three phases (Inform, Optimize, Operate) and a crawl-walk-run maturity model. The first priority is always visibility — you cannot optimise what you cannot see.

## 10. Further learning

- [FinOps Foundation: finops.org](https://www.finops.org/)
- [FinOps Framework documentation](https://www.finops.org/framework/)
- [Cloud FinOps — Storment & Fuller (O'Reilly book)](https://www.oreilly.com/library/view/cloud-finops/9781492054610/)
- [Google Cloud Architecture Center: FinOps](https://cloud.google.com/architecture/finops)

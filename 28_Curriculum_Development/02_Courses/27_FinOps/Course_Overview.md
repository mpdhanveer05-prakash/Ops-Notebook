# C27 FinOps and Cloud Cost Engineering: Course Overview

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml)

## The problem space

In a data centre, cost was decided once a year in a purchase order. In the cloud, it is decided continuously by
whoever writes infrastructure code, picks an instance size, sets a log level or adds a cross-zone call. Spend scales
with usage and with mistakes, the invoice arrives weeks later, and the people who could fix a problem rarely see it.

FinOps is the practice that closes that loop: engineering, finance, product and procurement share timely cost data,
make trade-offs together and hold teams accountable for the cost of what they run. For engineers this is not
accounting. It is reading usage data, finding the change that caused a spike, sizing systems from measurements,
choosing architectures with cost as a constraint and automating guardrails, which are all engineering skills.

The course runs on two kinds of evidence. Most labs use twelve months of course-provided sample billing data in the
FOCUS format for a fictional multi-cloud Brewbase estate, large enough to make rightsizing and commitment decisions
realistic and free to use. Kubernetes labs run Brewbase on kind with OpenCost and a custom price sheet, so learners
see cost allocation from nodes to pods to teams on a real cluster.

## Where the course sits

- **Before:** C16 Cloud Computing Fundamentals introduces cost concepts; C17, C18 and C19 teach each provider's native
  cost tools (cost explorers, budgets, anomaly detection, rightsizing recommenders, tag policies). C15 Kubernetes is
  needed for modules 5-7.
- **This course owns:** the FinOps Framework and FOCUS, allocation and tagging strategy, showback and chargeback,
  budgets, forecasting and anomaly management as practices, rightsizing method, commitment and spot strategy,
  Kubernetes cost (OpenCost), unit economics, cost-aware architecture and cost automation.
- **After:** C23 Platform Engineering surfaces cost in the developer portal and tenant onboarding; C20 Multi-Cloud uses
  FOCUS to compare providers; project P23 builds a cost optimisation platform.

## What the job market says

- The research did not find FinOps as a frequently named skill in its own right; cost ownership appears in **senior**
  descriptions. In India, senior roles (7-11 years) explicitly "own SLOs/DR/cost", and Staff+ roles internationally own
  "cost/capacity".
- The research module rates FinOps as valued for Cloud, Cloud DevOps and Platform engineers and increasingly listed as
  "preferred" in senior postings; budgets, tagging and rightsizing are called mandatory for all cloud roles.
- **Kubernetes** (58.7% / 76.2%) and **Terraform** (35.9% / 61.9%) dominate infrastructure postings, so the course
  spends a full module on Kubernetes cost and enforces tagging through Terraform.
- Certifications (including FinOps certifications) are never mandatory in the analysed postings; the course does not
  teach to an exam.

The result is a course that is **optional on most paths and recommended for Cloud and Cloud DevOps**, weighted towards
the engineering half of FinOps (data, allocation, optimisation, automation) rather than procurement and finance process.

## What learners build

1. A local FOCUS cost-data pipeline with Grafana dashboards (M1)
2. A tagging standard enforced in Terraform pull requests and a reconciled monthly showback (M2)
3. A forecast, a pull-request cost estimate and an anomaly detector with a triage runbook (M3)
4. A ranked rightsizing and waste plan and a redesigned data-transfer model (M4)
5. A commitment-portfolio recommendation and an interruption-tolerant spot worker (M5)
6. OpenCost allocation for Brewbase on kind and a measured request reduction (M6)
7. A cost-per-order dashboard, an architecture cost ADR and automated cost guardrails (M7)

## How it is taught

- **Data first.** Every concept is met first as a question about the sample data ("which team owns this spend?") and
  then as a framework term.
- **Reconcile everything.** Labs check answers against invoice totals with provided checker scripts; mismatches are
  treated as bugs, as they are in real FinOps work.
- **Engineering levers before rate levers.** Rightsizing and waste removal come before commitments, and the
  troubleshooting lab C27-LAB11 shows what happens when that order is reversed.
- **Lab tiers.** `local` for data work (Python, DuckDB, SQL), `local-containers` for PostgreSQL and Grafana,
  `local-k8s` for OpenCost; optional `cloud-free` extensions for budgets in your own account. No lab requires spend.
- **Theory/practice balance.** About 30% explanation, 70% hands-on. Concept-only lesson: C27-L01.
- **Troubleshooting.** From module 2 on, every module has a lab that starts from a broken report, dataset or
  cluster (C27-LAB06, LAB08, LAB11, LAB13, LAB16, LAB19).

## Out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Provider-native cost tools, budgets, tag policies and recommenders, step by step | C17, C18, C19 |
| Cost concepts at an introductory level | C16 |
| Requests, limits, autoscalers and Karpenter mechanics | C15 |
| Observability pipelines and their configuration | C25 |
| Policy engines | C21 |
| GPU and AI infrastructure | C28 |
| Corporate accounting, tax and procurement contract negotiation | not covered |

## Currency notes

- **Kubecost and OpenCost (DEP-37):** IBM acquired Kubecost (2024) and folds it into Apptio; kubecost.com redirects.
  OpenCost is CNCF incubating and is the tool used in labs.
- **AWS free tier (DEP-17):** new accounts get credits and a time-limited Free plan instead of the 12-month tier;
  optional extensions explain budgets and alerts first.
- **Azure sandboxes (DEP-69):** Microsoft Learn's free sandboxes are retired; optional Azure extensions use your own
  free account.
- **HCP Terraform (DEP-10):** paid tiers bill per managed resource, which itself becomes a cost line to allocate.
- **FinOps Framework and FOCUS:** both are revised yearly. Lessons must state the framework edition and FOCUS version
  used and point to the current pages; column names in labs follow the version recorded in the dataset README.
- **Provider commitment products** change names and rules (for example spend-based commitments on Google Cloud).
  Lessons describe mechanics first and check product specifics against provider pages when written.

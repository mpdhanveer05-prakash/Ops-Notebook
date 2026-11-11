# C27 FinOps and Cloud Cost Engineering

> Status: **draft** (syllabus only; no lessons written, nothing tested) · Version 0.1 · 2026-11-11
> Part E (Specialisations) · Level: intermediate → advanced · About 65 hours
> Full design: [`syllabus.yaml`](syllabus.yaml) · Generated views: `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`

## In one paragraph

Cloud bills are written by engineers, one instance size, log level and network path at a time. This course teaches
you to read those bills, connect every cost to an owner, find waste and pay less for what you keep, and then express
cost in the language the business cares about: what one Brewbase coffee order costs to serve. You work with twelve
months of realistic sample billing data in the FinOps Open Cost and Usage Specification (FOCUS) format, so you can
practise rightsizing and commitment decisions on a large estate without spending anything, and you measure
Kubernetes cost with OpenCost on a local kind cluster.

## Who it is for

- Cloud and Cloud DevOps engineers asked "why did the bill go up?"
- Platform and SRE engineers running shared Kubernetes clusters
- DevOps engineers moving into senior roles where cost ownership is expected
- Engineers who work with finance or procurement on budgets and commitments

## What you will be able to do

- Query FOCUS billing data and choose the right cost metric (billed, effective, list, amortised)
- Design and enforce a tagging strategy; produce showback and chargeback with shared-cost allocation
- Forecast, set budgets, estimate cost in pull requests and investigate anomalies
- Rightsize, remove waste and cut storage and data-transfer costs
- Plan commitment discounts across AWS, Azure and Google Cloud and use spot capacity safely
- Allocate and optimise Kubernetes cost with OpenCost
- Compute and present cost per order; compare architectures on cost; automate cost guardrails

## How the course is organised

| Module | Title | Lessons | Hours (lessons) |
|---|---|---|---|
| C27-M1 | Cloud financial management and billing data | 3 | 6.5 |
| C27-M2 | Allocation and accountability | 3 | 7.0 |
| C27-M3 | Planning, budgets and anomalies | 2 | 5.0 |
| C27-M4 | Optimising usage | 3 | 7.0 |
| C27-M5 | Rate optimisation: commitments and spot | 2 | 5.5 |
| C27-M6 | Kubernetes cost engineering | 3 | 7.5 |
| C27-M7 | Unit economics, architecture and automation | 3 | 8.0 |

19 lessons and 18 labs; 6 labs start from a broken report, dataset or cluster.

## Time

About **47 hours** of lessons and labs plus about **18 hours** of practical assignments: roughly 65 hours, or
8 weeks at 8 hours a week. Project P23 is extra.

## Environment you need

- Any laptop that runs Python 3 and DuckDB for modules 1-5 (8 GB RAM is enough)
- Docker Engine or Podman with Compose v2 for PostgreSQL and Grafana
- kind, kubectl and Helm 4 for modules 5-7 (Prometheus and OpenCost on kind; 8 GB RAM minimum, 16 GB recommended)
- Infracost CLI with a free API key for one lab (an offline price-sheet alternative is provided)
- **Course datasets**: FOCUS billing data, utilisation metrics, a price sheet and invoice summaries for a fictional
  Brewbase estate (all prices illustrative)
- **Cost: free.** Optional extensions create budgets and alerts in your own cloud account, which cost nothing.

## How to study it

1. Learn SQL on the sample data in module 1 properly; every later module queries it.
2. Always reconcile: if your numbers do not add up to the invoice, stop and find out why before moving on.
3. Do the troubleshooting labs as if finance were waiting: answer first, explain second, prevent third.
4. Keep your cost-per-order dashboard from C27-LAB17; it is the centrepiece of project P23.

## Prerequisites in short

Required: C16 Cloud Computing Fundamentals (and, per the master plan, one of C17 AWS, C18 Azure or C19 Google
Cloud). Recommended: C15 Kubernetes (needed for modules 5-7), C05 Python, C13 Terraform. See
[Prerequisites.md](Prerequisites.md).

## Project

- **P23 Cloud cost optimisation platform** (advanced): built from the labs on cost data, tagging, OpenCost, unit
  cost and automation.

## What changed recently

IBM acquired Kubecost and kubecost.com now redirects to Apptio; OpenCost (CNCF incubating) is the open option used
in labs (DEP-37). AWS replaced the 12-month free tier with a credit-based model for new accounts (DEP-17), and
Microsoft Learn's free Azure sandboxes are gone (DEP-69): one more reason this course uses sample data. HCP Terraform
now prices paid tiers per managed resource (DEP-10). The FinOps Framework now defines scopes beyond public cloud
(SaaS, data centre, AI), and FOCUS is published by all three major providers as an export option.

## Status

Draft syllabus written 2026-11-11. No lessons, labs, datasets or assessments exist yet, and nothing has been
executed or validated.

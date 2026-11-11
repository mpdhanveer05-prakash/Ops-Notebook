# C22 Site Reliability Engineering

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet, and nothing in this course has been tested.
> Part E (Specialisations) · Entry level: intermediate → exit level: advanced · About 88 hours · 8 modules · 22 lessons · 20 labs

## The pitch

Reliability is not luck and it is not heroics. It is a set of engineering practices you can learn: decide how reliable a service needs to be, measure it, alert only when users are hurt, respond to incidents calmly, learn from them, and prove that your recovery plans work before you need them. In this course you practise every one of those on Brewbase, our coffee-shop ordering system, running on your own kind cluster. You will break it, page yourself, lead incidents, write postmortems, load-test it to its limit, restore it from backup and run a game day.

## Who it is for

- Learners on the **SRE path** (this is a core course) who have finished C15 Kubernetes and C25 Observability.
- DevOps and platform engineers who are joining an on-call rotation or own production services.
- Developers moving into production ownership.
- Operations and support engineers preparing for SRE interviews at product companies and global capability centres.

It is recommended on the DevOps, Platform and Cloud DevOps paths and optional on the Cloud, DevSecOps and Infrastructure paths.

## What you will be able to do

- Define SLIs and SLOs that reflect what users experience, including for asynchronous pipelines.
- Calculate error budgets, composite availability and burn rates, and write an error-budget policy.
- Implement multi-window, multi-burn-rate alerts and decide what pages a human.
- Design a sustainable on-call rotation and write runbooks people can follow at 3 a.m.
- Troubleshoot unknown failures systematically within a time limit.
- Lead an incident as incident commander, with clear roles and stakeholder updates.
- Write blameless postmortems that produce useful action items.
- Gate releases on SLIs and roll back automatically.
- Load-test with k6, find the breaking point and build a capacity plan.
- Test disaster recovery with measured RTO and RPO, run chaos experiments and facilitate a game day.

## How the course is organised

| Module | Title | Lessons |
|---|---|---|
| C22-M1 | SRE foundations and toil | L01-L02 |
| C22-M2 | SLIs, SLOs and error budgets | L03-L05 |
| C22-M3 | Alerting and on-call | L06-L07 |
| C22-M4 | Incident response and learning from incidents | L08-L11 |
| C22-M5 | Production readiness and change safety | L12-L13 |
| C22-M6 | Performance and capacity engineering | L14-L16 |
| C22-M7 | Resilience: disaster recovery, chaos and game days | L17-L19 |
| C22-M8 | SRE at scale | L20-L22 |

The full lesson list with objectives is generated into `Course_Syllabus.md` and `Learning_Objectives.md` from `syllabus.yaml`.

## Practice

- 20 labs, all local and free: a kind cluster running Brewbase and the C25 observability stack, plus local exercises (notebooks, tabletop packs).
- **9 labs start from a broken or failing system**: a misleading SLO dashboard, silent burn-rate alerts, three timed outages, a cascading multi-fault incident, a canary promoted with errors, a CPU-throttled service, a failed restore, a zone-loss game day and a remediation bot that makes things worse.
- Incident labs include roles, injects and communication, not just technical fixes. Self-study learners get a solo variant with scripted roles.
- Four skill validations, from SLO implementation (intermediate) to commanding an incident (senior).
- Projects: **P24** Production reliability engineering environment (capstone) and **P21** Automated incident response.

## Time

About 88 hours: roughly 52 hours of lessons and labs, plus knowledge checks, practical assignments and simulation preparation. Projects are extra. At 6-8 hours a week, plan for 11-15 weeks.

## Environment you need

- 16 GB RAM recommended (the full kind cluster with Brewbase, the observability stack, Chaos Mesh and k6 is the heaviest setup in the programme); 40 GB free disk.
- Docker with Compose v2, kind, kubectl, Helm, Grafana k6, Python 3 with Jupyter or another notebook tool.
- The observability stack you built in C25 (Helm values are provided if you need to rebuild it).
- No paid tools. Paging and chat are simulated locally; PagerDuty, incident.io and similar tools are discussed, not required.

## Before you start

You need C15 Kubernetes and C25 Observability. Python (C05) is needed for the toil, SLO maths, capacity and automation labs. Take the self-assessment in [Prerequisites.md](Prerequisites.md).

## How to study it

1. Do modules 1-4 in order; they build the SLO, alerting and incident foundation everything else uses.
2. Modules 5-7 can be taken in any order after module 4.
3. Incident simulations work best in a group of three to five. Study groups can share one facilitator pack.
4. Keep every artefact (SLO documents, runbooks, postmortems, test reports): together they form your P24 portfolio and your interview stories.

## Related courses

- Before: C15 Kubernetes, C25 Observability (required); C05 Python, C11 CI/CD, C26 Distributed Systems (recommended).
- Alongside or after: C26 Distributed Systems (system design and reliability patterns), C23 Platform Engineering, C27 FinOps (capacity cost), C28 (AI-assisted operations).

## Files in this folder

- `syllabus.yaml`: the course design (source of truth).
- `Course_Overview.md`: why this course exists and how it is taught.
- `Prerequisites.md`: what you need first, a self-assessment, and skip guidance.
- `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`: generated from `syllabus.yaml`.
- `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/`: filled in later phases.

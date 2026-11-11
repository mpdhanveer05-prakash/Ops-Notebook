# C10 Introduction to DevOps Engineering: Course Overview

> Draft · 2026-11-11 · Companion to `README.md` and `syllabus.yaml`

## The problem this course solves

In many organisations a change still travels like this: a developer finishes a feature, it waits for a release window, a separate operations team receives a ticket and a set of instructions, a change advisory board reviews a large batch of unrelated changes, the release happens on a weekend, something breaks, and each team explains why it was someone else's fault. Lead times are measured in weeks or months, failures are large because batches are large, and nobody learns much because the feedback arrives too late and too politically.

DevOps grew out of engineers' and researchers' attempts to fix that: make batches small, automate the path to production, share responsibility for running what you build, measure delivery honestly and learn from failure without blame. Twenty years of practice and a decade of DORA research show that speed and stability are not a trade-off. The teams that ship most often also recover fastest.

Learners usually meet DevOps as a list of tools: Jenkins, Docker, Kubernetes, Terraform. Without the reasoning behind them, they automate broken processes, build a new "DevOps team" silo, or chase metrics that look good and mean nothing. This course supplies that reasoning before the tool-heavy courses begin, and makes it practical: learners compute metrics, map value streams and diagnose real-looking organisations instead of memorising definitions.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C01 IT fundamentals (SDLC, client-server) and C09 Git (required) | C10 DevOps fundamentals | C11 CI/CD (requires C10) |
| C02 Linux and C05 Python (recommended) | | C12-C15 containers, IaC, configuration, Kubernetes |
| | | C21 DevSecOps, C22 SRE, C23 Platform, C25 Observability |

C10 is the entry point to Part C (DevOps engineering core). It is core on five of the seven paths and recommended on the Cloud and Infrastructure paths.

## What the job market says

From our analysis of 381 postings (276 international, 105 India):

- **CI/CD and delivery practice** are central to DevOps titles. In India "DevOps Engineer" is the main services title, and Jenkins (36.2%) and GitHub Actions (21.0%) are named explicitly. C10 gives learners the model those tools implement; C11 teaches the tools.
- **Incident response and on-call** appear in 47.1% (international) and 55.2% (India) of postings. C10 introduces the incident lifecycle and blameless learning; C22 owns the practice.
- **DORA metrics** are not named often in postings, but hiring managers use the DORA research and capability catalogue, and interviewers ask candidates how they would measure delivery. C10-L09 is our answer: learners calculate the metrics themselves from data.
- **Platform engineering** is talked about more than hired for (internal developer platforms: 35.5% international, 22.9% India, and few platform titles in India). C10 introduces team topologies and platform teams briefly and leaves depth to C23.
- **Junior roles are tested on fundamentals and reasoning**, not tool lists. Being able to explain CI vs continuous delivery vs continuous deployment, or why a change advisory board slows delivery without improving stability, is common interview material.

So C10 is short (about 34 hours) but deliberately practical. Most of its time goes to the metrics and diagnosis labs, which build interview-ready reasoning.

## What learners build and produce

1. A **value stream map** of a Brewbase release with lead time, process time and flow efficiency (C10-LAB02).
2. A **CALMS and Westrum assessment** of a case organisation, backed by evidence (C10-LAB03).
3. **WIP-limit simulation results** explained with Little's law (C10-LAB04).
4. A **blameless incident summary** for a failed release night (C10-LAB05).
5. A repaired **red main branch** with branch protection in GitHub Actions (C10-LAB06).
6. A **DORA metrics workbook** for three services with a written interpretation (C10-LAB09).
7. A **corrected metrics dashboard** after finding planted measurement bugs (C10-LAB10).
8. A **90-day improvement plan** and a public case-study analysis (C10-LAB11).
9. An **end-to-end change** shipped, broken, reverted and measured through a GitHub Actions pipeline to GitHub Pages (C10-LAB12).

## How it is taught

- **Problem first.** Every lesson starts from a situation: a 3-hour outage after a release, a dashboard that says "elite" while customers complain, a transformation that bought tools and got slower.
- **Evidence over opinion.** Case-file labs give learners timelines, chat logs, tickets and metrics. Rubrics reward claims that cite evidence and penalise blame.
- **Balance of theory and practice.** Roughly 40% explanation and discussion, 60% labs and exercises. That is higher on theory than the tool courses, because the subject is reasoning.
- **Lab tiers.** Most labs are `local`: paper, spreadsheets, or an optional Python notebook for learners who took C05. Two labs use GitHub's free tier for public repositories (declared `cloud-free` because the tier list has no separate value for free SaaS platforms).
- **Brewbase.** The value stream, incident, metrics and walkthrough labs all describe the Brewbase team, so learners meet the same system they will build pipelines for in C11.
- **Real organisations, carefully.** Examples are either clearly fictional scenarios or cited public sources (DORA research, published engineering blogs and postmortem collections). We cite and analyse them; we do not retell them as our own.
- **Troubleshooting.** From module 2 on, every module has a diagnosis lab that starts from a symptom. In this course the broken thing is usually a process or a measurement; in C10-LAB06 it is a real failing pipeline.

## Deliberately out of scope (and who owns it)

| Topic | Owner | What C10 does |
|---|---|---|
| Building pipelines with Jenkins, GitHub Actions, GitLab, Azure Pipelines, Bitbucket | C11 CI/CD | Concepts; one hands-on red-branch fix and one walkthrough on a template repository |
| Branching strategies, pull requests, tags | C09 Git | Assumed; trunk-based development referenced |
| Infrastructure as code, configuration management, GitOps | C13, C14, C15 | One concept lesson (C10-L07) |
| Postmortems, SLOs, error budgets, on-call | C22 SRE | Introduces blameless learning and the incident lifecycle |
| Security in the pipeline, policy as code | C21 DevSecOps | One paragraph in C10-L07 and C10-L08 |
| Developer productivity frameworks (SPACE), platform metrics | C23 Platform Engineering | Named in C10-L10 only |
| Monitoring and telemetry | C25 Observability | Feedback-loop role only |
| SDLC models | C01 IT Fundamentals | Refresher in C10-L02 |
| ITIL certification, Agile/Scrum certification content | Not in this programme | Mentioned for context only |

## Currency notes

- **DORA metrics have evolved.** "Mean time to restore" is now *failed deployment recovery time*, a fifth metric (*rework rate*) was added, and recent reports describe team profiles rather than fixed low/medium/high/elite tiers. C10-L09 teaches the current model and explains the old names so learners can read older material. These changes are not yet in our deprecations data, so they will be re-verified against dora.dev when the lesson is written (see open questions).
- **GitHub Actions.** The template repositories for C10-LAB06 and C10-LAB12 use current action versions. Node 20-based actions stopped running in September 2026 (DEP-38), and upload/download-artifact v3 and cache v1-v2 were retired (DEP-51). Older tutorials using them fail.
- **Learning environments.** No lab depends on retired browser sandboxes. Everything runs on a laptop or on GitHub's free tier for public repositories.

## How learners are assessed

- Scenario-based knowledge checks in every lesson ("which practice addresses this symptom?") plus short calculations.
- Three skill validations: C10-SV1 calculates DORA metrics from an unfamiliar dataset that contains one data-quality issue; C10-SV2 is a rubric-graded diagnosis of a delivery organisation; C10-SV3 is a walkthrough of the learner's own C10-LAB12 pipeline.
- Case-file rubrics reward cited evidence and blameless language, not a single "correct" answer.

## Quality and honesty

This is a draft design. Datasets, case files and template repositories do not exist yet, and nothing has been executed. Answer keys will be produced and checked when the labs are written.

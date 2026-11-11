# C10 Introduction to DevOps Engineering

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet. Nothing in this course has been tested.
> Part C, DevOps engineering core · Core on DevOps, SRE, Platform, DevSecOps and Cloud DevOps paths; recommended on Cloud and Infrastructure · Level: beginner → intermediate · About 34 hours

DevOps is often sold as a toolset. It is really a way of organising how software is built, shipped and run, so that changes reach users quickly and safely and teams learn from what happens next. This course explains why that way of working exists, what it changes in culture, teams and engineering practice, and how to tell whether it is working. You will map a value stream, assess culture with evidence, compute the DORA delivery metrics from raw data, diagnose anti-patterns and broken measurement, and follow one change end to end through a real pipeline.

## Who this course is for

- Learners who have finished the shared foundations (C01, C09) and are starting the DevOps engineering core.
- System administrators and developers moving into DevOps, SRE or platform roles who need the shared vocabulary and reasoning.
- Engineers and team leads asked to "do DevOps" who want to separate practice from buzzwords.
- DevSecOps and cloud learners who need the delivery model that later courses assume.

## What you will be able to do

- Explain the problems of siloed, large-batch delivery, using a value stream with real numbers.
- Assess a team against CALMS and the Westrum culture model, with evidence.
- Apply flow, feedback and continual-learning principles to a delivery scenario.
- Distinguish continuous integration, continuous delivery and continuous deployment, and deployment from release.
- Compare team structures and predict their effect on the systems teams build.
- Calculate and interpret the DORA delivery metrics from deployment, change and incident data.
- Diagnose anti-patterns and flawed measurement, and write a prioritised improvement plan.
- Trace a change from backlog to production and back to learning.

## How the course is organised

| Module | Title | Lessons | Hours (lessons + labs) |
|---|---|---|---|
| C10-M1 | Why DevOps exists | C10-L01 to C10-L02 | 3.5 |
| C10-M2 | Culture, principles and teams | C10-L03 to C10-L05 | 6.0 |
| C10-M3 | Continuous everything: CI, CD and automation | C10-L06 to C10-L08 | 5.0 |
| C10-M4 | Measuring DevOps | C10-L09 to C10-L10 | 4.5 |
| C10-M5 | DevOps in practice | C10-L11 to C10-L12 | 5.0 |

12 lessons, 9 of them with a lab or structured exercise. This is mostly a reasoning course, so its troubleshooting labs diagnose broken *processes* and *measurements*, not broken servers. From module 2 on, each module has one that starts from a symptom:

- C10-LAB05 "The release night that went wrong" (collaboration breakdown, blameless analysis)
- C10-LAB06 "Main is red" (a broken shared branch in a real GitHub Actions pipeline)
- C10-LAB10 "The dashboard says elite, customers say otherwise" (flawed DORA measurement)
- C10-LAB11 "Diagnose the stalled transformation" (anti-patterns in a case dossier)

The required hands-on metric exercise is **C10-LAB09**: you calculate deployment frequency, change lead time, change fail rate, failed deployment recovery time and rework rate for three Brewbase services from 90 days of sample data.

The full lesson design is in `Course_Syllabus.md`, generated from `syllabus.yaml`.

## Time

About 34 hours: 24 hours of lessons with labs, about 8 hours of reading, assignments and knowledge checks, and about 3 hours of skill validations. Suggested pace: 6 hours a week for 6 weeks, or alongside the start of C11.

## Environment you need

- A spreadsheet application (LibreOffice Calc, Excel or Google Sheets). Python 3.12+ is optional for the metrics labs, if you have taken C05.
- Git and a free GitHub account (you used both in C09).
- A web browser.

Cost: free. The two GitHub labs (C10-LAB06 and C10-LAB12) use public repositories. GitHub-hosted runner minutes and GitHub Pages are free for public repositories. No cloud account is needed.

## How to study it

1. Read each lesson's opening scenario and write down what you think is going wrong before you read on.
2. Do the case-file labs on your own first. The rubric rewards evidence, not the "right" answer.
3. Keep your C10-LAB09 spreadsheet or notebook. You will compare its numbers with the pipeline data you generate in C11.
4. When a lesson names an owning course (for example C22 for postmortems), note it. This course introduces ideas, and those courses teach the practice.
5. Take the skill validations at the end. C10-SV3 asks you to walk someone through your C10-LAB12 pipeline, which is good interview practice.

## Assessment

- Scenario-based knowledge checks in every lesson.
- Three skill validations: DORA metrics from an unfamiliar dataset (junior), a written diagnosis of a delivery organisation (intermediate), and a walkthrough of your end-to-end pipeline (junior).

## Where this course leads

- **C11 CI/CD Engineering** implements the practices from modules 3 and 4, and its production pipeline emits the data that DORA metrics need.
- C12-C15 implement automation (containers, IaC, configuration, GitOps).
- C21 DevSecOps, C22 SRE, C23 Platform Engineering and C25 Observability deepen the "DevOps family" from C10-L08.

## Status

Draft syllabus written 2026-11-11. Lessons, case files, datasets and template repositories are planned and not yet written or tested. Open questions for the coordinator are listed at the end of `syllabus.yaml`.

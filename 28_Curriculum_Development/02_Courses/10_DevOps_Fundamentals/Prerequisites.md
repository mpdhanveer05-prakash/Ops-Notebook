# C10 Introduction to DevOps Engineering: Prerequisites

> Draft · 2026-11-11

## Required prior knowledge

| You need to be able to... | Taught in |
|---|---|
| Describe the software development lifecycle and the difference between development, testing and production | C01 (software development lifecycle) |
| Explain applications, services, servers and client-server communication | C01 (applications and services, client-server architecture) |
| Use Git: clone, branch, commit, push, merge | C09 (everyday workflow, branching) |
| Open a pull request and respond to review comments on GitHub | C09 (pull/merge requests and code review) |

C01 and C09 lesson IDs will be added here when their syllabuses are final.

## Recommended prior knowledge

| Helpful to know | Taught in | Used in |
|---|---|---|
| Basic Linux terminal use | C02 | C10-LAB06, C10-LAB12 (reading pipeline logs) |
| Reading CSV/JSON and simple Python | C05-L04, C05-L10 | C10-LAB09, C10-LAB10 (optional; a spreadsheet works) |
| Trunk-based development and branch protection | C09 (branching strategies, repository management) | C10-L06 |
| Spreadsheet formulas (dates, medians, lookups) | General skill | C10-LAB02, C10-LAB09, C10-LAB10 |

## Self-assessment

Answer without looking anything up. The answer key is below.

1. Name four phases of the software development lifecycle in order.
2. What is the difference between a development environment and a production environment?
3. What does `git merge` do, and when does a merge conflict happen?
4. What is a pull request for, apart from merging code?
5. A team releases once every three months with 200 changes in each release. Give one reason why each release is risky.
6. What is the difference between a server and a service?
7. In a spreadsheet, how would you calculate the number of hours between two timestamps?
8. What is the median of 2, 3, 3, 10 and 50, and why might a median be more useful than a mean for durations?
9. What does "the build is broken" usually mean in a team that uses automated builds?
10. Who should fix a failing automated test on the shared main branch, and how quickly?

### Answer key

1. For example: requirements/planning, design, implementation (coding), testing, deployment/release, operation/maintenance. Any four in a sensible order.
2. Development is where engineers build and try changes; production is where real users and real data are served. Mistakes in production affect customers.
3. It combines the history of another branch into the current branch. A conflict happens when both branches changed the same lines (or one deleted what the other changed), so Git cannot decide automatically.
4. Code review and discussion, running automated checks, recording why a change was made, and sharing knowledge.
5. Any of: hard to tell which change caused a failure; long time since the code was written; many interacting changes; large rollback; long wait for feedback.
6. A server is a machine (physical or virtual) that runs software; a service is a piece of software that provides a function over a network (for example an API). One server can run many services.
7. Subtract the start from the end and multiply by 24, if the spreadsheet stores times as days. For example `=(B2-A2)*24`.
8. The median is 3. It is not pulled up by rare extreme values like 50, which are common in lead-time and recovery-time data.
9. The latest automated build or test run on a shared branch failed, so the code there is not in a releasable state.
10. Usually whoever's change broke it (or whoever is on duty), immediately: fix it or revert before doing other work. C10-L06 calls this "stop the line".

### What your score means

- **Questions 1-4 and 6 are required.** If you got fewer than 4 of these 5 right, take **C01** (for 1, 2 and 6) or **C09** (for 3 and 4) first.
- **Questions 7-8** test spreadsheet basics for the metrics labs. If you missed them, review spreadsheet date arithmetic and medians before C10-L09. The lab includes a short guide.
- **Questions 5, 9 and 10** preview the course. You are not expected to know them.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Computer | Any computer that runs a modern browser and a spreadsheet application |
| Software | LibreOffice Calc, Excel or Google Sheets; Git; a text editor. Optional: Python 3.12+ with Jupyter for the metrics labs |
| Accounts | A free GitHub account (used in C10-LAB06 and C10-LAB12, with public repositories) |
| Cost | Free. Public repositories get free GitHub-hosted runner minutes and free GitHub Pages hosting |

## Skip guidance for experienced learners

| If you can already... | You may skip | Prove it by |
|---|---|---|
| Explain DevOps history, CALMS and the Three Ways, and build a value stream map | C10-M1 and C10-L03, C10-L04 | Scoring 80% or more on those lessons' knowledge checks |
| Explain CI vs continuous delivery vs continuous deployment and maintain a green main branch in a CI tool | C10-L06 | Completing C10-LAB06 in under 30 minutes |
| Calculate DORA metrics from raw delivery data | C10-L09 | Passing C10-SV1 |
| Lead or take part in delivery improvement work | C10-L11 | Passing C10-SV2 |

Even experienced engineers should do **C10-LAB10** (flawed measurement) and **C10-LAB12** (end-to-end walkthrough). Both are short, and both produce material that is useful in interviews.

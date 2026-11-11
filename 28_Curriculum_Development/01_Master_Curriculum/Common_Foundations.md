# Common Foundations

> Phase 3 deliverable · 2026-11-11 · Which courses every learner shares, which are shared by several careers, and how experienced learners avoid repeating what they already know.
> Course roles per path come from `_data/courses.yaml` (single source of truth).

## 1. The shared core (all seven careers)

Every path, from DevOps to Infrastructure, starts with the same seven courses. The research found that Stages 1-2 of all seven roadmaps were identical, and the job-market analysis shows these are the skills employers assume or test in every role.

| Course | Why everyone needs it | Evidence |
|---|---|---|
| C01 Understanding Computers and IT | Vocabulary and mental models every later course relies on | Freshers are routinely asked OS and process basics |
| C02 Linux Administration | The operating system of servers, containers and cloud | Linux 27-41% of postings (under-counted because assumed); 38% of SRE roles |
| C04 Networking | Most incidents involve DNS, TLS, routing or load balancers | 69.5% of Indian postings; core interview topic everywhere |
| C05 Python | The automation language of the field | 60% intl / 67% India |
| C06 Bash | Glue for every server and pipeline | 39% India; assumed elsewhere |
| C09 Git | Code, infrastructure and pipelines all live in Git | Universal |
| C16 Cloud Fundamentals | Vendor-neutral cloud concepts before any provider | A cloud appears in most postings |

Effort for the shared core: **about 429 study hours** (C01 40 · C02 75 · C04 78 · C05 78 · C06 56 · C09 40 · C16 62), from the syllabus estimates. Hours include lessons, labs and assignments, not projects.

## 2. Shared by most careers (DevOps core)

| Course | Core for | Recommended for |
|---|---|---|
| C10 DevOps Fundamentals | DevOps, SRE, Platform, DevSecOps, Cloud DevOps | Cloud, Infrastructure |
| C12 Docker | DevOps, SRE, Platform, Cloud, DevSecOps, Cloud DevOps | Infrastructure |
| C11 CI/CD | DevOps, Platform, DevSecOps, Cloud DevOps | SRE, Cloud |
| C13 Terraform & IaC | DevOps, Platform, Cloud, Cloud DevOps | SRE, DevSecOps, Infrastructure |
| C15 Kubernetes | DevOps, SRE, Platform, DevSecOps, Cloud DevOps | Cloud |
| C25 Observability | DevOps, SRE, Platform, Cloud DevOps | Cloud, DevSecOps, Infrastructure |
| **One first cloud** (C17 AWS default, C18 Azure, or C19 GCP) | All except Infrastructure | Infrastructure: Azure recommended |

## 3. Specialist courses (one or two careers)

| Course | Specialist for | Recommended / optional elsewhere |
|---|---|---|
| C03 Windows Server, C07 PowerShell, C24 Infrastructure Engineering | Infrastructure | Cloud (Azure-focused) |
| C14 Ansible | Infrastructure | DevOps (especially Indian IT services) |
| C21 DevSecOps | DevSecOps | DevOps, Platform, Cloud, Cloud DevOps |
| C22 SRE, C26 Distributed Systems | SRE | DevOps, Platform, Cloud DevOps |
| C23 Platform Engineering | Platform | – |
| C08 Go | – (recommended for SRE and Platform at product companies; 55% of international postings) | Others optional |
| C20 Multi-Cloud, C27 FinOps | – (recommended for Cloud and Cloud DevOps) | Others optional |
| C28 Advanced / Emerging | Never required | Specialist option after a path is complete |

## 4. How shared courses avoid repetition

1. **One owner per topic** (`Curriculum_Design_Principles.md` §4). A Kubernetes lesson that needs Linux namespaces gives a one-paragraph refresher and links to the C02/C12 lesson; it does not re-teach.
2. **Paths are views.** Roadmaps reference course and lesson IDs. A learner who switches from DevOps to SRE keeps all completed lessons.
3. **Entry checks.** Every course's `Prerequisites.md` has a self-assessment. Learners who pass skip to the first module they cannot test out of.
4. **Test-out by skill validation.** Experienced engineers can attempt a course's skill validations (`Cnn-SVk`) directly. Passing them counts as completing the course for roadmap purposes; quizzes alone never do.

## 5. Suggested entry points by background

| Background | Start at | Can usually test out of |
|---|---|---|
| No IT background | C01 | – |
| CS student / graduate | C02 (skim C01 with its self-check) | C01 most modules |
| Software developer | C02 → C04 → C12 | C01, C05 basics, C09 basics |
| Windows / sysadmin | C02 (Linux) and C04 refresh | C01, C03 |
| Linux sysadmin | C04 refresh → C06 → C09 | C01, C02 |
| Network engineer | C02 → C05 | C01, most of C04 |
| IT support | C01 self-check → C02 → C04 | Parts of C01 |
| Junior DevOps engineer | Skill validations of C02, C04, C09, C12 → gaps | Whatever validations they pass |
| Experienced engineer moving to SRE / Platform | C22 or C23 entry checks | Most of Parts A-C |

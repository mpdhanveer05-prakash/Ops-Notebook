# C16 Cloud Computing Fundamentals

> Status: **draft** (syllabus only; lessons not yet written, nothing has been tested) · Version 0.1 · 2026-11-11
> Part D, Cloud engineering · Level: beginner → intermediate · About 62 hours · 27 lessons in 7 modules

## The pitch

Brewbase, a small coffee-shop chain, runs its whole ordering system on one server in a back office. It falls over at
the morning rush, nobody has tested a restore, and the owner has heard that "the cloud" will fix everything. In this
course you are the engineer who has to decide what the cloud actually changes, design where each part of Brewbase
should run, and prove that the design survives failure and fits a budget. You learn the ideas every cloud shares
(service models, regions and zones, virtual networks, identity and policies, storage, high availability, disaster
recovery, cost) without being tied to one vendor's console, and you practise them on your own laptop with VMs and
containers that behave like cloud building blocks.

## Who it is for

- Learners on any career path who have finished C01 (IT fundamentals) and C04 (networking)
- Administrators who know on-premises servers and want the cloud mental model before a vendor course
- Developers who deploy to a cloud but cannot yet explain why a design is, or is not, highly available or affordable
- Anyone choosing a first cloud (AWS, Azure or Google Cloud) who wants to decide on evidence

## What you will be able to do

- Classify a system against the NIST cloud definition and place each component on a service model
- Draw the shared-responsibility line for IaaS, PaaS and functions
- Plan CIDR ranges, subnets, routes, NAT and firewall rules for a three-tier application
- Predict the result of an access-policy evaluation, including explicit and organisation-level denies
- Choose storage and database options and justify them by durability, latency and cost
- Calculate composite availability and design for the loss of an instance and of a zone
- Set RTO and RPO targets and test a backup-and-restore against them
- Estimate a monthly bill and find the cause of an unexpected one
- Diagnose broken bootstrap, network, data-access, access-denied and failover problems
- Deploy a web server to a real cloud VM safely, then prove that nothing billable is left
- Run a well-architected review and justify a first-cloud choice

## How the course is organised

| Module | Title | Lessons | What you build or fix |
|---|---|---|---|
| C16-M1 | What the cloud is and why Brewbase is moving | L01-L04 | Service-model map, region decision, a safe cloud account with a budget alert |
| C16-M2 | Compute and the life of a cloud VM | L05-L07 | cloud-init bootstrap on a local VM; fix a VM that never came up |
| C16-M3 | Cloud network architecture | L08-L12 | A miniature VPC from network namespaces; fix it; deploy Brewbase web to a real cloud VM |
| C16-M4 | Storage and data in the cloud | L13-L15 | Local S3-compatible store; PostgreSQL replica failover; fix broken data access |
| C16-M5 | Identity, access and security in the cloud | L16-L18 | Policy evaluation, a security review, five access denials diagnosed |
| C16-M6 | Observing, scaling and surviving failure | L19-L23 | Health checks and alarms, a tiny autoscaler, a two-zone outage, a timed restore, a failed failover fixed |
| C16-M7 | Cost, architecture reviews and choosing a provider | L24-L27 | Three-calculator estimate, a bill-spike investigation, a well-architected review, the capstone architecture package |

Every module from M2 onwards contains a "break the machine" lab that starts from a symptom, not from instructions.

## Time

About 52 hours of lessons and labs plus about 10 hours of practical assignments and skill validations: **about 62
hours**. At 6-8 hours a week, plan for 8-10 weeks.

## Environment you need

- A computer with 8 GB RAM (16 GB recommended) and 40 GB free disk
- Multipass, or VirtualBox / Hyper-V with Ubuntu Server 24.04 LTS
- Docker Engine or Podman with Compose v2
- A text editor and a diagramming tool (Mermaid is enough)
- Optional: one account with AWS, Azure or Google Cloud for C16-LAB04 and C16-LAB12

## Cost

**Free.** All required labs run locally or in the browser. The two optional cloud labs stay inside free-tier or
trial-credit limits if you clean up the same day; you create a budget alert before creating anything billable. If you
forget a VM and its public IP, expect roughly USD 3-10 per month (verify current pricing). Free offers changed recently:
AWS moved new accounts to a credit-based Free plan (DEP-17), and Microsoft Learn sandboxes are gone (DEP-69).

## How to study it

1. Read each lesson's problem statement first and try to answer it before reading on.
2. Do every lab; the troubleshooting labs matter most. Write the incident note even when it feels obvious.
3. Keep one running document: your Brewbase architecture package. Each module adds a section; L27 completes it.
4. Take the knowledge check, then the practical assignment. Use hints before solutions.
5. Finish with the skill validations (C16-SV1 to SV3). Passing them, not reading lessons, marks the course complete.

## After this course

Take one vendor course in depth: **C17 AWS** (default, most postings), **C18 Azure** (Microsoft-centric and Indian
IT-services employers) or **C19 Google Cloud** (often a second cloud). Each implements the C16 capstone design with
real services. C13 (Terraform) also requires this course.

## Status

Draft syllabus. Lesson, lab and assessment content will be written from `syllabus.yaml`. Nothing here has been
executed or validated yet. Generated files (`Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`) come
from `syllabus.yaml` via `_tools/build_curriculum.py`.

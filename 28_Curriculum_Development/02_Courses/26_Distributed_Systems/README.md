# C26 Distributed Systems and Production Engineering

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet, and nothing in this course has been tested.
> Part E (Specialisations) · Entry level: advanced → exit level: specialist · About 92 hours · 7 modules · 21 lessons · 20 labs

## The pitch

As soon as an application runs on more than one machine, it can be half-broken: a request may have succeeded on the server while the client times out, two replicas may disagree, a retry may charge a customer twice. This course teaches you to reason about those situations and to engineer around them. Each idea is paired with a lab on Brewbase, our coffee-shop ordering system: you partition it with Toxiproxy, break an etcd quorum, drain a RabbitMQ backlog, run Kafka in KRaft mode, stop a cache stampede, fix duplicate orders with an outbox, put Brewbase in an Istio and a Linkerd mesh, and finally design it for 5,000 stores with real numbers.

## Who it is for

- Learners on the **SRE path** (core course) who want to understand failure beyond a single service.
- Senior DevOps, platform and cloud engineers preparing for system design interviews.
- Developers moving towards backend architecture and production ownership.
- Engineers who already run brokers, caches or meshes and want to know what guarantees they really provide.

It is recommended on the DevOps and Platform paths and optional elsewhere. It is **not** needed for a first DevOps job; it becomes important from mid level onwards.

## What you will be able to do

- Explain partial failure, failure models and clock problems, and predict their effects.
- Choose replication and consistency settings using CAP and PACELC reasoning.
- Explain Raft and diagnose quorum loss.
- Implement timeouts, backoff with jitter, retry budgets, circuit breakers and load shedding.
- Operate RabbitMQ and single-node Kafka (KRaft) and troubleshoot backlogs and consumer lag.
- Remove duplicate and lost events with idempotent consumers and the transactional outbox.
- Apply caching patterns with Valkey and prevent stampedes and hot keys.
- Deploy Istio (ambient) and Linkerd on kind, and decide whether a mesh is worth it.
- Design across failure domains and reason about scalability with simple models.
- Produce and defend a system design with estimates, trade-offs and an operations plan.

## How the course is organised

| Module | Title | Lessons |
|---|---|---|
| C26-M1 | How distributed systems fail, agree and disagree | L01-L04 |
| C26-M2 | Services, edges and resilience | L05-L07 |
| C26-M3 | Event-driven systems and messaging | L08-L11 |
| C26-M4 | Data, caching and state | L12-L13 |
| C26-M5 | Service mesh | L14-L15 |
| C26-M6 | Availability, scalability and production operations | L16-L18 |
| C26-M7 | System design practice | L19-L21 |

The full lesson list with objectives is generated into `Course_Syllabus.md` and `Learning_Objectives.md` from `syllabus.yaml`.

## Practice

- 20 labs, all local and free: Docker Compose for theory and messaging labs, kind for gateway, database, mesh, HA and scaling labs, and local worksheets for system design.
- **8 labs start from a broken system**: a misrouted gateway, a retry storm, a queue that never drains, duplicate and vanished orders, a cache flush that takes down the database, a mesh that cannot reach PostgreSQL, "highly available" replicas all in one zone, and a proof of concept that melts one partition.
- System design practice uses timed sessions, a Python estimation worksheet and peer review with a rubric.
- Four skill validations at senior and specialist level, including a live system design interview.
- Projects: **P19** Highly available cloud architecture (capstone). C26 also supplies failure scenarios for **P20** (owned by C25).

## Time

About 92 hours: roughly 53 hours of lessons and labs, plus knowledge checks, assignments and design practice. Projects are extra. At 6-8 hours a week, plan for 12-15 weeks.

## Environment you need

- 16 GB RAM recommended (Kafka needs about 1-1.5 GB; Istio ambient plus Brewbase plus observability on kind needs 12-16 GB). 8 GB works for most Compose labs.
- Docker with Compose v2, kind, kubectl, Helm, Python 3, Git.
- The C25 observability stack is strongly recommended; most labs measure their results with it.
- No cloud account or paid tools.

## Before you start

You need networking (C04), Python (C05), Docker (C12) and Kubernetes (C15). C25 Observability is recommended. Take the self-assessment in [Prerequisites.md](Prerequisites.md).

## How to study it

1. Module 1 is the foundation; do it first even if you have run these systems before.
2. Modules 2-6 can be reordered, but L07 (resilience patterns) is used by most later labs.
3. Keep a design journal: for every lab, write the guarantee you expected, what you observed and why. It becomes your system design interview material.
4. Do module 7 in a study group if you can; design is learned by presenting and being questioned.

## Related courses

- Before: C04 Networking, C05 Python, C12 Docker, C15 Kubernetes (required); C25 Observability, C08 Go (recommended).
- Alongside or after: C22 SRE (uses this course's design method for NALSD practice), C23 Platform Engineering, C27 FinOps, C28 Advanced Engineering.

## Files in this folder

- `syllabus.yaml`: the course design (source of truth).
- `Course_Overview.md`: why this course exists and how it is taught.
- `Prerequisites.md`: what you need first, a self-assessment, and skip guidance.
- `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`: generated from `syllabus.yaml`.
- `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/`: filled in later phases.

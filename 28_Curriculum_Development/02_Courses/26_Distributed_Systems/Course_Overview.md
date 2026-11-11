# C26 Distributed Systems and Production Engineering: Course Overview

> Draft, 2026-11-11. Describes the design intent of the course; see `syllabus.yaml` for the lesson-level design.

## The problem space

A single program either works or crashes. A system spread over many machines does something stranger: parts of it fail while the rest carries on, messages arrive late, twice or never, clocks disagree, and two copies of the same data drift apart. Most serious production incidents at scale involve one of these behaviours: a retry storm that turns a slow database into an outage, a cache flush that stampedes the database, a broker that blocks publishers when it runs out of memory, a failover that loses acknowledged writes.

Engineers who run such systems need two things. First, a mental model: failure models, time and ordering, replication and consistency, consensus. Second, practical patterns and tools that work within those limits: timeouts and backoff, idempotency and the outbox, queues and logs, caches, gateways and meshes, and designs that keep failures contained. Senior interviews test both through system design questions, which is why the course ends with a design method and practice set.

## Where it sits in the curriculum

- **Before it (required):** C04 Networking (TCP, DNS, HTTP, load balancing), C05 Python (lab code and simulations), C12 Docker (Compose environments), C15 Kubernetes (gateway, mesh, HA and scaling labs).
- **Recommended before:** C25 Observability, because most labs measure behaviour with metrics and traces; C08 Go for learners who want to read etcd or Kubernetes source.
- **After it / alongside:** C22 SRE uses this course's estimation and design method for its NALSD practice (C22-L20) and its reliability patterns in production readiness reviews (C22-L12). C23 Platform Engineering builds on gateways and meshes. C28 covers eBPF-based networking (Cilium) beyond the meshes taught here.
- **Paths:** core on the SRE path; recommended on DevOps and Platform; optional on Cloud, DevSecOps, Infrastructure and Cloud DevOps.

## What the job market says

From the 2026-11-11 research snapshot (276 international, 105 India postings):

- **Distributed systems / system design / HA** is a core requirement in India (69.5% of postings) and common internationally (46.0% distributed systems, 38.4% system design). It is required from mid level and central to senior interviews. That is why the course gives a full module to system design practice and makes the senior and specialist skill validations design- and failure-oriented.
- **Troubleshooting** (61.0% India, 43.8% international) is practised through eight broken-system labs.
- **NoSQL/caches** (14.3% India) and **microservices** (14.3% India, 6.2% international) are common; caching gets its own lesson with a stampede lab.
- **Kafka** (7.6% India, 6.9% international) and other messaging such as RabbitMQ (4.8% India) are named less often than the generic skills, but event-driven design is a staple of design interviews. Messaging gets a module, taught through delivery semantics first and tools second.
- **Service mesh** is a specialisation (6.7% India, 8.0% international). It gets two lessons, ending with an explicit "do you need a mesh?" decision.
- Senior and staff expectations in the research ("distributed-systems depth", "cross-team technical direction") match the specialist exit level.

## What learners build

- A set of small experiments that make theory visible: a partitioned Brewbase, a vector-clock simulator, a lagging replica, a broken etcd quorum.
- Hardened Brewbase integrations: timeouts, backoff, circuit breakers, an outbox relay, idempotent consumers, quorum queues with dead-lettering, a Kafka event backbone, a Valkey cache with stampede protection.
- Brewbase behind Envoy Gateway, inside Istio ambient and Linkerd meshes, spread across zones on kind, scaled on queue depth by KEDA.
- A design journal and four reviewed designs, then a national-scale Brewbase design that becomes project **P19**.

## How the course is taught

- **Problem first, then theory, then tool.** L01 starts with a lost response and an order whose state nobody knows; consensus is introduced by breaking an etcd quorum; the outbox is introduced through duplicate and vanished orders.
- **Build it small, then use the real tool.** Learners implement Lamport and vector clocks and a consistent-hashing ring in Python before relying on systems that use them.
- **Balance.** About 35% theory and 65% practice. 13 of 21 lessons are hands-on; L08 (delivery semantics) is the only lesson without a lab.
- **Lab tiers.** `local-containers` (Compose) for theory, messaging and caching; `local-k8s` (kind) for gateways, databases on Kubernetes, meshes, HA and scaling; `local` for simulations and design worksheets. No cloud resources.
- **Brewbase throughout.** Labs use its sync HTTP path and async RabbitMQ path, its PostgreSQL and Valkey dependencies, and its failure switches (`INVENTORY_LATENCY_MS`, `WORKER_CRASH_RATE`, `FAIL_DB_POOL_SIZE`).
- **Measured results.** Labs end with numbers (amplification factor, lag, hit ratio, failover time, lost writes) rather than "it works".
- **Assessment.** Knowledge checks with calculation and scenario questions; four skill validations including a live 60-minute system design interview.

## Deliberately out of scope (and who owns it)

| Topic | Owner |
|---|---|
| TCP/IP, DNS, load balancers, reverse proxies, HTTP caching and CDNs | C04 Networking |
| Kubernetes objects, Gateway API basics, PodDisruptionBudgets, topology spread, HPA | C15 Kubernetes |
| Telemetry and tracing | C25 Observability |
| SLOs, incident management, load testing with k6, capacity planning, chaos engineering, game days | C22 SRE |
| mTLS/PKI and zero-trust policy as a security programme | C21 DevSecOps |
| Cloud provider managed queues, caches and databases | C17, C18, C19 |
| Cost of architecture choices | C27 FinOps |
| eBPF networking and Cilium, multi-cluster operations | C28 Advanced Engineering |
| Database administration in depth | Not covered beyond what distributed behaviour requires; PostgreSQL docs in further reading |

## Currency notes (what changed)

- **Kafka 4.0** removed ZooKeeper; Kafka runs in **KRaft** mode only. Labs use the official `apache/kafka` image in single-node KRaft mode. Older tutorials with a ZooKeeper container no longer apply (no DEP entry yet; raised as an open question).
- **Bitnami** images and charts moved to a limited free catalogue and an unpatched legacy registry (DEP-27). Many Kafka, RabbitMQ, Valkey and PostgreSQL tutorials use them; labs use official upstream images and project-maintained operators.
- **Redis** licence changes and the BSD-licensed **Valkey** fork (DEP-25). Labs use Valkey; Redis 8 under its AGPLv3 option also works.
- **ingress-nginx** is retired (DEP-04); the gateway lesson uses Gateway API with Envoy Gateway.
- **Linkerd** open source publishes edge releases only; stable releases come from Buoyant Enterprise for Linkerd with free terms for individuals and small companies (DEP-24). Labs use edge releases.
- **Istio ambient mode** (sidecar-less, GA since Istio 1.24) is the primary Istio lab mode; sidecar mode is compared.
- **AWS App Mesh** was discontinued on 2026-09-30 (DEP-61); **Open Service Mesh** and **SMI** are archived CNCF projects (DEP-44).

## Honesty note

This is a draft design. Resource figures (for example Kafka and Istio memory) and tool versions will be measured and pinned when the labs are written. Nothing has been executed yet.

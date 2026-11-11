# C12 Docker and Containerization: Course Overview

> Draft · 2026-11-11 · Companion to `syllabus.yaml`

## The problem space

Before containers, shipping software meant shipping instructions: install this runtime version, these system
libraries, this configuration, on servers that were each slightly different. Deployments failed on the server that
had "the other" OpenSSL, and every new environment took days. Virtual machines helped with isolation but kept the
overhead of a full operating system per application and still left configuration drift inside each VM.

Containers changed the unit of delivery. An image carries the application and everything it needs except the
kernel; the same image runs on a laptop, in CI and in production. That is why containers sit underneath nearly
everything in the DevOps core: CI pipelines build and test inside them, Kubernetes schedules them, cloud platforms
such as ECS, Cloud Run and Azure Container Apps run them directly, and security teams scan them.

The risk is that containers are easy to use without being understood. Engineers who only know `docker run` struggle
when a container exits with code 137, when two services cannot resolve each other, when an image is 2 GB, or when a
scanner reports 300 vulnerabilities. This course builds the understanding first and then the habits.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C02 Linux (processes, permissions, systemd, cgroups basics) | Containers from kernel primitives to rootless operation | C11 CI/CD builds, scans and pushes images |
| C04 Networking (IP, ports, DNS, NAT, bridges) | | C15 Kubernetes orchestrates them |
| C09 Git, C06 Bash (recommended) | | C21 DevSecOps adds signing, SBOM, supply chain |
| | | C25 Observability, C22 SRE, C26 Distributed Systems use the Brewbase stack |

C12 is **core** on the DevOps, SRE, Platform, Cloud, DevSecOps and Cloud DevOps paths and **recommended** on the
Infrastructure path.

## What the job market says

From our analysis of 381 postings (276 international, 105 India):

- **Docker / containers** appear in **37.3%** of international and **40.0%** of Indian postings, and are described as
  an assumed baseline: often not listed because Kubernetes implies it.
- **Kubernetes**, which requires container fluency, appears in **58.7%** and **76.2%** respectively, the single most
  requested platform skill.
- **Troubleshooting** is named in **43.8%** and **61.0%** of postings. This is why every module from 2 onward has a
  broken-environment lab rather than only build-from-instructions labs.
- Developer surveys report Docker use by roughly 71-74% of developers, so in interviews container questions are
  expected to be answered at depth: layers and caching, image size, PID 1 and signals, networking, and security.

Depth therefore goes where interviews and on-call work probe: Dockerfile craft and caching (module 3),
networking and data (module 4), Compose for real multi-service work (module 5), and measured optimisation and
hardening (module 6). Podman gets a full lesson because RHEL-family enterprises, which are common in Indian IT
services, default to it.

## What learners build

- A hand-made "container" from `unshare`, cgroup v2 files and an overlay mount (C12-LAB02)
- Production-style images for the Brewbase **orders-api** (Node.js) and **inventory-api** (.NET), multi-stage,
  non-root, multi-platform and built from a bake file (LAB07-LAB09)
- The whole **Brewbase** system (React web, Node.js and .NET APIs, Python worker, PostgreSQL, Valkey, RabbitMQ) in
  one Compose file, with health-gated start-up, a dev loop with Compose Watch and a CI test run (LAB13-LAB14)
- A local TLS registry and a pull-through cache, plus a tagging scheme (LAB16)
- A measured optimisation report and a hardened, scanned image set (LAB17-LAB18)
- A rootless, Quadlet-managed service that survives reboot (LAB19)
- Project **P05 Dockerized web application**, owned by this course

## How the course is taught

- **Problem first, mechanism second, tool third.** Each lesson opens with an operational problem. Module 1 then
  does the job by hand (namespaces, cgroups, overlayfs) before Docker automates it, following the curriculum's
  "build it small, then use the real tool" principle.
- **Theory/practice balance.** About 30% explanation and demonstration, 70% hands-on. 17 of 20 lessons are
  hands-on or mixed with a lab.
- **Lab tiers.** Everything is local: `local-vm` for kernel-level and host-operations labs (Ubuntu 24.04, Rocky
  Linux 9), `local-containers` for most Docker work. No cloud spend. Browser playgrounds are named as a fallback for
  low-spec machines.
- **Broken-environment labs.** Seven labs (LAB06, LAB10, LAB11, LAB15, LAB16, LAB19, LAB20) start from a symptom and
  a setup script that introduces faults. The learner diagnoses, fixes and writes an incident note.
- **Brewbase.** One service at a time in modules 3-4, the whole system from module 5, using Brewbase's built-in
  failure switches (`BAD_CONFIG_KEY`, `DROP_READINESS`, `FAIL_DB_POOL_SIZE`, `WORKER_CRASH_RATE`,
  `ORDERS_MEMORY_LEAK`) for realistic faults.
- **Measurement over opinion.** Optimisation and hardening claims are backed by before/after tables (size, layers,
  CVEs, build, pull and start time).
- **Assessment.** Knowledge checks per lesson; three environment-based skill validations (one junior, two
  intermediate, one of them a troubleshooting task); project P05.

## Deliberately out of scope (and who owns it)

| Topic | Owner | What C12 does instead |
|---|---|---|
| Supply-chain security: signing (Cosign/Notation), SBOMs, SLSA provenance, admission policies | C21 DevSecOps | Mentions attestations exist (L09) and runs a first Trivy scan (L18) |
| CI/CD pipeline design, pipeline caching, registry publishing in pipelines | C11 CI/CD | Shows Compose in CI and BuildKit cache export as building blocks |
| Orchestration, scheduling, Services, Helm | C15 Kubernetes | L20 explains where Compose stops; Podman `kube play` is a bridge |
| Container metrics, logging pipelines, tracing | C25 Observability | L20 covers log drivers and rotation on a single host |
| Managed container services (ECS, Cloud Run, Container Apps) | C17-C19 | None |
| Linux namespaces/cgroups as general OS topics | C02 Linux | L02 refreshes and goes deeper only where containers need it |
| Docker Swarm | none | Mentioned as a niche option only |

## Currency notes (what changed)

Learners will meet many outdated tutorials. Each affected lesson has a "What changed" note:

- **Compose v1 retired** (DEP-29): use `docker compose` and drop the `version:` key.
- **dockershim removed from Kubernetes** (DEP-02): images built with Docker still run on containerd and CRI-O.
- **containerd 1.x reaching end of support in Kubernetes** (DEP-50): learn containerd 2.x.
- **cgroup v1 deprecated** (DEP-06): container hosts must run cgroup v2.
- **Docker Content Trust retired** (DEP-52): signing moves to Cosign/Notation (taught in C21).
- **Docker Hub pull limits** (DEP-42): 100 pulls per 6 hours anonymous, 200 authenticated; the stricter hourly
  limits announced for April 2025 were never enforced. Authenticate and use a pull-through cache.
- **Docker Hub Automated Builds deprecated** (DEP-53): build in CI.
- **Bitnami catalogue change** (DEP-27): versioned images moved to the unpatched `bitnamilegacy`; use upstream images.
- **Valkey** (DEP-25): Brewbase uses Valkey, the Linux Foundation fork created after Redis's licence change.
- **Play with Docker shut down** (DEP-54): use local engines, iximiuz Labs or Killercoda.

All versions will be pinned in each lab when it is written. This syllabus is a draft and has not been tested.

# C22 Site Reliability Engineering: Course Overview

> Draft, 2026-11-11. Describes the design intent of the course; see `syllabus.yaml` for the lesson-level design.

## The problem space

Every service fails sometimes. The questions that matter are: how often is acceptable, who notices first, how quickly is it fixed, and does the same thing happen again? Teams without answers swing between two bad states: shipping fast until an outage, then freezing all change out of fear. Site Reliability Engineering gives a shared, numeric answer (the SLO and its error budget) and a set of practices around it: alert on user pain, respond in a structured way, learn without blame, remove repetitive manual work, and test failure on purpose.

These practices are learned by doing. Reading about incident command does not prepare anyone for the first ten minutes of a real outage, and SLO arithmetic only becomes intuitive after you have watched a budget burn. So this course is built around Brewbase incidents that learners cause, detect, lead and write up.

## Where it sits in the curriculum

- **Before it (required):** C15 Kubernetes, because every lab runs Brewbase on kind; and C25 Observability, because SLIs, alerts and troubleshooting all use the metrics, logs and traces built there. C25 owns alert-rule *mechanics*; C22 decides *what* deserves an alert.
- **Recommended before:** C05 Python (toil, SLO maths, capacity and automation labs), C11 CI/CD (release safety), C26 Distributed Systems (C22-L20 uses its estimation and design method).
- **After it:** P24 capstone, C23 Platform Engineering (platform SLOs), C27 FinOps (capacity cost), and C28 for AI-assisted operations.
- **Paths:** core on the SRE path; recommended on DevOps, Platform and Cloud DevOps; optional elsewhere.

## What the job market says

From the 2026-11-11 research snapshot (276 international, 105 India postings):

- **Incident response / on-call** is one of the strongest signals: 47.1% (incident response) and 38.8% (on-call) of international postings and 55.2% of India postings. Module 4 is the largest module for that reason.
- **Troubleshooting/debugging** appears in 61.0% of India and 43.8% of international postings, and junior roles are tested on it more than on tool lists. Nine labs start from a broken system, including a timed three-outage lab (C22-L09) and a timed skill validation (C22-SV2).
- **Postmortems / root-cause analysis** appear in 25.7% of international postings; **documentation and runbooks** in 34.3% of India postings. Postmortems and runbooks are graded artefacts, not afterthoughts.
- **SLOs / error budgets** appear in 14.1% of international and 24.8% of India postings: an SRE specialisation, but the concept that makes everything else coherent. Module 2 teaches them with calculation labs.
- **Capacity/performance engineering** (14.3% India; 13.8% performance and 11.6% capacity internationally) and **DR/backup** (13.3% India; 24.3% HA/DR internationally) justify module 6 and C22-L17.
- **Chaos engineering** is rare (4.8% India). It gets one lesson plus a game day, positioned as a resilience practice rather than a tool skill.
- "SRE" is the product-company and global-capability-centre title in India, where interviews include troubleshooting and incident rounds. C22-L22 covers those interview formats.

## What learners build

- SLO documents, an error-budget policy and generated burn-rate rules for Brewbase.
- A rotation design, runbooks and an alert audit.
- Incident timelines, status updates and blameless postmortems from simulations.
- A canary pipeline gated on SLIs, a k6 test suite and a capacity plan for a festival-sale peak.
- A DR runbook with measured RTO and RPO, chaos experiment reports and a game-day debrief.
- A guarded auto-remediation service (the seed of project **P21**).
- Together, these form project **P24**, the production reliability engineering environment (capstone).

## How the course is taught

- **Problem first.** The SLO module opens with a dashboard showing 99.99% while customers fail (L03); the alerting module opens with burn-rate alerts that stay silent during an outage (L06).
- **Numbers by hand, then tools.** Learners calculate budgets and burn rates in a notebook (L04) before generating rules with Sloth or Pyrra (L05).
- **Realistic incidents.** Faults come from Brewbase's failure switches (`FAIL_DB_POOL_SIZE`, `INVENTORY_LATENCY_MS`, `WORKER_CRASH_RATE`, `ORDERS_MEMORY_LEAK`, `DROP_READINESS`, `BAD_CONFIG_KEY`), combined, under k6 load, and announced through injects in a local chat mock, so learners practise communication as well as debugging.
- **People and process are assessed.** Tabletop and live simulations use role cards and rubrics for communication and command, not only for the technical fix.
- **Balance.** About 30% concept and 70% practice. 13 of 22 lessons are hands-on; two concept lessons (L01, L22) have no lab.
- **Lab tiers.** `local` (notebooks, tabletop packs, data exports) and `local-k8s` (kind). No cloud account or paid tool is required.
- **Assessment.** Lesson knowledge checks are separate from four skill validations; the senior validation is a live incident-command simulation.

## Deliberately out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Telemetry, Prometheus/Grafana/Loki/tracing, alert-rule and Alertmanager mechanics | C25 Observability |
| Distributed-systems theory, reliability patterns (timeouts, retries, circuit breakers, idempotency), system design method | C26 Distributed Systems |
| Kubernetes objects, HPA, PodDisruptionBudgets, Argo Rollouts basics | C15 Kubernetes |
| Deployment strategies on VMs and containers | C11 CI/CD |
| RTO/RPO concepts and DR strategies | C16 Cloud Fundamentals |
| Backup and restore engineering for enterprise infrastructure | C24 Infrastructure Engineering |
| Security incident response | C21 DevSecOps |
| DORA metrics and DevOps culture | C10 DevOps Fundamentals |
| Cost of capacity and unit economics | C27 FinOps |
| AI-assisted operations in depth | C28 Advanced Engineering |

## Currency notes (what changed)

- **Grafana OnCall OSS** was archived on 2026-03-24 (DEP-56) and **Atlassian Opsgenie** ended sales on 2025-06-04 with support ending 2027-04-05 (DEP-57). Many tutorials use them; C22-L07 presents the current landscape and labs use a local webhook receiver.
- **Keptn**, once used for SLO-based quality gates, is archived (DEP-44); C22-L05 uses Sloth or Pyrra and the OpenSLO specification, and C22-L13 uses Argo Rollouts analysis.
- **Prometheus 3.0** changed range-selector boundaries and histogram label values (DEP-43); burn-rate rules copied from older guides must be checked.
- **MinIO** community edition is archived (DEP-55); the Velero DR lab needs another S3-compatible local store (open question for the coordinator).

## Honesty note

This is a draft design. Simulation timings, resource figures and tool versions will be set when the labs are written and run. Nothing has been executed yet.

# C25 Monitoring and Observability Engineering: Course Overview

> Draft, 2026-11-11. Describes the design intent of the course; see `syllabus.yaml` for the lesson-level design.

## The problem space

A modern application is a set of processes on machines you rarely log in to. A Brewbase order, for example, passes through a React front end, a Node.js API, PostgreSQL, a RabbitMQ queue, a Python worker and a .NET inventory API. When a customer says "my order is stuck", no single log file explains why. Engineers need telemetry: numbers over time (metrics), records of events (logs), the path of individual requests (traces) and where the code spends its time (profiles). They also need the skills to ask good questions of that data under pressure.

Two things make this hard in practice:

1. **Building the pipeline.** Telemetry has to be generated, collected, processed, stored and queried, and every stage can fail silently. A broken alert route looks exactly like a healthy system.
2. **Paying for it.** Telemetry volume grows faster than traffic. One badly chosen label can multiply the number of time series by thousands, and log ingestion bills are a common surprise.

This course teaches both: how to build observability, and how to keep it working and affordable.

## Where it sits in the curriculum

- **Before it:** C02 Linux Administration (processes, logs, systemd, performance tools) and C12 Docker (Compose). C15 Kubernetes is needed for modules 6 and 7. C05 Python helps in the instrumentation and custom-exporter labs.
- **After it:** C22 Site Reliability Engineering *requires* this course. C22 decides *what* to alert on (SLOs, error budgets, burn-rate policy, on-call); C25 teaches *how* to implement and test any alert. C26 Distributed Systems uses traces and metrics in its failure labs. C23 Platform Engineering offers observability as a platform capability. C27 FinOps uses telemetry cost and OpenCost.
- **Paths:** core on the DevOps, SRE, Platform and Cloud DevOps paths; recommended on Cloud, DevSecOps and Infrastructure.

## What the job market says

From our 2026-11-11 research snapshot (276 international and 105 India postings, see `00_Master_Research/Job_Market_Skills_Analysis.md`):

- **Monitoring/observability** as a generic requirement appears in 60.5% of international and 80.0% of India postings. It is one of the most common asks in the whole field.
- **Prometheus and Grafana** appear by name in 35.2% and 36.2% of India postings (about 14% and 12% internationally). They are the mandatory baseline, so modules 2, 3 and 6 get the most hours.
- **ELK/EFK/OpenSearch** appears in 15.2% of India postings and 6.5% internationally, which justifies a full lesson (C25-L11) but not a module.
- **OpenTelemetry** appears in about 5% of international and 11.4% of India postings: emerging, but the direction of the industry (CNCF graduation on 2026-05-21) and the basis of every modern tracing backend. We teach it in depth after Prometheus, as the research recommends.
- **Datadog** (11.4% India, 5.1% international), **Splunk** (9.5% / 3.6%) and **New Relic** (1.9% / 0.4%) appear as "preferred" skills. We cover them conceptually (C25-L22) and map their features onto the open-source stack learners have built, so the concepts transfer.
- **Troubleshooting** (61.0% India, 43.8% international) and **incident response** (55.2% / 47.1%) are core. That is why 8 of the 22 labs start from a broken environment and why the senior skill validation is a telemetry-only investigation.

## What learners build

- An observability Git repository that grows lab by lab: Prometheus configuration and rules with unit tests, Alertmanager routing, provisioned Grafana dashboards, Alloy and Collector pipelines, and Helm values for the Kubernetes stack.
- A complete local observability environment for Brewbase on Docker Compose (modules 1-5) and on kind (modules 6-7).
- Written investigation notes for each troubleshooting lab, which double as interview stories.
- Project **P11** (monitoring and alerting stack, intermediate) and project **P20** (distributed application observability with OpenTelemetry, advanced). C26 supports P20 with distributed-system failure scenarios.

## How the course is taught

- **Problem first.** Lesson L01 has learners investigate a slow Brewbase with only `curl`, `docker stats` and raw logs. Every later tool is introduced as an answer to a pain they have felt.
- **Build it small, then use the real tool.** Learners write the Prometheus text format by hand before using a client library (L02), and propagate a `traceparent` header by hand before using an SDK (L12).
- **Balance.** About 25% concept, 75% practice. Seventeen of 23 lessons are hands-on; L22 (commercial platforms) is the only lesson without a lab.
- **Lab tiers.** Everything is local and free: `local-containers` (Compose) for modules 1-5 and part of module 7, `local-k8s` (kind) for modules 6-7. No cloud account is needed.
- **Brewbase throughout.** The same application is observed in every lab, so learners deepen their knowledge of one system. Its failure switches (`INVENTORY_LATENCY_MS`, `FAIL_DB_POOL_SIZE`, `ORDERS_MEMORY_LEAK`, `DROP_READINESS`) provide realistic faults.
- **Break the machine.** From module 2 on, every module has at least one troubleshooting lab: broken alert routing (L06), unprovisioned dashboards (L08), a red OpenSearch cluster (L11), a mis-wired Collector (L14), invisible namespaces on Kubernetes (L17), three simultaneous workload failures (L18), a cardinality explosion (L20) and a memory leak found through profiles (L21).
- **Assessment.** Lesson knowledge checks are separate from four environment-based skill validations (junior to senior), checked by scripts or rubrics.

## Deliberately out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Choosing SLIs and SLOs, error budgets, which symptoms should page, burn-rate policy, on-call design, incident management | C22 SRE |
| Distributed-systems theory, messaging internals, service mesh telemetry design | C26 Distributed Systems |
| Kubernetes itself (objects, Helm, operators, cluster administration) | C15 Kubernetes |
| Cloud provider monitoring services in depth (CloudWatch, Azure Monitor, Cloud Monitoring/Logging) | C17, C18, C19 |
| Security monitoring, SIEM and runtime detection (Falco, Wazuh) | C21 DevSecOps |
| Cost allocation and FinOps practice (beyond telemetry cost) | C27 FinOps |
| eBPF-based observability at depth (Beyla/OBI, Hubble) | C28 Advanced Engineering |
| Linux performance tools (top, vmstat, perf) | C02 Linux |

## Currency notes (what changed)

Older tutorials will mislead learners in this field more than most. Lessons include short "What changed" notes for:

- **Grafana Agent** reached end of life on 2025-11-01 and **Promtail** on 2026-03-02 (DEP-21a, DEP-21b). We use **Grafana Alloy** and the **OpenTelemetry Collector**, and teach `alloy convert` for old configurations.
- **Jaeger v1** reached end of life on 2025-12-31 (DEP-22). Jaeger v2 is built on the OpenTelemetry Collector and takes OTLP; Jaeger client libraries are replaced by OpenTelemetry SDKs.
- **OpenTracing** and **OpenCensus** are archived (DEP-23a, DEP-23b); OpenTelemetry graduated in the CNCF on 2026-05-21 (DEP-44).
- **Prometheus 3.0** changed the UI, flags, range-selector boundaries and some label values in histograms (DEP-43).
- **Grafana 12** removed AngularJS plugins; old panels must be migrated (DEP-72).
- **Grafana OnCall OSS** is archived and **Opsgenie** is past end of sale (DEP-56, DEP-57); this affects alert receivers in older guides.
- **Elasticsearch/Kibana** licensing: AGPL, SSPL and ELv2 options; **OpenSearch** is Apache 2.0 under the Linux Foundation (DEP-26). Both are valid learning targets; labs use OpenSearch.
- **MinIO** community edition is archived (DEP-55), so labs use filesystem storage for Loki, Tempo and Mimir rather than a MinIO container.
- **Azure Log Analytics agent** retired in favour of Azure Monitor Agent (DEP-65), noted when comparing cloud monitoring.
- Helm 4 is current (DEP-30b); chart installs in module 6 are written for it.

## Honesty note

This is a draft design. Tool versions, Helm chart values and resource figures will be pinned and verified when the labs are written. Nothing has been executed yet.

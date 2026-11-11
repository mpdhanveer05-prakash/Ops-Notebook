# C25 Monitoring and Observability Engineering

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet, and nothing in this course has been tested.
> Part E (Specialisations) · Entry level: intermediate → exit level: advanced · About 78 hours · 7 modules · 23 lessons · 22 labs

## The pitch

When production misbehaves, the engineer who can see what is happening fixes it first. This course teaches you to build that sight. You will instrument a real multi-service application (Brewbase, our coffee-shop ordering system), collect its metrics, logs, traces and profiles, turn them into dashboards and alerts, and then use them to find failures we deliberately inject. You build every part yourself, on your laptop: first on Docker Compose, then on a kind Kubernetes cluster. By the end you can design an observability architecture, explain what it will cost, and defend it against a commercial platform.

## Who it is for

- DevOps and cloud engineers who can run containers and want to own monitoring and alerting.
- Future SREs. This course is **required** before C22 Site Reliability Engineering.
- Platform engineers who will offer observability to other teams as a self-service capability.
- Developers who want to instrument their services and debug them in production.
- Operations engineers moving from host checks (Nagios/Zabbix style) to cloud-native telemetry.

Observability is a core course on the DevOps, SRE, Platform and Cloud DevOps paths, and recommended on the Cloud, DevSecOps and Infrastructure paths.

## What you will be able to do

- Choose the right signal (metric, log, trace, profile) for an operational question.
- Instrument Node.js, .NET and Python services with Prometheus clients and OpenTelemetry SDKs.
- Write PromQL, LogQL and TraceQL that answer real questions about traffic, errors, latency and saturation.
- Write and unit-test recording rules, alerting rules and Alertmanager routing.
- Build Grafana dashboards as code that go from an overview to a root cause.
- Run log pipelines with Grafana Alloy and Loki, and with Fluent Bit and OpenSearch.
- Run OpenTelemetry Collector pipelines with tail sampling, and trace with Jaeger v2 and Tempo.
- Deploy all of it on Kubernetes with the Prometheus Operator and the OpenTelemetry Operator.
- Repair broken telemetry pipelines and diagnose application failures from telemetry alone.
- Control cardinality and cost, and design an observability architecture you can justify.

## How the course is organised

| Module | Title | Lessons |
|---|---|---|
| C25-M1 | Seeing a system: signals, questions and instrumentation | L01-L02 |
| C25-M2 | Metrics and alert mechanics with Prometheus | L03-L06 |
| C25-M3 | Dashboards with Grafana | L07-L08 |
| C25-M4 | Logs at scale: Loki, Alloy, OpenSearch and Elastic | L09-L11 |
| C25-M5 | Distributed tracing with OpenTelemetry | L12-L15 |
| C25-M6 | Observability for Kubernetes | L16-L18 |
| C25-M7 | Architecture, scale, cost and platforms | L19-L23 |

The full lesson list with objectives is generated into `Course_Syllabus.md` and `Learning_Objectives.md` from `syllabus.yaml`.

## Practice

- 22 labs, all local and free. Modules 1-5 use Docker Compose; modules 6-7 use a kind cluster.
- 8 labs start from a **broken environment** and a symptom ("alerts never page", "the log cluster went red", "where did the traces go"). You diagnose, fix and write a short incident note.
- Brewbase failure switches (`INVENTORY_LATENCY_MS`, `FAIL_DB_POOL_SIZE`, `ORDERS_MEMORY_LEAK`, `DROP_READINESS`) give you realistic faults to find.
- Four skill validations: build a stack (junior), repair a pipeline (intermediate), find a failure from telemetry alone (senior), and an architecture and cost review (senior).
- Projects: **P11** Monitoring and alerting stack (intermediate) and **P20** Distributed application observability (advanced).

## Time

About 78 hours: roughly 53 hours of lessons with their labs, plus knowledge checks and practical assignments. Projects are extra. At 6-8 hours a week, plan for 10-13 weeks.

## Environment you need

- A machine with 16 GB RAM recommended (8 GB works if you run one stack at a time), 40 GB free disk.
- Docker Engine or Docker Desktop (Podman and Rancher Desktop also work) with Compose v2.
- kind, kubectl and Helm for modules 6-7.
- A browser for Grafana, Jaeger and OpenSearch Dashboards.
- No cloud account and no paid tools. Commercial platforms (Datadog, New Relic, Splunk) are taught as concepts; their free trials are optional.

Exact tool versions are recorded in each lab.

## Before you start

You need Linux administration (C02) and Docker (C12). Kubernetes (C15) is needed for modules 6-7, and some Python (C05) helps with the exporter and instrumentation labs. Take the self-assessment in [Prerequisites.md](Prerequisites.md).

## How to study it

1. Do the modules in order; each lab builds on the previous stack.
2. Keep one Git repository for your observability configuration from the first lab. By module 7 it is your P11/P20 portfolio.
3. In troubleshooting labs, write down your hypotheses before you look at the hints.
4. When you see a retired tool in an older tutorial (Promtail, Grafana Agent, Jaeger v1 agents, OpenTracing), use the "What changed" notes in the lesson.

## Related courses

- Before: C02 Linux, C12 Docker, C15 Kubernetes (for modules 6-7), C05 Python.
- After: **C22 Site Reliability Engineering** (SLOs, burn-rate alerting policy, incidents), C26 Distributed Systems, C23 Platform Engineering, C27 FinOps.

## Files in this folder

- `syllabus.yaml`: the course design (source of truth).
- `Course_Overview.md`: why this course exists and how it is taught.
- `Prerequisites.md`: what you need first, a self-assessment, and skip guidance.
- `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`: generated from `syllabus.yaml`.
- `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/`: filled in later phases.

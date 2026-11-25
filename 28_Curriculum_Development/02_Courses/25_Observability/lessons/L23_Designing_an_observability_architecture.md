---
id: C25-L23
title: "Designing an observability architecture"
course: C25
module: C25-M8
lesson_number: 23
status: draft
validated_on: null
level: advanced
type: capstone
estimated_minutes: 120
---

## 1. Lesson introduction

This capstone lesson synthesises the entire C25 curriculum into a single deliverable: an observability architecture document for a real (or simulated) production system. You have the building blocks — Prometheus, Loki, Tempo, Pyroscope, OTel Collector, Grafana, kube-prometheus-stack, Alloy, Thanos/Mimir. The challenge is to assemble them correctly for a given organisation's constraints: team size, Kubernetes maturity, compliance requirements, budget, and traffic scale. This lesson walks through the architecture decision framework and produces a reference design for Brewbase's production observability platform.

## 2. Prerequisites

- C25-L01 through C25-L22 (complete C25 course)
- C25-L19: Scaling metrics
- C25-L20: Cardinality and cost
- C25-L22: Commercial platform comparison

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply the observability architecture decision framework to a real system
2. Design a complete component topology for a Kubernetes-based observability platform
3. Write an architecture decision record (ADR) justifying technology choices
4. Identify the operational runbooks required to maintain the platform
5. Define the success metrics for the observability platform itself

## 4. Conceptual explanation

### The architecture decision framework

Before drawing any components, answer these eight questions:

```
1. SCALE: How many active metric series? Log lines/second? Traces/second?
   → Determines single Prometheus vs Thanos vs Mimir; Loki single-binary vs microservices

2. TEAM: How many engineers? What is their Kubernetes maturity?
   → Small team (<20): consider Grafana Cloud; Large team: self-host

3. RETENTION: What compliance requirements drive data retention?
   → Audit logs: 1–3 years; PCI-DSS: 1 year minimum; HIPAA: 7 years

4. MULTI-CLUSTER: Single cluster or multiple regions?
   → Single: kube-prometheus-stack; Multi: Thanos Query or Mimir

5. ALERTING: Who is on-call? What is the SLA?
   → PagerDuty/OpsGenie integration; alert routing design

6. TRACING: What percentage of requests need traces? Latency budget?
   → Head vs tail sampling percentage; Jaeger or Tempo

7. PROFILING: Is performance profiling a P1 operational need?
   → If yes: Pyroscope; if no: skip for now

8. BUILD vs BUY: What is the 3-year TCO of each option?
   → Full calculation with engineering time included
```

### Reference architecture: Brewbase production

**Scale:** 50 services, 10M active metric series, 50K log lines/second, 500 traces/second.
**Team:** 8 engineers, strong Kubernetes expertise.
**Retention:** 90-day metrics, 30-day error logs, 7-day info logs, 1-day debug logs, 30-day traces.
**Clusters:** 2 (production EU, production US).
**Budget:** $8,000/month max observability infrastructure spend.

**Decision:** Self-hosted, Prometheus + Thanos for metrics, Loki single-binary for logs, Tempo for traces, Pyroscope for profiling, Grafana Cloud free tier not needed (self-hosted cost fits budget).

### Component topology

```
Kubernetes Cluster (EU-West)
├── Monitoring Namespace
│   ├── kube-prometheus-stack
│   │   ├── Prometheus (retention: 2h, remote_write disabled)
│   │   ├── Alertmanager (routes → PagerDuty, Slack)
│   │   ├── kube-state-metrics
│   │   └── node-exporter (DaemonSet)
│   ├── Thanos Sidecar (alongside Prometheus)
│   ├── Grafana (dashboards, single instance + DB backup)
│   └── OTel Collector (DaemonSet, receives OTLP from pods)
├── Logging Namespace
│   ├── Loki (single-binary, filesystem storage)
│   │   └── retention: debug=1d, info=7d, warn/error=30d
│   └── Alloy (DaemonSet, collects pod logs → Loki)
├── Tracing Namespace
│   ├── Tempo (single-binary, filesystem storage)
│   │   └── tail sampling: errors=100%, >500ms=100%, rest=5%
│   └── OTel Collector (DaemonSet handles tail sampling)
└── Profiling Namespace
    └── Pyroscope (single-instance, 30-day retention)

Central Observability (shared EU/US)
├── Thanos Query (fans out to EU + US sidecars + Store Gateway)
├── Thanos Store Gateway (reads historical blocks from S3)
├── Thanos Compactor (runs once/hour, downsample+compact)
└── Object Storage (S3: thanos-eu-blocks, thanos-us-blocks)
```

### ADR template: Technology choices

An Architecture Decision Record documents WHY a decision was made, not just what was decided. This is critical for future teams who inherit the system.

```markdown
# ADR-001: Thanos for multi-cluster metrics federation

**Status:** Accepted
**Date:** 2026-01-15
**Deciders:** Platform team

## Context
Brewbase operates two Kubernetes clusters (EU-West, US-East). The operations
team needs a single Grafana dashboard showing aggregate error rates and latency
across both clusters. The current approach (two separate Prometheus instances,
two separate Grafana data sources) requires the on-call engineer to check two
dashboards and mentally correlate the data.

## Decision
Deploy Thanos Sidecar alongside each cluster's Prometheus, and a centralised
Thanos Query instance that fans out to both sidecars and the Thanos Store Gateway.
Grafana will have a single data source pointing to Thanos Query.

## Consequences
- Positive: single global Grafana dashboard; 2-year retention at low cost via S3
- Negative: Thanos components require operational maintenance (compactor, store gateway)
- Risk: Thanos Sidecar object storage upload failure = silent data loss for >2h data
- Mitigation: Alert on thanos_objstore_operation_failures_total > 0 for >5m

## Alternatives considered
1. Prometheus federation: rejected (single-point-of-failure, scrape lag at 180 targets)
2. Grafana Mimir: considered; rejected because team has existing Prometheus expertise
   and Mimir's microservices complexity is not justified at current scale
3. Grafana Cloud (SaaS): considered; at 10M series, Grafana Cloud cost = $8,500/month
   vs self-hosted $1,200/month; self-hosted preferred
```

### Operational runbooks required

A complete observability architecture includes runbooks for:

| Runbook | Triggers | Contents |
|---|---|---|
| Prometheus OOMKill | `prometheus_tsdb_head_series > 50M` | Identify high-cardinality metric, apply `labeldrop`, restart |
| Loki disk full | Loki StoreFull alert | Check compaction status, manually trigger retention, expand PVC |
| Alertmanager silence | PagerDuty alert storm during maintenance | Web UI silence procedure, duration guidelines |
| Grafana dashboard restore | Dashboard accidentally deleted | Git restore from dashboards-as-code repository |
| OTel Collector restart | Collector crash, trace data gap | Restart DaemonSet, verify OTLP receivers are healthy |
| Tempo block corruption | Tempo failing to serve traces | Delete corrupted block, re-query from earlier blocks |

### Observability of the observability platform

The observability platform must observe itself. Key metrics:

```promql
# Prometheus health
prometheus_tsdb_head_series > 50000000     # cardinality alert

# Loki health
loki_ingester_chunks_created_total         # ingestion rate
loki_compactor_delete_requests_processed_total  # retention working

# Tempo health
tempo_distributor_spans_received_total     # trace ingest rate
tempo_query_frontend_queries_total         # query activity

# Alloy health
alloy_component_errors_total               # component failures

# OTel Collector health
otelcol_receiver_accepted_spans_total      # inbound spans
otelcol_exporter_failed_sends_total        # export failures
```

## 5. Architecture and working principles

```mermaid
graph TD
    PODS["Brewbase Pods\n(OTel SDK, Pyroscope SDK)"]
    ALLOY["Alloy DaemonSet\n(logs + profiles)"]
    COLL["OTel Collector DaemonSet\n(traces + metrics)"]
    PROM["Prometheus\n(2h local retention)"]
    LOKI["Loki\n(logs, 30d max)"]
    TEMPO["Tempo\n(traces, 30d)"]
    PYR["Pyroscope\n(profiles, 30d)"]
    TSIDECAR["Thanos Sidecar\n(block upload → S3)"]
    TQUERY["Thanos Query\n(global PromQL)"]
    GF["Grafana\n(dashboards + explore)"]

    PODS -->|"OTLP"| COLL
    PODS -->|"logs"| ALLOY
    PODS -->|"profiles"| PYR
    COLL -->|"metrics"| PROM
    COLL -->|"traces"| TEMPO
    ALLOY -->|"logs"| LOKI
    PROM --> TSIDECAR
    TSIDECAR -->|"blocks"| TQUERY
    TQUERY --> GF
    LOKI --> GF
    TEMPO --> GF
    PYR --> GF
```

## 6. Real-world engineering examples

**The 6-month architecture review:** A scale-up with 80 engineers had deployed observability ad-hoc over 3 years. Prometheus was running with 200M active series and OOMKilling weekly. Loki was storing all logs at the same retention (90 days) at a cost of $45,000/month. Traces were collected in 4 different tools (Jaeger, Zipkin, Datadog APM, and New Relic). The architecture review took 2 weeks. Output: migrate to Thanos (reduce Prometheus memory 60%), implement log retention tiers (reduce Loki costs 85%), standardise on OTel Collector → Grafana Tempo (retire 3 trace backends). Net result: $38,000/month reduction in observability costs and a 40% reduction in MTTR for production incidents.

**The compliance-driven architecture:** A FinTech company needed 7-year audit log retention for HIPAA compliance. Their Loki setup had a 30-day retention policy. Rather than keeping all logs for 7 years in Loki (cost: $600K/year), the architecture separated audit logs from operational logs: audit logs (payment events, authentication events) went to an immutable S3 bucket with Object Lock enabled (cost: $1,200/year at $0.023/GB-month for compressed JSON); operational logs continued on Loki's 30-day retention. Total compliance infrastructure cost: $14,400/year vs. $600,000/year for uniform Loki retention.

## 7. Technical demonstration

```bash
# Architecture validation checklist (not executed — reference)

# 1. Verify all Prometheus external labels are set
# kubectl get secret -n monitoring prometheus-kube-prometheus-prometheus -o yaml | grep external_labels

# 2. Verify Thanos Sidecar is uploading blocks
# kubectl logs -n monitoring thanos-sidecar -c thanos-sidecar | grep "uploaded block"

# 3. Verify OTel Collector is receiving spans
# kubectl exec -n tracing otel-collector-xxx -- curl -s localhost:8888/metrics | grep otelcol_receiver_accepted_spans

# 4. Verify Loki is receiving logs
# kubectl logs -n logging loki-0 | grep "successfully wrote chunk"

# 5. Verify Alertmanager can reach PagerDuty
# kubectl exec -n monitoring alertmanager-xxx -- wget -qO- https://events.pagerduty.com/v2/enqueue

# 6. Architecture diagram generation
# helm get values kube-prometheus-stack -n monitoring > current-config.yaml
# diff current-config.yaml desired-config.yaml
```

## 8. Hands-on lab

**Lab C25-LAB23: Architecture document for Brewbase production**

Write a complete observability architecture document for Brewbase's production environment with the following constraints:
- 50 microservices running in 2 Kubernetes clusters (EU, US)
- 10 million active Prometheus metric series per cluster
- 50,000 log lines per second total
- 500 distributed traces per second
- Team: 6 platform engineers, 60 application engineers
- Budget: $5,000/month maximum for observability infrastructure
- Compliance: no special requirements (startup stage)

The document must include:
1. Scale calculation (verify that the proposed components can handle the stated scale)
2. Component diagram (Mermaid) showing all components and data flows
3. Technology decisions table (Prometheus vs Mimir, Loki vs OpenSearch, Tempo vs Jaeger, etc.) with justification
4. At least 2 Architecture Decision Records (ADRs) for the most important choices
5. Retention policy matrix (all four signals: metrics/logs/traces/profiles)
6. Estimated monthly cost (compute + storage + licensing)
7. List of operational runbooks required (not the runbooks themselves)
8. SLOs for the observability platform itself (uptime, query latency, alert delivery latency)
9. What observability-of-observability alerts would you create? (At least 5 PromQL alert expressions)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Designing for current scale only | Observability platform must be replaced within 2 years as the system grows | Design for 10× current scale; use components that scale horizontally (Thanos, Loki microservices) |
| No retention policy for each signal | Storage costs grow unboundedly; compliance risk | Define retention policy at architecture design time, not after deployment |
| Single Grafana instance with no backup | Dashboard loss from accidental deletion; Grafana downtime = observability blind spot | Dashboards-as-code in Git; Grafana HA with PostgreSQL backend |
| No observability-of-observability alerts | Prometheus OOMKills silently; Loki stops ingesting; on-call unaware | Instrument the platform; alert on the platform's own health metrics |
| Putting Loki, Tempo, Prometheus on the same nodes | Resource contention; Loki disk I/O competes with Prometheus WAL writes | Use Kubernetes node affinity/taints to dedicate nodes per component type |

## 10. Best practices

1. **Design for 10× current scale** — observability platforms are expensive to migrate once established; design for 10× headroom at the initial architecture stage.
2. **Treat dashboards and alerts as code from day 1** — Grafonnet/JSON in Git, PrometheusRule CRDs, AlertmanagerConfig CRDs; a dashboard that only exists in the Grafana UI will be lost.
3. **Alert on the observability platform itself** — if Prometheus is down, Alertmanager is unreachable, or Loki is disk-full, the on-call engineer is blind; monitor the monitoring.
4. **Document the architecture decisions, not just the architecture** — an ADR for each major choice is worth more than the diagram; it explains the constraints and alternatives considered.
5. **Define SLOs for the observability platform** — "99.9% of alerts delivered within 5 minutes" and "p95 dashboard load time < 3 seconds" are measurable SLOs that keep the platform treated as a first-class service, not an afterthought.

## 11. Knowledge check

1. The first step in designing an observability architecture is:

   a) Deploy Prometheus immediately and add other components later based on what breaks
   b) Answer the eight architecture framework questions: scale, team size and maturity, retention/compliance requirements, multi-cluster needs, alerting/on-call design, tracing sampling strategy, profiling need, and build-vs-buy TCO — these questions establish the constraints that determine every technology choice; deploying components first and designing second leads to architectures that must be rebuilt within 18 months as undocumented assumptions break down
   c) Choose the most popular open-source tools and deploy them in the default configuration
   d) Determine the tool that the largest number of team members have used before

2. An Architecture Decision Record (ADR) differs from a system architecture diagram in that:

   a) ADRs are only for rejected decisions; architecture diagrams document accepted ones
   b) An ADR documents the context, decision, consequences, and alternatives considered for a specific architecture choice — it records the reasoning at the time of decision, not just the outcome; architecture diagrams show WHAT was built; ADRs explain WHY it was built that way and what alternatives were rejected; ADRs are most valuable 12–24 months after a decision is made, when the team has changed and no one remembers why a particular technology was chosen; without ADRs, the architecture becomes a black box that cannot be safely changed
   c) ADRs are version-controlled documents; architecture diagrams cannot be version-controlled
   d) ADRs are written by architects; architecture diagrams are written by developers

3. The observability platform's own health should be monitored because:

   a) Cloud providers require observability platform health metrics for SLA guarantees
   b) If Prometheus is down or OOMKilling, Alertmanager is unreachable, or Loki has stopped ingesting, the operations team has no visibility into the production system; a monitoring system that silently fails gives false confidence — the on-call engineer does not know whether "no alerts" means "everything is fine" or "monitoring is broken"; monitoring the monitor closes this gap; at minimum, alert on `prometheus_tsdb_head_series`, `up{job="prometheus"}`, Loki ingestion rate, and Alertmanager connectivity
   c) Kubernetes automatically restarts all crashed monitoring components without alerting
   d) The observability platform consumes 50% of cluster resources; monitoring it prevents over-spending

4. Setting a Prometheus local retention to 2 hours (instead of 15 days) when using Thanos is correct because:

   a) Thanos Sidecar compresses data to 2-hour blocks; longer retention is impossible
   b) Thanos Sidecar uploads TSDB blocks to object storage every 2 hours; once uploaded, the data is durable in S3; keeping 15 days of raw data locally would require 7.5× more local disk than the 2-hour buffer; local SSD is expensive ($0.08–0.16/GB-month) compared to S3 ($0.023/GB-month); the Thanos Store Gateway serves historical data from S3 to Thanos Query on demand; reducing local retention to 2 hours reduces the Prometheus pod's disk requirement from ~500GB to ~20GB at 10M series, reducing PVC cost by 96% without losing any historical data
   c) Prometheus cannot read data older than 2 hours due to TSDB format limitations
   d) Thanos Query ignores data from the last 2 hours; shorter local retention avoids data duplication

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the complete observability architecture document for Brewbase production as described in Lab C25-LAB23. This is the capstone deliverable for C25. It should be a 4–8 page document suitable for presenting to a VP of Engineering as the platform design to approve for implementation.
2. Peer review: exchange your architecture document with another course participant (or evaluate it yourself against the rubric below). Score each section 1–5:
   - Scale calculation accuracy (do the numbers support the component choices?)
   - Decision rationale quality (are ADRs complete and justified?)
   - Cost realism (is the budget calculation accurate using current cloud pricing?)
   - Operational completeness (are all runbooks identified?)
   - Observability-of-observability coverage (are platform health alerts defined?)
3. Reflect: Which of the 23 lessons in this course changed your mental model most significantly? What would you do differently on your next observability project compared to your most recent one?

## 13. Lesson summary

An observability architecture design starts with eight constraints questions (scale, team, compliance, clusters, alerting, tracing, profiling, TCO) before selecting any technology. The reference architecture for a 50-service, 2-cluster, $5K/month-budget platform uses: kube-prometheus-stack + Thanos for metrics, Loki single-binary for logs, Tempo for traces, Pyroscope for profiling, and Grafana as the unified frontend. Architecture Decision Records document why each choice was made and what alternatives were rejected — this is as important as the diagram itself. The observability platform must be observed: it needs its own health metrics, alerts, and runbooks. Dashboards and alerts are code and must live in Git from day one. Design for 10× current scale to avoid rebuilding the architecture as the system grows.

## 14. Further learning

- [Google SRE Book — Monitoring Distributed Systems](https://sre.google/sre-book/monitoring-distributed-systems/)
- [Charity Majors — Observability Engineering (O'Reilly)](https://www.oreilly.com/library/view/observability-engineering/9781492076438/)
- [CNCF Observability Whitepaper](https://www.cncf.io/blog/2022/09/09/the-cncf-observability-whitepaper/)
- [Architecture Decision Records — Michael Nygard](https://cognitect.com/blog/2011/11/15/documenting-architecture-decisions)

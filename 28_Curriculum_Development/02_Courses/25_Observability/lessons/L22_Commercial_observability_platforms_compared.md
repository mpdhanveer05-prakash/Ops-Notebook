---
id: C25-L22
title: "Commercial observability platforms compared"
course: C25
module: C25-M8
lesson_number: 22
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 60
---

## 1. Lesson introduction

The open-source observability stack (Prometheus, Loki, Tempo, Pyroscope, Grafana) covers every use case but requires significant operational expertise to run at scale. Commercial platforms — Datadog, New Relic, Dynatrace, Honeycomb, and the Grafana Cloud SaaS offering — trade control and cost for simplicity and time-to-value. This lesson is a decision-making framework: when to choose each, what the total cost of ownership looks like at scale, and how to avoid vendor lock-in.

## 2. Prerequisites

- C25-L01: The questions production asks
- C25-L19: Scaling metrics beyond one Prometheus
- C25-L20: Cardinality and cost

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Identify the operational overhead of running the open-source observability stack at scale
2. Compare the feature sets and pricing models of Datadog, New Relic, Dynatrace, Honeycomb, and Grafana Cloud
3. Apply the build-vs-buy decision framework to a given organisation's observability needs
4. Design a hybrid architecture that uses commercial SaaS for some signals and self-hosted for others
5. Identify the lock-in risks of proprietary agents and how to mitigate them with OTel

## 4. Conceptual explanation

### The operational overhead of self-hosting

Running the full open-source stack requires:

| Component | Operational tasks | Effort |
|---|---|---|
| Prometheus | Capacity planning, federation/Thanos, WAL management, upgrades | High |
| Loki | Log retention, compaction, query optimisation, schema migration | Medium-high |
| Tempo | Block storage management, compaction, Jaeger→Tempo migration | Medium |
| Grafana | Dashboard governance, user management, plugin updates | Low-medium |
| Alertmanager | Routing rules, silences, deduplication, on-call integration | Medium |
| **Total** | 1–2 engineers at 10–15% of their time per 100 services | — |

For organisations under 50 engineers and fewer than 100 services, the ROI of self-hosting is often negative — the engineers who would run the observability platform could be building product features instead.

### Platform comparison

| Platform | Pricing model | Strengths | Weaknesses |
|---|---|---|---|
| **Datadog** | Per host/container + per metric + per log GB + per trace | Easiest onboarding; best APM trace UI; widest integration library; AI anomaly detection | Most expensive at scale; proprietary agent; cardinality pricing unpredictable |
| **New Relic** | Per user + per data GB ingested | Full-stack coverage in one agent; NRQL is powerful; free tier is generous | Query language lock-in (NRQL); UI learning curve |
| **Dynatrace** | Per host unit (DPU) | Automatic dependency mapping (SmartScape); AI root cause (Davis); strong enterprise SAP/IBM support | Most opinionated; least flexibility; expensive for microservices |
| **Honeycomb** | Per event ingested | Best-in-class distributed tracing UI; event-driven model (not metrics-centric); ideal for traces | Not a full observability platform; no native metrics or logs; best paired with Prometheus |
| **Grafana Cloud** | Free tier + pay-as-you-go | Same Grafana/Prometheus/Loki/Tempo stack as self-hosted; OTel-native; most familiar for open-source teams | Limited free tier; cost can grow fast with high cardinality |

### Pricing reality at scale

**Datadog pricing example (1,000 container environment):**
- 1,000 containers × $15/container/month (Pro APM): $15,000/month
- 100GB logs/day × $0.10/GB: $300/month
- Custom metrics: $0.05 per metric per month × 500K metrics: $25,000/month
- **Total: ~$40,000/month ($480,000/year)**

**Self-hosted equivalent:**
- 10 × m6g.4xlarge EC2 instances for Prometheus + Loki + Tempo: ~$2,500/month
- 10TB EBS storage: ~$1,000/month
- 1 engineer at 15% of time ($150K salary): $22,500/year ÷ 12 = $1,875/month
- **Total: ~$5,375/month ($64,500/year)**

At 1,000 containers, self-hosting saves approximately $415,000/year. At 10 containers, Datadog is probably cheaper once you factor in engineering time.

**Break-even analysis:**
- Teams under 20 engineers: use SaaS (time cost of self-hosting exceeds licensing)
- Teams 20–100 engineers: evaluate based on container count and custom metric volume
- Teams over 100 engineers: strong ROI for self-hosting; consider Grafana Cloud as a managed middle ground

### The OpenTelemetry lock-in mitigation strategy

The primary risk of commercial platforms is vendor lock-in through proprietary agents. Datadog Agent, New Relic Agent, and Dynatrace OneAgent instrument your code and send data only to their backends. Migrating away requires reinstalling and reconfiguring every service.

**OTel-first strategy:**
1. Instrument all services with the OTel SDK (not vendor-specific SDKs)
2. Configure the OTel Collector to export to the current vendor
3. When migrating, only change the OTel Collector export endpoint — no code changes required

```yaml
# OTel Collector — vendor-agnostic routing
exporters:
  # Current vendor
  datadog:
    api:
      key: ${DD_API_KEY}
      site: datadoghq.com

  # Future self-hosted destination (migration)
  otlp/tempo:
    endpoint: tempo:4317

  # Dual-write during migration
  otlp/grafana_cloud:
    endpoint: otlp-gateway-prod-us-central-0.grafana.net:443
    headers:
      authorization: Basic ${GRAFANA_CLOUD_TOKEN}

service:
  pipelines:
    traces:
      receivers: [otlp]
      processors: [batch]
      exporters: [datadog]  # change this line to migrate
```

### Hybrid architecture patterns

Not all signals need the same platform:

**Pattern 1: SaaS for traces, self-hosted for metrics**
- Traces have high value-per-event; SaaS trace UIs (especially Honeycomb, Datadog APM) are significantly better than open-source; trace volume is manageable with tail sampling
- Metrics are high volume, low per-sample value; self-hosted Prometheus is very cost-effective

**Pattern 2: Grafana Cloud for logs, self-hosted Prometheus**
- Loki is expensive to operate at large log volumes; Grafana Cloud Loki is managed
- Prometheus is inexpensive to self-host; keep control of metrics

**Pattern 3: Commercial platform during scaling, migrate later**
- Use Datadog or New Relic while the team is small and cannot invest in observability operations
- As the team grows, build the self-hosted stack alongside the commercial platform
- Use OTel-first instrumentation so migration requires only Collector configuration changes

## 5. Architecture and working principles

```mermaid
graph TD
    APP["Brewbase Services\n(OTel SDK instrumented)"]
    COLL["OTel Collector\n(vendor-agnostic pipeline)"]
    DD["Datadog\n(SaaS)"]
    PROM["Prometheus\n(self-hosted metrics)"]
    GC["Grafana Cloud\n(managed Loki + Tempo)"]

    APP -->|"OTLP metrics/logs/traces"| COLL
    COLL -->|"traces → APM"| DD
    COLL -->|"metrics → remote_write"| PROM
    COLL -->|"logs/traces → managed"| GC

    style COLL fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The Datadog bill shock:** A startup deployed Datadog for 15 services at $450/month. As they scaled to 200 services and added custom business metrics, the bill grew to $67,000/month in 18 months. The CTO mandated a 60-day migration to self-hosted. Because the team had used Datadog's proprietary SDK for metrics, every service required code changes. The migration took 4 months and $200,000 in engineering time. If they had used the OTel SDK from the start, the migration would have been a 2-day Collector configuration change.

**The Honeycomb + Prometheus hybrid:** A company used Prometheus for all infrastructure and service metrics (cost: $3,000/month self-hosted) and Honeycomb for distributed traces (cost: $8,000/month SaaS at tail-sampled volume). They got Honeycomb's industry-leading trace query UI for incidents while keeping full control of their metrics. Total observability cost: $11,000/month vs. $38,000/month for an all-Datadog equivalent.

## 7. Technical demonstration

```bash
# OTel Collector configuration for multi-destination export
# (not executed — reference architecture)

# collector.yml with Datadog + fallback to self-hosted Tempo

# exporters:
#   datadog:
#     api:
#       key: ${DD_API_KEY}
#       site: datadoghq.com
#   otlp/tempo:
#     endpoint: "tempo:4317"
#     tls:
#       insecure: true
#
# service:
#   pipelines:
#     traces:
#       receivers: [otlp]
#       processors: [batch, tail_sampling]
#       exporters: [datadog]  # or [otlp/tempo] after migration

# Grafana Cloud free tier limits (as of 2025):
# - 10,000 active metrics series
# - 50GB logs/month
# - 50GB traces/month
# - 500 profiling series
# Sufficient for a development environment
```

## 8. Hands-on lab

**Lab C25-LAB22: OTel Collector multi-destination routing**

1. Configure the OTel Collector to simultaneously export traces to both Grafana Tempo (self-hosted) and to a Grafana Cloud free tier account. Verify that traces appear in both backends.
2. Measure the overhead: add a `spanmetrics` connector to the Collector and compare the RED metrics generated by the Collector to those from the Prometheus direct instrumentation. Are they identical?
3. Create a build-vs-buy decision matrix for Brewbase's hypothetical growth to 500 containers: calculate self-hosted cost and Datadog cost at that scale using current list pricing. At what point does the break-even occur?
4. Research the Grafana Cloud free tier limits and document which Brewbase use cases fit within the free tier vs. requiring a paid plan.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Instrumenting with vendor-specific SDK (Datadog tracer, New Relic agent) | Migration requires code changes in every service | Use OTel SDK; route to vendor via Collector |
| Underestimating custom metric costs in Datadog | Unexpected $20K+ bills when developers add business metrics | Set Datadog budget alerts; use Datadog's metric cardinality explorer before adding metrics |
| Running the same services on both SaaS and self-hosted permanently | Double the ingestion cost; confusing dual sources of truth | Treat the dual-write as a migration state only; commit to one platform within 90 days |
| Choosing Honeycomb without an alternative for metrics | No native metrics in Honeycomb; must pair with Prometheus | Plan the full observability stack before choosing platforms; Honeycomb requires a metrics companion |
| Ignoring egress costs when sending data to SaaS from cloud | Sending 100GB/day to Datadog from AWS incurs $900/month in egress at $0.09/GB | Account for egress in TCO calculations |

## 10. Best practices

1. **Always instrument with OTel first** — vendor lock-in starts with the SDK, not the backend; OTel SDK + Collector gives you the freedom to change backends without touching application code.
2. **Calculate TCO at 2× and 10× current scale** — a platform that costs $1,000/month at 10 services may cost $100,000/month at 1,000 services; model the cost trajectory before committing.
3. **Use SaaS for signals with high operational cost and high UX value** — distributed traces are expensive to operate well and have high UX value from commercial trace UIs; logs and metrics are cheaper to self-host; this hybrid approach maximises value per dollar.
4. **Set cost alerts in every SaaS platform from day one** — Datadog, New Relic, and Grafana Cloud all support budget alerts; without them, bills can grow unnoticed for months.
5. **Prototype on the free tier before committing** — Grafana Cloud, New Relic, Datadog, and Honeycomb all have free tiers sufficient for a 10-service prototype; use them to evaluate the platform's UX before signing a contract.

## 11. Knowledge check

1. The primary mechanism for avoiding vendor lock-in with commercial observability platforms is:

   a) Using Kubernetes Namespace isolation to prevent proprietary agents from accessing service mesh data
   b) Instrumenting all services with the OpenTelemetry SDK and routing telemetry through the OTel Collector — when you need to migrate from one backend to another, only the Collector's export configuration changes; the application code, the OTel SDK calls, and the instrumentation libraries remain identical; this is a one-line change per Collector config file (changing the exporter endpoint) rather than reinstalling and reconfiguring agents in every service
   c) Storing all telemetry in a vendor-neutral PostgreSQL database
   d) Using a service mesh like Istio to intercept and re-route telemetry after leaving the application

2. At what organisational scale does self-hosted observability typically become more cost-effective than Datadog?

   a) From the first day; self-hosted is always cheaper
   b) When the Datadog bill exceeds the cost of the engineering time required to operate the self-hosted stack — this varies, but typically occurs around 50–200 containers or $5,000–$15,000/month in SaaS spend; below this threshold, the engineering opportunity cost of running Prometheus/Loki/Tempo (1–2 engineers at 10–15% of their time) exceeds the SaaS cost savings; above it, the savings compound quickly because Datadog's pricing scales with containers/metrics/logs while self-hosted scaling costs are predominantly storage (which is cheap)
   c) At exactly 100 containers, because that is when Datadog's Enterprise tier applies
   d) Never; commercial SaaS is always more cost-effective when total cost is calculated

3. Honeycomb is best described as:

   a) A full-stack observability platform covering metrics, logs, and traces in a single product
   b) A distributed tracing and event analysis platform with an industry-leading query UI for exploring high-cardinality trace data — it stores every event (every span) without preaggregation, allowing arbitrary attribute-based slicing; it is NOT a metrics or logs platform; teams that use Honeycomb typically pair it with Prometheus for metrics and optionally Loki or Datadog for logs; it is best suited to teams where distributed trace investigation is the primary observability activity and fast, flexible querying across high-cardinality attributes (user_id, feature_flag, region) is critical
   c) An eBPF-based infrastructure monitoring platform specialising in network metrics
   d) A Prometheus-compatible SaaS with no distributed tracing support

4. The OTel Collector's role in a hybrid SaaS + self-hosted architecture is:

   a) To replace the Prometheus scrape engine with a push-based metrics pipeline
   b) To act as the vendor-agnostic routing layer between instrumented services and multiple observability backends — the same Collector config can simultaneously export traces to Datadog APM, metrics to self-hosted Prometheus via remote_write, and logs to Grafana Cloud Loki; during a migration, the Collector can dual-write to both old and new backends, allowing gradual cutover and verification without changing application code or downtime
   c) To translate Prometheus metrics into Datadog's proprietary StatsD format
   d) To act as a service mesh control plane between microservices

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a commercial platform evaluation scorecard for Brewbase's hypothetical 500-container production environment. Columns: Datadog, New Relic, Grafana Cloud, self-hosted. Rows: monthly cost, setup time, migration risk (low/medium/high), trace UI quality (1–5), metrics coverage, log search quality, Kubernetes integration maturity, vendor lock-in score (1–5), compliance certifications (SOC2, HIPAA, etc.). Score each and make a recommendation with justification.
2. Design the OTel Collector pipeline for a migration from Datadog to self-hosted Grafana stack. The migration must be: (a) zero-downtime, (b) dual-write for 30 days for data validation, (c) reversible within 1 hour if issues are found. Document the Collector config for each phase.
3. Research the concept of "observability as code" and GitOps for observability. How do tools like Grafana's terraform provider, Datadog's Terraform provider, and the Prometheus Operator CRDs support declarative, version-controlled observability configuration? For Brewbase, which approach gives the best balance of automation and auditability?

## 13. Lesson summary

The build-vs-buy decision for observability depends on team size, container scale, and engineering capacity: SaaS platforms (Datadog, New Relic, Dynatrace) provide faster time-to-value but cost 3–8× more than self-hosted at scale. The critical decision principle is to always use the OTel SDK regardless of which backend is chosen, routing telemetry through the OTel Collector — this makes backend migration a configuration change instead of a code change. Hybrid architectures (commercial traces + self-hosted metrics, or Grafana Cloud for managed Loki + self-hosted Prometheus) can optimise for cost and UX simultaneously. At over 100 engineers and 1,000 containers, self-hosted observability typically saves $300,000–$500,000/year compared to Datadog.

## 14. Further learning

- [OpenTelemetry vendor comparison](https://opentelemetry.io/ecosystem/vendors/)
- [Grafana Cloud pricing](https://grafana.com/pricing/)
- [Honeycomb observability book (free)](https://www.honeycomb.io/resources/observability-engineering)
- [Datadog pricing calculator](https://www.datadoghq.com/pricing/)

# 14 - Monitoring, Observability & Logging

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

You cannot run what you cannot see. Learn metrics (Prometheus), dashboards (Grafana), logs (Loki/ELK/OpenSearch), traces (OpenTelemetry/Jaeger), alerting that pages only for user-impacting symptoms, and how SLIs/SLOs connect monitoring to reliability.

## Important concepts

- Metrics, logs, traces (and profiles); cardinality
- Four golden signals, RED and USE methods
- Prometheus data model, PromQL, exporters, Alertmanager
- Grafana dashboards and dashboards-as-code
- Log pipelines and aggregation (Loki, Elastic/OpenSearch, Fluent Bit, Alloy)
- Distributed tracing and context propagation (OpenTelemetry, Jaeger)
- Alerting principles: symptoms over causes, actionable alerts, runbooks
- SLIs, SLOs, SLAs and error-budget alerting
- Commercial platforms: Datadog, New Relic, Splunk

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M14-010 | [Splunk free training (Splunk Education)](https://www.splunk.com/en_us/training/free-courses/overview.html) | Course / Structured Programme | Beginner-Intermediate | Combined | Free (registration required) | Stage 3-5 | Splunk is common in enterprise, banking and security-operations job descriptions; the intro courses are free |
| M14-002 | [Grafana documentation and tutorials](https://grafana.com/docs/grafana/latest/) | Official Documentation | Beginner-Intermediate | Practical | Free | Stage 3-5 | The most widely used open-source dashboarding tool; dashboards-as-code is a common job requirement |
| M14-009 | [Datadog Learning Center](https://learn.datadoghq.com/) | Course / Structured Programme | Beginner-Intermediate | Practical | Free (registration required) | Stage 3-5 | Free courses with temporary hands-on lab environments for a commercial tool common in job descriptions |
| M14-011 | [New Relic documentation](https://docs.newrelic.com/) | Official Documentation | Beginner-Intermediate | Practical | Freemium | Stage 3-5 | Common commercial APM in job descriptions; perpetual free tier allows real practice |
| M14-001 | [Prometheus documentation](https://prometheus.io/docs/introduction/overview/) | Official Documentation | Intermediate | Combined | Free | Stage 3-5 | Prometheus is the default metrics system for Kubernetes and among the most-requested observability skills |
| M14-007 | [Elastic documentation (Elasticsearch, Kibana, Elastic Stack)](https://www.elastic.co/docs) | Official Documentation | Intermediate | Combined | Freemium | Stage 3-5 | ELK remains one of the most frequently named logging stacks in job descriptions |
| M14-008 | [OpenSearch documentation](https://docs.opensearch.org/latest/) | Official Documentation | Intermediate | Combined | Free | Stage 3-5 | Apache-licensed alternative to Elasticsearch, used by AWS OpenSearch Service and many platforms |
| M14-004 | [OpenTelemetry documentation](https://opentelemetry.io/docs/) | Official Documentation | Intermediate | Combined | Free | Stage 4-5 | The vendor-neutral industry standard for telemetry, supported by every major observability vendor |
| M14-003 | [Grafana Loki documentation](https://grafana.com/docs/loki/latest/) | Official Documentation | Intermediate | Practical | Free | Stage 4-5 | Lightweight, cost-efficient log aggregation that pairs naturally with Prometheus and Grafana |
| M14-006 | [Jaeger documentation](https://www.jaegertracing.io/docs/) | Official Documentation | Intermediate | Practical | Free | Stage 4-5 | CNCF-graduated tracing backend commonly paired with OpenTelemetry |
| M14-014 | [Observability Engineering, 2nd Edition (free e-book offered by Honeycomb)](https://www.honeycomb.io/observability-engineering-oreilly-book) | Book | Intermediate-Advanced | Theoretical | Free (registration required) | Stage 5-6 | Influential book that defines modern observability practice; free download sponsored by Honeycomb |
| M14-005 | [OpenTelemetry Demo (Astronomy Shop)](https://github.com/open-telemetry/opentelemetry-demo) | GitHub Repository / Project | Intermediate-Advanced | Practical | Free | Stage 5 | Official, maintained demo for practising observability and incident debugging at zero cost |
| M14-012 | [kube-prometheus (Prometheus Operator stack for Kubernetes)](https://github.com/prometheus-operator/kube-prometheus) | GitHub Repository / Project | Intermediate-Advanced | Practical | Free | Stage 5 | The reference way to monitor Kubernetes with Prometheus; its rules and dashboards teach what to monitor |
| M14-013 | [Dapper, a Large-Scale Distributed Systems Tracing Infrastructure](https://research.google/pubs/dapper-a-large-scale-distributed-systems-tracing-infrastructure/) | Research Paper / Whitepaper | Advanced | Theoretical | Free | Stage 5-6 | The foundational paper behind Zipkin, Jaeger and OpenTelemetry tracing |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M15-005 | [The Art of SLOs (Google workshop materials)](https://sre.google/resources/practices-and-processes/art-of-slos/) | Course / Structured Programme | Intermediate | Free |
| M13-026 | [Wazuh documentation (open-source SIEM/XDR)](https://documentation.wazuh.com/current/) | Official Documentation | Intermediate | Free |
| M15-011 | [Grafana k6 documentation (load testing)](https://grafana.com/docs/k6/latest/) | Official Documentation | Intermediate | Free |
| M08-021 | [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo) | GitHub Repository / Project | Intermediate-Advanced | Free |

**Coverage:** 2 theoretical · 10 practical · 6 combined; 10 official docs/standards; 8 with hands-on practice.

## Practical exercises

1. Deploy kube-prometheus on kind and build a dashboard for your app's RED metrics
2. Instrument a service with OpenTelemetry and view traces in Jaeger
3. Ship logs to Loki and correlate logs with traces in Grafana
4. Write SLO-based burn-rate alerts for an HTTP service
5. Use the OpenTelemetry Demo's feature flags to inject a failure and find it with traces

## Related projects

- **I5 - Monitoring, logging and alerting stack** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i5)
- **A5 - Observability architecture with OpenTelemetry** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a5)

## Career relevance

Core for SRE; expected for DevOps, Platform and Cloud DevOps; Datadog/Splunk familiarity is a common 'preferred' skill.

## Core vs optional

Mandatory: Prometheus + Grafana, logging basics, alerting principles. Optional: tracing depth, a commercial APM, ELK administration.

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **Grafana Agent (Static, Flow, Operator)** (Retired, 2025-11-01): Grafana Alloy (convert existing configs with Alloy's converter) or the upstream OpenTelemetry Collector.
- **Promtail (Grafana Loki log shipper)** (Retired, 2026-03-02): Grafana Alloy (Loki source components; one-command Promtail config conversion) or the OpenTelemetry Collector; use the grafana/alloy Helm chart instead of grafana/promtail.
- **Jaeger v1** (Replaced, 2025-12-31): Instrument with OpenTelemetry SDKs and export OTLP to Jaeger v2 (collector-style YAML configuration).
- **OpenTracing** (Archived, 2022-01-31): OpenTelemetry APIs and SDKs (OpenTelemetry became a CNCF graduated project on 2026-05-21).
- **OpenCensus** (Archived, 2023-07-31): Migrate to OpenTelemetry (use the OpenCensus bridge only as a stopgap).
- **Prometheus 3.0** (Changed, 2024-11-14): Follow the 3.0 migration guide; fix alert rules matching le=1 or quantile values, and update flags in systemd units and Helm values.
- **Grafana OnCall OSS** (Archived, 2026-03-24): Grafana Cloud IRM or another on-call/incident tool.
- **Atlassian Opsgenie** (Deprecated, 2025-06-04 (end of sale); 2027-04-05 (end of support)): Jira Service Management or Compass (Atlassian's migration paths), or another on-call platform.
- **Azure Log Analytics agent (MMA/OMS) and Automation Update Management** (Retired, 2024-08-31): Azure Monitor Agent with Data Collection Rules; Azure Update Manager.
- **Grafana AngularJS plugins and legacy panels** (Retired, Grafana 12 (May 2025)): Use React-based panels/plugins; update provisioned dashboard JSON at the source (Git/config).

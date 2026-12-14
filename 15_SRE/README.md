# 15 - Site Reliability Engineering

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

SRE applies software engineering to operations: define reliability with SLOs, spend error budgets deliberately, eliminate toil, respond to incidents calmly and learn from them blamelessly. It also covers capacity planning, load testing, chaos engineering and disaster recovery.

## Important concepts

- SLIs, SLOs, SLAs and error budgets
- Toil identification and automation
- On-call, incident command, communication and escalation
- Blameless postmortems and learning from incidents
- Capacity planning, load and stress testing
- High availability, fault tolerance, graceful degradation, load shedding
- Disaster recovery (RTO/RPO) and backups
- Chaos engineering
- Release engineering and safe deployments
- Non-abstract large system design (NALSD)

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M15-004 | [Introduction to DevOps and Site Reliability Engineering (LFS162)](https://training.linuxfoundation.org/training/introduction-to-devops-and-site-reliability-engineering-lfs162/) | Course / Structured Programme | Beginner | Theoretical | Free (registration required) | Stage 2-3 | Free official overview that connects DevOps and SRE concepts before deep technical study |
| M15-012 | [School of SRE (LinkedIn)](https://linkedin.github.io/school-of-sre/) | Course / Structured Programme | Beginner-Intermediate | Combined | Free | Stage 2-4 | Free curriculum created by LinkedIn's SRE team for engineers entering SRE |
| M15-006 | [PagerDuty Incident Response Guide](https://docs.pagerduty.com/ops-guides/incident-response-guide) | Tutorial / Guide | Beginner-Intermediate | Combined | Free | Stage 4-6 | Free, widely copied incident-response process based on real operations at PagerDuty |
| M15-005 | [The Art of SLOs (Google workshop materials)](https://sre.google/resources/practices-and-processes/art-of-slos/) | Course / Structured Programme | Intermediate | Combined | Free | Stage 4-5 | Free facilitator and participant materials from Google's SRE team; the best hands-on SLO exercise available |
| M15-011 | [Grafana k6 documentation (load testing)](https://grafana.com/docs/k6/latest/) | Official Documentation | Intermediate | Practical | Free | Stage 4-5 | Modern developer-friendly load-testing tool; performance testing is a common SRE responsibility |
| M15-001 | [Site Reliability Engineering (the Google SRE book)](https://sre.google/sre-book/table-of-contents/) | Book | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | The founding text of SRE, free to read online; most SRE interviews assume familiarity with it |
| M15-007 | [Post-mortems collection (Dan Luu)](https://github.com/danluu/post-mortems) | GitHub Repository / Project | Intermediate-Advanced | Theoretical | Free | Stage 5-6 | The best-known curated index of real outage reports across many companies |
| M15-008 | [How Complex Systems Fail (Richard I. Cook)](https://how.complexsystems.fail/) | Research Paper / Whitepaper | Intermediate-Advanced | Theoretical | Free | Stage 5-6 | Short classic essay that shaped blameless postmortems and resilience engineering |
| M15-009 | [Principles of Chaos Engineering](https://principlesofchaos.org/) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 5-6 | Concise canonical definition of chaos engineering principles |
| M15-002 | [The Site Reliability Workbook](https://sre.google/workbook/table-of-contents/) | Book | Intermediate-Advanced | Combined | Free | Stage 5-6 | Practical companion to the SRE book with worked examples and case studies from multiple companies |
| M15-010 | [Chaos Mesh documentation](https://chaos-mesh.org/docs/) | Official Documentation | Intermediate-Advanced | Practical | Free | Stage 5-6 | Free CNCF tool for practising chaos experiments in a local cluster |
| M15-003 | [Building Secure and Reliable Systems](https://google.github.io/building-secure-and-reliable-systems/raw/toc.html) | Book | Advanced | Theoretical | Free | Stage 5-6 | Free Google book bridging SRE and security; ideal for DevSecOps and senior SRE growth |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M14-014 | [The RED Method: how to instrument your services](https://grafana.com/blog/the-red-method-how-to-instrument-your-services/) | Engineering Blog / Case Study | Intermediate | Free |
| M14-001 | [Prometheus documentation](https://prometheus.io/docs/introduction/overview/) | Official Documentation | Intermediate | Free |
| M02-014 | [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) | Hands-on Lab / Platform | Intermediate-Advanced | Freemium |
| M14-004 | [OpenTelemetry documentation](https://opentelemetry.io/docs/) | Official Documentation | Intermediate | Free |
| M14-013 | [Awesome Prometheus Alerts](https://samber.github.io/awesome-prometheus-alerts/) | Reference / Tool | Intermediate | Free |
| M10-003 | [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) | Standard / Framework | Intermediate-Advanced | Free |
| M11-005 | [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) | Standard / Framework | Intermediate-Advanced | Free |
| M02-013 | [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) | Reference / Tool | Advanced | Free |
| M17-005 | [ClusterLabs Pacemaker documentation (incl. Clusters from Scratch)](https://clusterlabs.org/projects/pacemaker/doc/) | Official Documentation | Advanced | Free |
| M20-004 | [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template) | GitHub Repository / Project | Intermediate | Free |
| M14-012 | [Observability Engineering, 2nd Edition (free e-book offered by Honeycomb)](https://www.honeycomb.io/observability-engineering-oreilly-book) | Book | Intermediate-Advanced | Free (registration required) |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M24-001 | [Netflix TechBlog](https://netflixtechblog.com/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M24-004 | [The GitHub Blog: Engineering](https://github.blog/engineering/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M24-005 | [Engineering at Meta](https://engineering.fb.com/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M24-006 | [Google Cloud Blog (incl. SRE and DevOps posts)](https://cloud.google.com/blog) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M24-009 | [How They SRE](https://github.com/upgundecha/howtheysre) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M24-010 | [USENIX SREcon conference talks](https://www.usenix.org/conference/srecon) | Conference Talks | Intermediate-Advanced | Free |
| M13-022 | [Falco documentation](https://falco.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M10-005 | [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) | Research Paper / Whitepaper | Advanced | Free |
| M20-003 | [AWS Operational Readiness Reviews (ORR)](https://docs.aws.amazon.com/wellarchitected/latest/operational-readiness-reviews/wa-operational-readiness-reviews.html) | Standard / Framework | Intermediate-Advanced | Free |

**Coverage:** 19 theoretical · 7 practical · 7 combined; 10 official docs/standards; 5 with hands-on practice.

## Practical exercises

1. Define SLIs/SLOs and an error-budget policy for a sample service (Art of SLOs workbook)
2. Run a k6 load test, find the breaking point and document capacity
3. Inject pod and network faults with Chaos Mesh and verify alerts and recovery
4. Run a tabletop incident ('wheel of misfortune') and write a postmortem
5. Read 10 public postmortems and classify their root causes and contributing factors

## Related projects

- **I5 - Monitoring, logging and alerting stack** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i5)
- **A5 - Observability architecture with OpenTelemetry** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a5)
- **A8 - Automated incident response** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a8)

## Career relevance

Core for SRE; incident response and SLO thinking are increasingly expected of DevOps and Platform engineers.

## Core vs optional

Mandatory for SRE: SLOs, incident management, postmortems, troubleshooting, Linux/networking depth, coding. Optional: chaos engineering tooling, formal capacity modelling.

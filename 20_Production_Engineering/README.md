# 20 - Production Engineering & Real-World Operations

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

This module ties everything together: production readiness, release and change management, incident response, root-cause analysis, runbooks, backups and disaster recovery, audits and production security. It is what separates someone who has 'done tutorials' from someone ready to be on call.

## Important concepts

- Operational readiness reviews and launch checklists
- Change management and safe rollout (with DORA evidence)
- Incident response, on-call and escalation
- Root-cause and contributing-factor analysis; blameless postmortems
- Runbooks and playbooks
- Backup strategies, restore testing, disaster recovery and business continuity
- Infrastructure and security audits (CIS, Prowler)
- Production security hygiene: patching, access reviews, secrets rotation

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M20-001 | [DORA capabilities catalog and metrics](https://dora.dev/capabilities/) | Standard / Framework | Intermediate | Theoretical | Free | Stage 4-7 | The research-backed standard for measuring and improving software delivery; widely used by hiring managers |
| M20-004 | [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template) | GitHub Repository / Project | Intermediate | Practical | Free | Stage 5-6 | Practical template that makes operational readiness concrete; ideal for portfolio projects |
| M20-006 | [Prowler (open-source cloud security auditing)](https://github.com/prowler-cloud/prowler) | GitHub Repository / Project | Intermediate | Practical | Free | Stage 5-6 | Widely used open-source tool for infrastructure audits and compliance evidence |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | Research Paper / Whitepaper | Intermediate-Advanced | Theoretical | Free | Stage 5-6 | Clear, widely referenced explanation of DR strategies that applies to any cloud |
| M20-002 | [DORA research programme and annual reports](https://dora.dev/research/) | Research Paper / Whitepaper | Intermediate-Advanced | Theoretical | Free (registration required) | Stage 6-7 | The longest-running research programme on software delivery performance; reports are free |
| M20-003 | [AWS Operational Readiness Reviews (ORR)](https://docs.aws.amazon.com/wellarchitected/latest/operational-readiness-reviews/wa-operational-readiness-reviews.html) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 6-7 | Describes the mechanism Amazon uses to turn incident learnings into launch requirements |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-006 | [Atlassian DevOps Guide](https://www.atlassian.com/devops) | Tutorial / Guide | Beginner | Free |
| M06-006 | [BlueGreenDeployment and CanaryRelease (Martin Fowler bliki)](https://martinfowler.com/bliki/BlueGreenDeployment.html) | Tutorial / Guide | Beginner-Intermediate | Free |
| M03-009 | [Wireshark User's Guide](https://www.wireshark.org/docs/wsug_html_chunked/) | Official Documentation | Intermediate | Free |
| M08-006 | [A visual guide on troubleshooting Kubernetes deployments](https://learnkube.com/troubleshooting-deployments) | Tutorial / Guide | Intermediate | Free |
| M02-013 | [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) | Hands-on Lab / Platform | Intermediate-Advanced | Freemium |
| M15-006 | [PagerDuty Incident Response Guide](https://docs.pagerduty.com/ops-guides/incident-response-guide) | Tutorial / Guide | Beginner-Intermediate | Free |
| M13-006 | [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) | Standard / Framework | Intermediate | Free (registration required) |
| M10-003 | [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) | Standard / Framework | Intermediate-Advanced | Free |
| M15-001 | [Site Reliability Engineering (the Google SRE book)](https://sre.google/sre-book/table-of-contents/) | Book | Intermediate-Advanced | Free |
| M02-012 | [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) | Reference / Tool | Advanced | Free |
| M11-006 | [Microsoft Cloud Adoption Framework for Azure](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/) | Standard / Framework | Intermediate-Advanced | Free |
| M15-007 | [Post-mortems collection (Dan Luu)](https://github.com/danluu/post-mortems) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M15-008 | [How Complex Systems Fail (Richard I. Cook)](https://how.complexsystems.fail/) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M15-002 | [The Site Reliability Workbook](https://sre.google/workbook/table-of-contents/) | Book | Intermediate-Advanced | Free |
| M17-006 | [Velero documentation (Kubernetes backup and restore)](https://velero.io/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M16-005 | [Team Topologies (key concepts)](https://teamtopologies.com/key-concepts) | Book | Intermediate-Advanced | Paid |

**Coverage:** 12 theoretical · 5 practical · 5 combined; 7 official docs/standards; 3 with hands-on practice.

## Practical exercises

1. Write a production-readiness checklist and apply it to your capstone project
2. Write runbooks for the three most likely failures of your service
3. Run a DR drill: destroy and restore your environment from code and backups; record RTO/RPO
4. Audit a cloud account with Prowler and remediate the top findings
5. Measure your project's four DORA metrics over two weeks

## Related projects

- **A8 - Automated incident response** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a8)
- **A10 - Multi-cloud infrastructure with DNS failover** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a10)

## Career relevance

Core differentiator for every path at mid and senior level; interviewers probe real incidents you handled.

## Core vs optional

Mandatory: incident response basics, runbooks, backups/restore, change safety. Optional: formal audit frameworks.

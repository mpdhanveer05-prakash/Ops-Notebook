# C17 AWS Cloud Engineering: Course Overview

> Status: **draft** · 2026-11-11 · Companion to `syllabus.yaml` (the source of truth)

## The problem space

AWS has hundreds of services, and most AWS learning material treats them as a catalogue: a video per service, a
console walkthrough, a definition to memorise. Learners who study this way can name services but struggle with the
work employers actually need: deciding how a system should be laid out, making it secure by default, keeping it running
when an availability zone fails, finding out why a request is denied or a target is unhealthy, and keeping the bill
under control.

This course teaches AWS the other way round. It follows one system, Brewbase (React web, Node.js orders API, .NET
inventory API, Python worker, PostgreSQL, Valkey, RabbitMQ), through a realistic journey: a single EC2 instance, then a
proper VPC, then load balancing and Auto Scaling across zones, a managed database with point-in-time recovery,
containers on Fargate, an event-driven notification path with Lambda, a Kubernetes option on EKS, monitoring, auditing,
patching, threat detection and cost control. Each service appears when Brewbase needs it, with the trade-off that made
it the right choice. The C16 capstone design becomes a running AWS deployment in the C17 capstone.

## Where it sits in the curriculum

- **Before:** C16 Cloud Fundamentals (required: the vendor-neutral concepts are not re-taught), C02 Linux and C04
  Networking (required). C12 Docker is needed for the container module; C13 Terraform is recommended but not required
  (C13 itself requires C16 and recommends C17, so either order works; every lab has an "as code" stretch goal).
- **After:** C13 (rebuild as code), C15 Kubernetes, C20 Multi-Cloud, C21 DevSecOps, C22 SRE, C25 Observability,
  C27 FinOps.
- **Paths:** one of the first-cloud choice group (C17, C18, C19) is required on the DevOps, SRE, Platform, Cloud,
  DevSecOps and Cloud DevOps paths. **AWS is the default.** Optional on the Infrastructure path.

## What the job market says

In our analysis of 381 postings, AWS is the most requested cloud: 49.3% of international and 58.1% of Indian postings
(Azure 29.3% / 41.0%, Google Cloud 33.3% / 31.4%). Startups and product companies lean on AWS. Kubernetes appears in
58.7% / 76.2% (including EKS), Terraform in 35.9% / 61.9%, troubleshooting in 43.8% / 61.0%, IAM/RBAC in 17.8% / 31.4%.
Certifications are rarely mandatory; an associate-level AWS certification is a tie-breaker in IT services, not a
requirement, so we teach to production work rather than to an exam.

Depth follows that evidence: identity (5 lessons) and networking (5 lessons) come first and are revisited in every
troubleshooting lab; high availability gets a full module; containers include both ECS and EKS provisioning; and every
module from M2 onwards includes a broken-environment lab (seven in total, counting the IAM denials lab in M1).

## What learners build

- A locked-down account with a budget or spend limit, least-privilege roles, workload roles and guardrail policies
- The Brewbase VPC across three AZs, with tiered security groups, endpoints and private DNS
- EC2 instances from a launch template with IMDSv2 and Session Manager; snapshots, AMIs, S3 and AWS Backup restores
- An ALB with an Auto Scaling group that survives an instance loss and scales for the morning rush
- RDS PostgreSQL with point-in-time restore and an optional Multi-AZ failover
- orders-api on ECS Fargate; an SQS-to-Lambda-to-DynamoDB notification path; an optional EKS cluster with access
  entries and Pod Identity
- CloudWatch alarms and dashboards, a CloudTrail trail queried with Athena, Systems Manager patching
- Cost allocation tags, anomaly monitors and an orphaned-resource finder
- The capstone: Brewbase on AWS, highly available, monitored and cost-controlled, tested by a zone failure and a game day

## How it is taught

- **Scenario first.** Every lesson starts with a Brewbase problem (the morning rush, a deleted table, a 502, a surprise
  bill) and ends with the AWS mechanism that solves it.
- **CLI first, console for exploration.** Labs use the AWS CLI so steps are reproducible and checkable by script;
  the console is used to explore and to verify. Terraform/OpenTofu versions are stretch goals once C13 is done.
- **Theory and practice.** About 30% concept, 70% hands-on; every lesson has a lab.
- **Lab tiers and cost.** 22 labs are `cloud-free` (free services, Always Free limits or a few cents, normally covered
  by Free plan credits) and one is `browser`; 9 labs are `cloud-paid` and optional, each with a cost box, a
  "if forgotten" monthly figure and a cleanup script whose final listing must be empty. The budget step is in L01,
  before any resource exists.
- **Troubleshooting.** Seven labs start from a symptom and a setup script that injects faults: IAM denials, VPC
  reachability, instance boot/connect failures, 502s, failing container tasks, a silent alarm and a game day.
- **Assessment.** Knowledge checks per lesson; three skill validations (a secure foundation build, a timed
  troubleshooting task, and an HA/DR design with oral defence).

## Out of scope, and who owns it

| Topic | Owner |
|---|---|
| Vendor-neutral concepts (service models, HA maths, RTO/RPO, policy evaluation, cost concepts) | C16 (refreshed here) |
| Terraform/OpenTofu, CloudFormation/CDK comparison, Packer | C13 |
| Kubernetes inside the cluster (workloads, Helm, Gateway API, RBAC, GitOps) | C15; C17 covers EKS provisioning and AWS integration only |
| CI/CD pipelines, including GitHub Actions OIDC configuration | C11; C17 owns the IAM side (OIDC provider, trust policy) |
| Organisation-wide policy as code, supply-chain security, security incident response | C21 |
| Incident management process, game-day design, SLOs | C22 |
| Backup engineering depth and project P14 | C24 |
| OpenTelemetry, Prometheus and Grafana depth | C25 |
| Distributed-systems patterns (idempotency, outbox, retries) and project P19 | C26 |
| FinOps framework, commitments strategy, allocation and unit economics | C27 |
| Multi-cloud, migration strategies, cross-cloud networking | C20 |

## Currency notes

- **Free Tier (DEP-17):** accounts created since 2025-07-15 get a Free plan (up to 6 months, up to USD 200 credits,
  some services restricted) or a Paid plan. "12 months free, 750 hours" tutorials describe the legacy model. Joining
  AWS Organizations upgrades a Free plan account to Paid.
- **New sign-up experience (September 2026):** project-based accounts with spend limits and email invites are rolling
  out; not yet in our deprecations data (open question).
- **Cloud9 (DEP-16), CodeStar (DEP-60), OpsWorks (DEP-59)** are closed or ended; use CloudShell, GitHub Actions or
  CodePipeline, and Systems Manager. **CodeCommit (DEP-15)** was reopened to new customers.
- **App Mesh (DEP-61)** is discontinued: use ECS Service Connect. **App Runner, CloudTrail Lake, Systems Manager
  Application Manager and others (DEP-62)** closed to new customers in 2026: use ECS/Fargate or Lambda, and CloudTrail
  trails queried with Athena.
- **EKS aws-auth ConfigMap (DEP-63)** is deprecated: use access entries. **Amazon Linux 2 (DEP-58)** is end of life:
  use AL2023 or Bottlerocket. **ingress-nginx (DEP-04)** is retired. In-tree cloud providers were removed (DEP-47).
- **Security Hub:** the original service is now Security Hub CSPM; a new Security Hub reached GA in December 2025 (not
  yet in our deprecations data; open question).
- **Valkey (DEP-25):** ElastiCache for Valkey matches Brewbase's cache.
- Prices are given as ranges with "verify current pricing"; never quote them as exact.

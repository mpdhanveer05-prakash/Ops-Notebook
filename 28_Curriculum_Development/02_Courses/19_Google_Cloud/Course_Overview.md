# C19 Google Cloud Engineering: Course Overview

> Status: **draft** · 2026-11-11 · Companion to `syllabus.yaml` (the source of truth)

## The problem space

Google Cloud is strongest where modern teams spend much of their time: containers (GKE, Cloud Run), event-driven
serverless, and data analysis (BigQuery). It also differs from AWS and Azure in ways that trip up newcomers: projects
rather than accounts or subscriptions are the main boundary, VPCs are global with regional subnets, firewall rules can
target service accounts, the load balancer is assembled from several resources, and IAM has both allow and deny
policies. Engineers who learn it as "AWS with different names" make expensive or insecure mistakes: default networks,
service account keys in repositories, Cloud SQL instances left running, or health checks blocked by a firewall.

This course teaches Google Cloud through a container-first Brewbase (React web, Node.js orders API, .NET inventory API,
Python worker, PostgreSQL, Valkey, RabbitMQ replaced by Pub/Sub where it fits). Learners start where everyone starts,
with a project, IAM and a single VM, then build the network and load balancer, move data into Cloud Storage and Cloud
SQL, and move code to Cloud Build, Artifact Registry, Cloud Run, Cloud Run functions and optionally GKE Autopilot.
Monitoring, BigQuery analysis of logs and billing data, and Security Command Center complete the operating picture,
and the capstone builds the C16 design on Google Cloud.

## Where it sits in the curriculum

- **Before:** C16 Cloud Fundamentals and C04 Networking (required). C12 Docker is needed in practice for M4; C13
  Terraform recommended; C02 Linux and C05 Python help.
- **After:** C13, C15 Kubernetes, C20 Multi-Cloud, C22 SRE, C25 Observability, C27 FinOps.
- **Paths:** one of C17, C18 or C19 is required on the DevOps, SRE, Platform, Cloud, DevSecOps and Cloud DevOps paths;
  optional on Infrastructure. Most learners take C19 as a second cloud after C17 or C18; the skip guidance in
  `Prerequisites.md` shows how to move faster in that case.

## What the job market says

Google Cloud appears in 33.3% of international and 31.4% of Indian postings in our 381-posting analysis (AWS 49.3% /
58.1%, Azure 29.3% / 41.0%), which is why the curriculum recommends it as a second cloud for most learners and a first
cloud for container-native and data-heavy employers. Kubernetes (58.7% / 76.2%), troubleshooting (43.8% / 61.0%) and
incident response (47.1% / 55.2%) are core across postings. We therefore give containers and serverless the largest
module (5 lessons), include GKE provisioning, and place a broken-environment lab in every module from M1 onwards.
Practice resources in our research are thin for Google Cloud (16 resources, 7 hands-on), and the official lab platform
(now Google Skills) uses credits, so all labs here are original and run in the learner's own project.

## What learners build

- A budgeted project with least-privilege IAM, impersonated service accounts and a deny policy; audit trails
- A custom VPC with service-account-targeted firewall rules, Cloud NAT, Private Google Access and IAP administration
- A managed instance group behind a global Application Load Balancer with autohealing
- A protected Cloud Storage bucket and a Cloud SQL PostgreSQL instance with a point-in-time clone
- A Cloud Build pipeline into Artifact Registry; orders-api on Cloud Run with a canary revision; an idempotent Pub/Sub
  notification function; an optional GKE Autopilot cluster with Gateway and Workload Identity Federation
- Uptime checks, alerting policies, log-based metrics and BigQuery queries over logs and billing data
- Fixed Security Command Center findings, Secret Manager secrets and CMEK encryption
- Cost guardrails, an idle-resource sweep, and the capstone with a game day

## How it is taught

- **Scenario first.** Every lesson opens with a Brewbase problem (a deploy that will not go live, a 502, a surprise
  bill) and ends with the Google Cloud mechanism that solves it.
- **gcloud first.** Labs use gcloud and bq so they are reproducible and checkable by script; the console is used to
  explore and to confirm. Terraform/OpenTofu stretch goals follow C13.
- **Theory and practice.** About 30% concept, 70% hands-on; every lesson has a lab.
- **Lab tiers and cost.** 16 labs are `cloud-free` (Always Free limits or trial credit of cents), 1 is `browser`, and
  7 are `cloud-paid` and optional, each with a cost box, a monthly "if forgotten" figure and project deletion as the
  verified cleanup. The budget is created in L01.
- **Troubleshooting.** Six labs start from symptoms and a fault-injecting setup script: PERMISSION_DENIED, VPC faults,
  startup and connection failures, failed deployments, a bad release with an IAM change, and a game day.
- **Assessment.** Knowledge checks per lesson; three skill validations (a secure foundation build, a timed
  troubleshooting task, and a regional design with oral defence).

## Out of scope, and who owns it

| Topic | Owner |
|---|---|
| Vendor-neutral concepts (service models, HA maths, RTO/RPO, cost concepts) | C16 (refreshed) |
| CI/CD design, pipeline security, deployment strategies | C11; C19 owns Cloud Build configuration and service accounts |
| Terraform/OpenTofu, Infrastructure Manager vs Terraform comparison | C13 |
| Kubernetes inside the cluster (workloads, Helm, Gateway API depth, GitOps) | C15; C19-L15 covers GKE provisioning and Google Cloud integration |
| Organisation-wide policy as code, supply-chain security, security operations | C21 |
| SLOs, incident process, game-day design | C22 |
| OpenTelemetry, Prometheus, Grafana depth | C25 |
| Event-driven patterns and idempotency theory | C26 |
| CUD strategy, allocation, unit economics, FOCUS billing analysis | C27 |
| Hybrid and cross-cloud networking (HA VPN, Interconnect design), migration | C20 |

## Currency notes

- **Cloud Functions is now Cloud Run functions (DEP-68):** same APIs; prefer the Cloud Run-based generation.
- **Container Registry writes are shut down (DEP-12):** use Artifact Registry (`REGION-docker.pkg.dev`).
- **Cloud Source Repositories closed to new customers (DEP-13):** connect GitHub or GitLab to Cloud Build, or use Secure
  Source Manager.
- **Deployment Manager deprecated (DEP-14):** use Infrastructure Manager or Terraform/OpenTofu.
- **Google Cloud Skills Boost is now Google Skills** (platform rename recorded in the research platform data, no DEP id).
- **ingress-nginx retired (DEP-04),** `k8s.gcr.io` replaced by `registry.k8s.io` (DEP-46), in-tree cloud providers
  removed (DEP-47): GKE labs use the GKE Gateway controller.
- **Valkey (DEP-25):** Memorystore for Valkey matches Brewbase's cache. **MinIO community (DEP-55)** is archived; Cloud
  Storage is the object store here.
- Free Tier and trial terms were checked on 2026-11-11; all prices are ranges with "verify current pricing".

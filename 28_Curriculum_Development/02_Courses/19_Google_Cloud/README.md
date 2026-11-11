# C19 Google Cloud Engineering

> Status: **draft** (syllabus only; lessons not yet written, nothing has been tested) · Version 0.1 · 2026-11-11
> Part D, Cloud engineering · Level: beginner → advanced · About 72 hours · 24 lessons in 6 modules
> First-cloud choice group: Google Cloud is most often a **second** cloud (C17 AWS is the default first cloud)

## The pitch

Brewbase's new owners want to move fast with containers and pay only for what they use. In this course you build
Brewbase on Google Cloud the container-first way: a budgeted project and least-privilege IAM, a private VPC you
administer through IAP, a global load balancer, Cloud SQL with point-in-time recovery, images built by Cloud Build into
Artifact Registry, APIs on Cloud Run with canary revisions, order events through Pub/Sub and Cloud Run functions, an
optional GKE Autopilot cluster, and the monitoring, BigQuery analysis and security posture to run it all. Each service
appears when Brewbase needs it, and every module ends with a broken environment to repair.

## Who it is for

- Learners who finished C16 and are targeting container-native, data-heavy or startup employers (Google Cloud appears
  in 33% of international and 31% of Indian postings in our research)
- AWS or Azure engineers adding Google Cloud as a second cloud
- Developers who want a serverless-first route to production for containers
- SRE-path learners who want hands-on time with Google Cloud's operations tooling

## What you will be able to do

- Organise projects and billing; secure them with IAM roles, service-account impersonation and deny policies
- Build and troubleshoot a custom VPC with firewall rules, Cloud NAT, Private Google Access and IAP
- Run Compute Engine VMs and managed instance groups behind Cloud Load Balancing
- Protect data in Cloud Storage and Cloud SQL with lifecycle, private connectivity and point-in-time recovery
- Build with Cloud Build into Artifact Registry and run services on Cloud Run with traffic splitting
- Build event-driven components with Pub/Sub and Cloud Run functions; provision GKE Autopilot with Workload Identity
- Monitor with Cloud Monitoring and Logging, analyse operations and billing data in BigQuery
- Improve posture with Security Command Center, Secret Manager and Cloud KMS
- Diagnose IAM, network, startup, connection and deployment failures; control cost; design for HA and DR

## How the course is organised

| Module | Title | Lessons | Break-the-machine lab |
|---|---|---|---|
| C19-M1 | Projects, IAM and a safe start | L01-L04 | PERMISSION_DENIED (L04) |
| C19-M2 | Brewbase's network on Google Cloud | L05-L07 | The VPC that drops traffic (L07) |
| C19-M3 | Compute and data | L08-L11 | Startup, connection and access failures (L11) |
| C19-M4 | Containers and serverless | L12-L16 | Services that will not deploy (L16) |
| C19-M5 | Observability, data and security | L17-L20 | A bad release and an unexplained IAM change (L20) |
| C19-M6 | Cost, architecture and the Brewbase capstone | L21-L24 | Capstone game day (L24) |

## Time

About 57 hours of lessons and labs plus about 15 hours of assignments and skill validations: **about 72 hours**.
At 8 hours a week, plan for 9 weeks. The capstone (L23) needs one uninterrupted day.

## Environment you need

- Google Cloud CLI (gcloud) locally or Cloud Shell; bq (bundled)
- Docker or Podman; kubectl with gke-gcloud-auth-plugin for the optional GKE lab
- Python 3, jq; optional Terraform or OpenTofu (Deployment Manager is deprecated, DEP-14)
- A Google Cloud billing account. New customers get a Free Trial (USD 300 for 90 days, with restrictions such as no
  GPUs or Windows VMs) and Always Free limits that continue afterwards (verify current terms). Use one lab project per
  module so cleanup is "delete the project".

## Cost

- **Core labs (cloud-free):** about USD 0-3 in total, using Always Free (an e2-micro in us-central1, us-east1 or
  us-west1, Cloud Run, Cloud Build minutes, BigQuery, Pub/Sub) and trial credit, if you clean up as instructed.
- **Optional labs (cloud-paid):** global load balancer, Cloud SQL, GKE, the capstone and game day: about USD 10-25 in
  total if deleted the same day, normally paid from trial credit.
- **If forgotten:** Cloud SQL smallest instance about USD 10-30 per month, a load balancer forwarding rule about USD 18
  per month plus data. Ranges only; verify current pricing.
- Lesson 1 creates a budget before anything billable exists. Budgets alert but do not stop spending.

## How to study it

1. Create a fresh project per module; deleting the project is the most reliable cleanup.
2. Read the full error text: Google Cloud errors name the missing permission, the principal and the resource.
3. In troubleshooting labs, form a hypothesis before opening the setup script.
4. Keep your incident notes; the game day and C19-SV2 use the same format.
5. Finish with the three skill validations; they, not lesson completion, mark the course complete.

## After this course

C13 Terraform (rebuild as code), C15 Kubernetes (if not done), C20 Multi-Cloud, C22 SRE, C25 Observability or C27
FinOps. Google Skills (formerly Google Cloud Skills Boost) offers optional extra labs; this course does not depend on it.

## Status

Draft syllabus. Lessons, labs and setup scripts will be written from `syllabus.yaml`. Nothing has been executed or
validated. `Course_Syllabus.md`, `Learning_Objectives.md` and `Further_Reading.md` are generated by
`_tools/build_curriculum.py`.

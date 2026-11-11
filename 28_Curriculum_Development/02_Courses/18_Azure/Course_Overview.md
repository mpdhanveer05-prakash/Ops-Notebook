# C18 Microsoft Azure Engineering: Course Overview

> Status: **draft** · 2026-11-11 · Companion to `syllabus.yaml` (the source of truth)

## The problem space

Azure is where many enterprises, banks, governments and IT-services accounts run, usually alongside Microsoft 365,
Entra ID and a long history of Windows Server and Active Directory. Engineers in these organisations rarely fail because
they do not know a service exists. They fail because a deployment is blocked by a policy they did not know about, a
managed identity has Contributor but not the data-plane role it needs, a private endpoint resolves to a public address,
or a load balancer probe checks the wrong port. Azure's strengths (a deep resource hierarchy, rich governance, tight
identity integration) are also what makes it confusing to newcomers.

This course teaches Azure through the work of an engineer at an IT-services company delivering Brewbase (React web,
Node.js orders API, .NET inventory API, Python worker, PostgreSQL, Valkey, RabbitMQ) to a Microsoft-centric retail
client. Governance and identity come first, because every later module depends on them. Networking emphasises Private
Link and private DNS, because "private by default" is the norm in these environments. The application platforms
module compares App Service, Functions, Container Apps and AKS for each Brewbase component, so learners can make and
defend the choice. Monitoring, security posture, delivery through Azure DevOps and cost management complete the
operational picture, and the capstone builds the C16 design on Azure.

## Where it sits in the curriculum

- **Before:** C16 Cloud Fundamentals and C04 Networking (required). C07 PowerShell is recommended (labs give Azure CLI
  first with Az PowerShell equivalents); C13 Terraform recommended (every lab has a Bicep or Terraform stretch goal);
  C02 Linux and C03 Windows Server help with VM labs; C12 Docker is needed in practice for the container lessons.
- **After:** C11 CI/CD (Azure Pipelines depth), C13, C15 Kubernetes, C20 Multi-Cloud, C21 DevSecOps, C24
  Infrastructure (hybrid identity), C27 FinOps.
- **Paths:** one of C17, C18 or C19 is required on the DevOps, SRE, Platform, Cloud, DevSecOps and Cloud DevOps paths;
  C18 is **recommended** on the Infrastructure path, where Windows and AD skills transfer directly.

## What the job market says

Azure appears in 41.0% of Indian and 29.3% of international postings in our 381-posting analysis (AWS 58.1% / 49.3%,
Google Cloud 31.4% / 33.3%). Indian IT-services postings in particular lean on Azure, Azure DevOps, Jenkins and Ansible,
and that is where certifications are most often mentioned (AZ-104, AZ-400 and AZ-305 lead the few certification
mentions in Indian postings). We do not teach to an exam, but the course covers the administrator and DevOps skills
those roles test in practice. IAM/RBAC appears in 31.4% of Indian postings and troubleshooting in 61.0%, so identity,
governance and broken-environment labs get the most depth.

Practice resources for Azure are the weakest of the three clouds in our research (22 resources, 5 hands-on), and the
free Microsoft Learn sandboxes have been retired (DEP-69). Our labs are therefore all original, run in the learner's own
subscription, and are designed around free offers with explicit costs.

## What learners build

- A governed subscription: budget, naming and tags, RBAC with a custom role, a policy initiative and locks
- Entra ID groups, an app registration with a federated credential, and managed identities used everywhere
- A hub-and-spoke network with NSGs and ASGs, UDRs, a private endpoint with private DNS, and a zone-redundant
  Standard Load Balancer
- A VM and a Flexible scale set with the Azure Monitor Agent; a secured storage account; Key Vault secrets read by
  managed identity; Azure SQL Database (free offer) and PostgreSQL Flexible Server with point-in-time restore
- The inventory API on App Service, notifications on Functions, orders-api on Container Apps from a private ACR, and an
  optional AKS cluster with Entra integration and workload identity
- KQL queries, alerts and Application Insights telemetry; an improved secure score; a secret-free Azure Pipelines
  deployment
- A cost guardrail set and an orphaned-resource query; the zone-redundant capstone with a game day

## How it is taught

- **Scenario first.** Each lesson begins with a Brewbase delivery problem for the client and ends with the Azure
  mechanism that solves it.
- **CLI and code first.** Labs use Azure CLI (with Az PowerShell equivalents) so they are repeatable and checkable;
  Bicep is used where Azure-native IaC is natural (policy, capstone). The portal is for exploration and evidence.
- **Theory and practice.** About 30% concept, 70% hands-on; every lesson has a lab.
- **Lab tiers and cost.** 21 labs are `cloud-free` (free tiers, always-free offers, credits of cents), 1 is `browser`,
  and 6 are `cloud-paid` and optional, each with a cost box, a monthly "if forgotten" figure and resource-group
  deletion verified by `az group list`. The budget is set in L01.
- **Troubleshooting.** Six labs start from symptoms and a fault-injecting setup script: authorization and policy
  failures, network faults, boot and data-access failures, platform start-up failures, an unannounced change with a
  silent alert, and a game day.
- **Assessment.** Knowledge checks per lesson; three skill validations (a governed private-by-default build, a timed
  troubleshooting task, and a zone-redundant design with oral defence).

## Out of scope, and who owns it

| Topic | Owner |
|---|---|
| Vendor-neutral concepts (service models, HA maths, RTO/RPO, cost concepts) | C16 (refreshed) |
| Azure Pipelines and Azure DevOps in depth (YAML pipelines, agents, artifacts) | C11; C18-L23 is an overview with one deployment |
| PowerShell language and the Az module in depth | C07 |
| Active Directory Domain Services, hybrid identity design, enterprise Windows operations | C03, C24 |
| Bicep compared with Terraform, CloudFormation and Pulumi; Terraform depth | C13 |
| Kubernetes inside the cluster | C15; C18-L19 covers AKS provisioning and Azure integration |
| Organisation-wide policy as code, Microsoft Sentinel operations, security incident response | C21 |
| Observability depth (OpenTelemetry, Prometheus, Grafana) | C25 |
| Reservations and savings-plan strategy, allocation, unit economics | C27 |
| Multi-cloud and hybrid networking (VPN, ExpressRoute design), migration | C20 |

## Currency notes

- **Azure AD is Microsoft Entra ID (DEP-18);** AzureAD and MSOnline PowerShell modules are retired: use Microsoft Graph
  PowerShell. **AzureRM PowerShell is retired (DEP-64):** use Az.
- **Basic Load Balancer retired (DEP-66):** Standard Load Balancer with Standard public IPs.
- **Azure Blueprints deprecated (DEP-67):** use Deployment Stacks and template specs.
- **Log Analytics agent (MMA) and Automation Update Management retired (DEP-65):** Azure Monitor Agent with data
  collection rules, Azure Update Manager.
- **Microsoft Learn sandboxes retired (DEP-69):** labs use your own subscription.
- **ingress-nginx retired (DEP-04)** and in-tree cloud providers removed (DEP-47): relevant to AKS ingress choices.
- **Valkey/Redis (DEP-25):** Azure Cache for Redis is being retired in favour of Azure Managed Redis (dates to verify).
- **Not yet in our deprecations data (open questions):** default outbound access for new subnets, AKS kubenet
  retirement, Linux Consumption plan retirement for Functions, deprecated pod-managed identity, and the free-account
  terms for India.
- All prices are ranges with "verify current pricing".

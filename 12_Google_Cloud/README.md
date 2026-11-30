# 12 - Google Cloud

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Google Cloud is strong in Kubernetes (GKE), serverless containers (Cloud Run) and data analytics, and is common at cloud-native startups. Its Always Free tier and lab platform make it practical for zero-cost projects.

## Important concepts

- Resource hierarchy: organisation, folders, projects
- IAM roles and service accounts
- VPC (global), subnets, firewall rules, Cloud Load Balancing
- Compute Engine, GKE (Autopilot/Standard), Cloud Run, Cloud Run functions
- Cloud Storage, Cloud SQL, BigQuery basics
- Cloud Build and Artifact Registry
- Cloud Monitoring and Logging (Google Cloud Observability)
- Security Command Center; organisation policies

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M12-004 | [Google Cloud Free Program](https://cloud.google.com/free) | Reference / Tool | Beginner | Practical | Free (registration required) | Stage 2 | Always Free limits (e.g., a small VM, Cloud Run) make zero-cost portfolio projects feasible |
| M12-001 | [Google Cloud documentation](https://docs.cloud.google.com/docs) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-6 | Primary reference for Google Cloud, strong in data, Kubernetes and cloud-native companies |
| M12-002 | [Google Skills (formerly Google Cloud Skills Boost)](https://www.skills.google/) | Hands-on Lab / Platform | Beginner-Intermediate | Practical | Freemium | Stage 2-5 | Official lab platform; labs run in temporary Google Cloud projects, so learners incur no cloud bills |
| M12-005 | [Cloud Run documentation](https://docs.cloud.google.com/run/docs) | Official Documentation | Beginner-Intermediate | Practical | Free | Stage 3-4 | Fastest way to deploy a containerised project publicly within free-tier limits |
| M12-003 | [Google Cloud Architecture Center (incl. Well-Architected Framework)](https://docs.cloud.google.com/architecture) | Official Documentation | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | Authoritative design guidance including hybrid/multicloud patterns and disaster-recovery planning |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M19-001 | [FinOps Framework (FinOps Foundation)](https://www.finops.org/framework/) | Standard / Framework | Beginner-Intermediate | Free |
| M08-017 | [Google Kubernetes Engine (GKE) documentation](https://docs.cloud.google.com/kubernetes-engine/docs) | Official Documentation | Intermediate-Advanced | Free |
| M22-001 | [The Cloud Resume Challenge](https://cloudresumechallenge.dev/) | Project / Challenge | Beginner-Intermediate | Free |
| M24-006 | [Google Cloud Blog (incl. SRE and DevOps posts)](https://cloud.google.com/blog) | Engineering Blog / Case Study | Intermediate-Advanced | Free |

**Coverage:** 3 theoretical · 4 practical · 2 combined; 5 official docs/standards; 3 with hands-on practice.

## Practical exercises

1. Deploy a container to Cloud Run from a GitHub Actions pipeline using Workload Identity Federation
2. Create a GKE Autopilot cluster and deploy a Helm chart
3. Set up uptime checks and an alerting policy in Cloud Monitoring
4. Complete one Google Skills skill-badge challenge lab

## Related projects

- **B6 - Deploy a web app on a cloud VM with DNS and HTTPS** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b6)
- **I6 - Secure CI/CD pipeline (DevSecOps)** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i6)

## Career relevance

Valuable for startups and data-heavy companies; good second cloud for Platform and SRE engineers working with Kubernetes.

## Core vs optional

Optional unless your target employers use GCP. Learn the concepts that differ from AWS (projects, global VPC, service accounts).

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **Google Container Registry (gcr.io)** (Replaced, 2025-03-18 (writing to Container Registry unavailable)): Use Artifact Registry (REGION-docker.pkg.dev/PROJECT/REPO/IMAGE) or set up gcr.io repositories in Artifact Registry; replace gcloud container images commands with gcloud artifacts docker.
- **Google Cloud Source Repositories** (Deprecated, 2024-06-17): Secure Source Manager, or GitHub/GitLab/Bitbucket connected to Cloud Build.
- **AWS Cloud9** (Deprecated, 2024-07-25): AWS CloudShell, AWS Toolkit IDE extensions (VS Code, JetBrains), GitHub Codespaces or a local IDE.
- **AWS Free Tier (new accounts)** (Changed, 2025-07-15): Set budgets and alerts, tear down lab resources, and upgrade to the Paid plan before 6 months if the account must persist.
- **Azure Active Directory -> Microsoft Entra ID** (Renamed, 2023-08 onward): Use Entra ID terminology; use Microsoft Graph PowerShell (Mg* cmdlets) or Microsoft Entra PowerShell instead of AzureAD/MSOnline modules.
- **Kubecost / OpenCost** (Changed, 2024-09 (deal); kubecost.com redirect observed 2026-11-11): Use OpenCost for open-source Kubernetes cost-allocation labs; IBM Kubecost/Apptio for commercial use.
- **AWS OpsWorks Stacks** (Retired, 2024-05-26): AWS Systems Manager, CloudFormation/CDK/Terraform, or self-managed Chef/Puppet/Ansible.
- **AWS App Mesh** (Retired, 2026-09-30): Amazon ECS Service Connect for ECS (AWS-recommended); for EKS use a mesh such as Istio or Linkerd, or Amazon VPC Lattice.
- **AWS services moved to maintenance in 2026 (App Runner, CloudTrail Lake, Audit Manager, others)** (Deprecated, 2026-04-30; 2026-05-31; 2026-07-30): On new accounts choose alternatives, e.g. ECS on Fargate or Lambda instead of App Runner, CloudTrail trails to S3 queried with Athena instead of CloudTrail Lake.
- **AzureRM PowerShell module** (Retired, 2024-02-29): Az PowerShell module (e.g. New-AzVM instead of New-AzureRmVM; Az.Tools.Migration helps) or Azure CLI.
- **Azure Basic Load Balancer** (Retired, 2025-09-30): Standard Load Balancer with Standard public IPs (Microsoft provides an upgrade PowerShell module).
- **Google Cloud Functions -> Cloud Run functions** (Renamed, 2024-08): Use Cloud Run functions naming; prefer 2nd gen (Cloud Run-based) for new work.

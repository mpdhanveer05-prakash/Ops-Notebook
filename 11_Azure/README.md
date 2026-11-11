# 11 - Microsoft Azure

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Azure dominates many enterprises, banks and Indian IT-services accounts, often alongside Active Directory/Entra ID and Azure DevOps. Learn identity, governance, networking, compute, storage, AKS and monitoring, guided by the Well-Architected and Cloud Adoption Frameworks.

## Important concepts

- Tenants, subscriptions, management groups, resource groups
- Microsoft Entra ID, RBAC and managed identities
- Azure Policy, tags, landing zones and governance
- Virtual Networks, NSGs, Load Balancer, Application Gateway, Private Link
- Virtual Machines, App Service, Functions
- Azure Storage, Azure SQL, Key Vault
- AKS and Azure Container Registry
- Azure Monitor, Log Analytics, Defender for Cloud
- Azure DevOps (Boards, Repos, Pipelines) and Bicep

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M11-002 | [Azure Fundamentals: Describe cloud concepts (Microsoft Learn, AZ-900 path)](https://learn.microsoft.com/en-us/training/paths/microsoft-azure-fundamentals-describe-cloud-concepts/) | Course / Structured Programme | Beginner | Theoretical | Free | Stage 1-2 | Free, official, beginner-friendly cloud-concepts path and the first step towards AZ-900 |
| M11-008 | [Azure for Students (and Azure free account)](https://azure.microsoft.com/en-us/free/students/) | Reference / Tool | Beginner | Practical | Free (registration required) | Stage 2 | Removes the cost barrier for students, including in India; essential for hands-on cloud projects |
| M11-001 | [Microsoft Azure documentation](https://learn.microsoft.com/en-us/azure/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-6 | Primary reference for Azure, dominant in many enterprises and Indian IT-services accounts |
| M11-007 | [Azure DevOps documentation](https://learn.microsoft.com/en-us/azure/devops/) | Official Documentation | Beginner-Intermediate | Combined | Freemium | Stage 2-5 | Azure DevOps is widely used in enterprises and Indian IT services and is frequently named in job descriptions |
| M11-003 | [Azure Administrator Associate (AZ-104) certification page and free learning paths](https://learn.microsoft.com/en-us/credentials/certifications/azure-administrator/) | Course / Structured Programme | Intermediate | Combined | Free | Stage 3-4 | Free official learning paths and study guide for the most requested Azure certification |
| M11-004 | [Azure Architecture Center (incl. Cloud Design Patterns)](https://learn.microsoft.com/en-us/azure/architecture/) | Official Documentation | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | Large, maintained catalogue of reference architectures plus the widely cited Cloud Design Patterns |
| M11-005 | [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | Microsoft's architecture quality standard, used in design reviews and solution-architect interviews |
| M11-006 | [Microsoft Cloud Adoption Framework for Azure](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 5-6 | The reference for enterprise cloud governance and migration; directly relevant to consulting and IT-services roles |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M06-004 | [Azure Pipelines documentation](https://learn.microsoft.com/en-us/azure/devops/pipelines/) | Official Documentation | Beginner-Intermediate | Free |
| M09-011 | [Fundamentals of Bicep (Microsoft Learn learning path)](https://learn.microsoft.com/en-us/training/paths/fundamentals-bicep/) | Course / Structured Programme | Beginner-Intermediate | Free |
| M19-001 | [FinOps Framework (FinOps Foundation)](https://www.finops.org/framework/) | Standard / Framework | Beginner-Intermediate | Free |
| M08-016 | [AKS baseline architecture (Azure Architecture Center)](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/containers/aks/baseline-aks) | Official Documentation | Intermediate-Advanced | Free |
| M22-001 | [The Cloud Resume Challenge](https://cloudresumechallenge.dev/) | Project / Challenge | Beginner-Intermediate | Free |

**Coverage:** 6 theoretical · 3 practical · 4 combined; 8 official docs/standards; 2 with hands-on practice.

## Practical exercises

1. Activate Azure for Students (or a free account) and set a budget alert
2. Deploy a hub-and-spoke VNet with Bicep or Terraform
3. Deploy a web app with a managed identity reading a Key Vault secret
4. Create an Azure Pipelines YAML pipeline that deploys to App Service or AKS
5. Assign an Azure Policy that denies public IPs and test it

## Related projects

- **B6 - Deploy a web app on a cloud VM with DNS and HTTPS** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b6)
- **I3 - Terraform infrastructure with modules and remote state** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i3)
- **A6 - Internal Developer Platform** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a6)

## Career relevance

Core for Cloud/Cloud DevOps roles in Microsoft-centric enterprises and IT services; Infrastructure engineers with Windows/AD backgrounds transition naturally.

## Core vs optional

Learn Azure deeply if your target employers are Microsoft-centric (common in Indian IT services). Otherwise learn concepts only after mastering one cloud.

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

# 10 - Amazon Web Services (AWS)

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

AWS is the most frequently requested cloud in job descriptions in India and internationally. Focus on identity (IAM), networking (VPC), compute (EC2, Lambda, ECS/EKS), storage (S3, EBS), databases (RDS) and operations (CloudWatch, CloudTrail, Systems Manager), designed according to the Well-Architected Framework.

## Important concepts

- Global infrastructure: regions, AZs; shared responsibility
- IAM: users, roles, policies, least privilege, Organizations and SCPs
- VPC: subnets, route tables, IGW/NAT, security groups, NACLs, endpoints
- EC2, Auto Scaling, Elastic Load Balancing
- S3, EBS, EFS; storage classes and lifecycle
- RDS/Aurora and DynamoDB basics
- Lambda and serverless; ECS and EKS
- Route 53 DNS
- CloudWatch, CloudTrail, Systems Manager
- Security services (GuardDuty, Security Hub, KMS, Secrets Manager)
- Well-Architected pillars; cost management and budgets

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M10-002 | [AWS Skill Builder](https://skillbuilder.aws/) | Course / Structured Programme | Beginner | Combined | Freemium | Stage 2-4 | Hundreds of free official courses, including Cloud Practitioner Essentials and official exam-prep material |
| M10-007 | [AWS Certified Cloud Practitioner Certification Course (freeCodeCamp, Andrew Brown)](https://www.youtube.com/watch?v=NhDYbskXRgc) | Video Course | Beginner | Combined | Free | Stage 2 | Complete free exam-prep course with hands-on follow-alongs from a well-known cloud instructor |
| M10-006 | [AWS Free Tier](https://aws.amazon.com/free/) | Reference / Tool | Beginner | Practical | Free (registration required) | Stage 2 | Essential reading before any hands-on AWS practice; free-tier terms changed for new accounts in 2025 |
| M10-001 | [AWS Documentation](https://docs.aws.amazon.com/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-6 | Primary reference for the cloud most frequently requested in job postings worldwide and in India |
| M10-003 | [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | The architecture review standard used by AWS, partners and employers; central to solutions-architect interviews |
| M10-004 | [AWS Workshops (AWS Builder Center)](https://builder.aws.com/build/workshops) | Hands-on Lab / Platform | Intermediate-Advanced | Practical | Free content (cloud usage may cost) | Stage 4-6 | Hundreds of official workshop guides used at AWS events: the closest thing to guided production projects |
| M10-005 | [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) | Research Paper / Whitepaper | Advanced | Theoretical | Free | Stage 5-6 | Rare first-hand articles by Amazon's senior engineers on how they build and operate reliable systems |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M03-013 | [Tech Fundamentals (Adrian Cantrill)](https://learn.cantrill.io/p/tech-fundamentals) | Course / Structured Programme | Beginner | Free (registration required) |
| M09-010 | [AWS CloudFormation User Guide](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/Welcome.html) | Official Documentation | Beginner-Intermediate | Free |
| M19-001 | [FinOps Framework (FinOps Foundation)](https://www.finops.org/framework/) | Standard / Framework | Beginner-Intermediate | Free |
| M08-015 | [EKS Workshop](https://www.eksworkshop.com/) | Hands-on Lab / Platform | Intermediate | Free content (cloud usage may cost) |
| M13-013 | [flAWS and flAWS 2 (AWS security challenges)](http://flaws.cloud/) | Hands-on Lab / Platform | Intermediate | Free |
| M08-014 | [Amazon EKS Best Practices Guide](https://docs.aws.amazon.com/eks/latest/best-practices/introduction.html) | Official Documentation | Intermediate-Advanced | Free |
| M09-004 | [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M22-001 | [The Cloud Resume Challenge](https://cloudresumechallenge.dev/) | Project / Challenge | Beginner-Intermediate | Free |
| M20-006 | [Prowler (open-source cloud security auditing)](https://github.com/prowler-cloud/prowler) | GitHub Repository / Project | Intermediate | Free |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M24-007 | [AWS Architecture Blog](https://aws.amazon.com/blogs/architecture/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M20-003 | [AWS Operational Readiness Reviews (ORR)](https://docs.aws.amazon.com/wellarchitected/latest/operational-readiness-reviews/wa-operational-readiness-reviews.html) | Standard / Framework | Intermediate-Advanced | Free |

**Coverage:** 7 theoretical · 7 practical · 5 combined; 6 official docs/standards; 7 with hands-on practice.

## Practical exercises

1. Create an AWS account with MFA, a budget alarm and an admin IAM role (no root use)
2. Build a 3-tier VPC by hand, then rebuild it with Terraform
3. Deploy a containerised app to ECS Fargate or EKS behind an ALB
4. Build a serverless API (API Gateway + Lambda + DynamoDB)
5. Run a flAWS challenge and write up each misconfiguration

## Related projects

- **B6 - Deploy a web app on a cloud VM with DNS and HTTPS** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b6)
- **I3 - Terraform infrastructure with modules and remote state** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i3)
- **A1 - Multi-environment cloud infrastructure (landing zone lite)** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a1)

## Career relevance

Core for Cloud, Cloud DevOps and most DevOps roles; SRE and DevSecOps need AWS operations and security depth.

## Core vs optional

Learn ONE cloud deeply first - AWS is the safest default for most markets. Mandatory: IAM, VPC, EC2, S3, a container service, CloudWatch. Optional: data/ML services, advanced networking.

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

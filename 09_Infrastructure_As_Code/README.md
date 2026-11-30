# 09 - Infrastructure as Code, Configuration Management & GitOps

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Infrastructure as Code makes environments reproducible and reviewable. Terraform (or OpenTofu) is the most requested provisioning tool, Ansible the most requested configuration-management tool, and GitOps (Argo CD/Flux) is the standard for Kubernetes delivery. Policy as code and testing make IaC safe.

## Important concepts

- Declarative vs imperative; idempotency
- Terraform/OpenTofu: providers, resources, state, backends, modules, workspaces
- State locking, drift detection and import
- Reusable module design and versioning
- Cloud-native IaC: CloudFormation/CDK, Bicep; Pulumi
- Ansible: inventory, playbooks, roles, collections, Vault
- Legacy configuration management: Chef, Puppet, Salt
- Policy as code (OPA/Conftest, Sentinel, Kyverno)
- IaC testing (terraform test, Terratest) and scanning (Checkov, Trivy)
- GitOps principles; Argo CD and Flux

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M09-008 | [Red Hat Interactive Labs (Ansible, RHEL, OpenShift)](https://www.redhat.com/en/interactive-labs) | Hands-on Lab / Platform | Beginner-Intermediate | Practical | Free (registration required) | Stage 2-5 | Free official browser labs for enterprise automation and Linux skills |
| M09-002 | [HashiCorp Terraform tutorials](https://developer.hashicorp.com/terraform/tutorials) | Tutorial / Guide | Beginner | Practical | Free content (cloud usage may cost) | Stage 3-4 | Official, maintained hands-on tutorials, including Terraform Associate exam-preparation tracks |
| M09-017 | [OpenGitOps principles](https://opengitops.dev/) | Standard / Framework | Beginner-Intermediate | Theoretical | Free | Stage 3-4 | Vendor-neutral definition of GitOps from the CNCF working group; basis of the CGOA certification |
| M09-001 | [Terraform documentation](https://developer.hashicorp.com/terraform/docs) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 3-5 | Terraform is the most requested IaC tool in DevOps and cloud job descriptions; these are the authoritative docs |
| M09-005 | [OpenTofu documentation](https://opentofu.org/docs/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 3-5 | Community-governed fork created after Terraform's licence change and increasingly adopted |
| M09-006 | [Ansible documentation](https://docs.ansible.com/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 3-5 | The most widely used configuration-management tool in DevOps job descriptions, especially in India |
| M09-010 | [AWS CloudFormation User Guide](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/Welcome.html) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 3-4 | AWS-native IaC used in many AWS-centric companies and needed for AWS certifications |
| M09-011 | [Fundamentals of Bicep (Microsoft Learn learning path)](https://learn.microsoft.com/en-us/training/paths/fundamentals-bicep/) | Course / Structured Programme | Beginner-Intermediate | Practical | Free | Stage 3-4 | Free official learning path for Azure-native IaC with guided exercises |
| M09-020 | [DevOps Directive Terraform Course](https://github.com/sidpalas/devops-directive-terraform-course) | GitHub Repository / Project | Beginner-Intermediate | Practical | Free | Stage 3-4 | Free project-based course (video plus repo) following a real-world Terraform workflow end to end |
| M09-007 | [Ansible for DevOps examples (Jeff Geerling)](https://github.com/geerlingguy/ansible-for-devops) | GitHub Repository / Project | Intermediate | Practical | Free | Stage 3-5 | Practical examples from the author of the most popular Ansible book; the code is free even though the book is paid |
| M09-009 | [Pulumi documentation](https://www.pulumi.com/docs/) | Official Documentation | Intermediate | Combined | Freemium | Stage 4-5 | Popular alternative to HCL for platform teams who prefer real programming languages |
| M09-012 | [Chef Infra documentation](https://docs.chef.io/) | Official Documentation | Intermediate | Combined | Freemium | Stage 4 | Still present in large enterprise estates; useful for infrastructure engineers maintaining existing automation |
| M09-013 | [Puppet documentation](https://help.puppet.com/) | Official Documentation | Intermediate | Combined | Freemium | Stage 4 | Common in established enterprises and data-centre automation; still appears in infrastructure roles |
| M09-014 | [Salt Project documentation (Salt User Guide)](https://docs.saltproject.io/salt/user-guide/en/latest/index.html) | Official Documentation | Intermediate | Combined | Free | Stage 4 | Event-driven configuration management still used in some large-scale and telecom environments |
| M09-018 | [Argo CD documentation](https://argo-cd.readthedocs.io/en/stable/) | Official Documentation | Intermediate | Combined | Free | Stage 4-5 | The most widely adopted GitOps tool and increasingly requested in DevOps and platform job descriptions |
| M09-019 | [Flux documentation](https://fluxcd.io/flux/) | Official Documentation | Intermediate | Combined | Free | Stage 4-5 | CNCF-graduated GitOps toolkit that continues under CNCF after Weaveworks' 2024 shutdown |
| M09-003 | [Terraform Best Practices (free e-book)](https://www.terraform-best-practices.com/) | Book | Intermediate-Advanced | Theoretical | Free | Stage 4-5 | Free community guide by the maintainer of terraform-aws-modules, reflecting real large-scale practice |
| M09-015 | [Open Policy Agent (OPA) documentation](https://www.openpolicyagent.org/docs/) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 4-5 | General-purpose CNCF-graduated policy engine behind Gatekeeper and Conftest; core to policy as code |
| M09-004 | [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules) | GitHub Repository / Project | Intermediate-Advanced | Practical | Free | Stage 4-6 | The most widely used community Terraform modules for AWS; reading them teaches real-world module design |
| M09-016 | [Terratest](https://terratest.gruntwork.io/) | Official Documentation | Advanced | Practical | Free | Stage 5 | The most established framework for testing infrastructure code in mature platform teams |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M21-001 | [KodeKloud Engineer (real-world DevOps task simulator)](https://engineer.kodekloud.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |
| M08-010 | [Helm documentation](https://helm.sh/docs/) | Official Documentation | Intermediate | Free |
| M08-011 | [Kustomize: declarative management of Kubernetes objects](https://kubernetes.io/docs/tasks/manage-kubernetes-objects/kustomization/) | Official Documentation | Intermediate | Free |
| M08-021 | [podinfo (sample Go microservice for Kubernetes)](https://github.com/stefanprodan/podinfo) | GitHub Repository / Project | Intermediate | Free |
| M19-004 | [Infracost](https://www.infracost.io/docs/) | Official Documentation | Intermediate | Freemium |
| M13-017 | [Checkov documentation](https://www.checkov.io/) | Official Documentation | Intermediate | Free |
| M13-023 | [HashiCorp Vault documentation and tutorials](https://developer.hashicorp.com/vault/docs) | Official Documentation | Intermediate-Advanced | Free |
| M16-008 | [Crossplane documentation](https://docs.crossplane.io/latest/) | Official Documentation | Advanced | Free |

**Coverage:** 2 theoretical · 13 practical · 13 combined; 19 official docs/standards; 12 with hands-on practice.

## Practical exercises

1. Provision a VPC with public/private subnets and a VM using Terraform with a remote state backend
2. Refactor it into a reusable module and deploy dev and prod from the same code
3. Configure the VM with an Ansible role (NGINX + TLS) and make it idempotent
4. Add Checkov and a Conftest policy to the IaC pipeline
5. Manage a Kubernetes app with Argo CD, promoting dev to prod by pull request

## Related projects

- **I3 - Terraform infrastructure with modules and remote state** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i3)
- **I4 - Ansible configuration management** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i4)
- **A1 - Multi-environment cloud infrastructure (landing zone lite)** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a1)
- **A3 - GitOps deployment platform** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a3)

## Career relevance

Core for DevOps, Cloud, Cloud DevOps and Platform; Infrastructure engineers lean on Ansible; DevSecOps owns IaC scanning and policy.

## Core vs optional

Mandatory: Terraform (or OpenTofu), Ansible basics, GitOps concepts. Optional: Pulumi, CloudFormation/Bicep (cloud-specific roles), Chef/Puppet/Salt (legacy estates only).

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **Terraform Cloud -> HCP Terraform** (Renamed, 2024-04-22 (rename); 2026-03-31 (legacy Free plan EOL)): Use the HCP Terraform Free tier for labs (watch the 500-resource cap) or run Terraform/OpenTofu locally with a remote state backend (S3, GCS, AzureRM).
- **driftctl (Snyk)** (Deprecated, Maintenance mode (date not published)): terraform plan -refresh-only (or tofu plan -refresh-only), HCP Terraform drift detection, or cloud-native configuration tools.
- **Google Cloud Deployment Manager** (Deprecated, 2026-04-01 end of support; 2026-06-30 new users blocked; turndown after 2027-06-30): Infrastructure Manager (managed Terraform) or Terraform/OpenTofu directly.
- **Puppet open source (Perforce) / OpenVox** (Changed, Early 2025): Use OpenVox packages (community, Apache-2.0) or Puppet Core under Perforce terms; Ansible is the common alternative.
- **Azure Blueprints** (Deprecated, Phased from 2026-07-31; retired 2027-01-31): Azure Deployment Stacks (lifecycle and deny settings) plus template specs or Git for versioned Bicep/ARM templates.
- **CDK for Terraform (CDKTF)** (Archived, 2025-12-10): Write HCL (cdktf synth --hcl can eject existing stacks) or use Pulumi/AWS CDK; Terraform/OpenTofu HCL for learning.
- **AWX (Ansible upstream UI/API)** (Changed, Last release 2024-07-02): Learn ansible-core and ansible-navigator; for a supported controller use Red Hat Ansible Automation Platform (trials, Red Hat interactive labs).
- **Salt Project package repositories** (Replaced, 2024-10 (repository); 2025-01-06 (bootstrap domains)): Follow the current Salt install guide (packages.broadcom.com) and salt-bootstrap from GitHub.

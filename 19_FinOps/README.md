# 19 - FinOps & Cloud Cost Optimization

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Cloud cost is an engineering concern. FinOps brings engineering, finance and business together to allocate, forecast and optimise spend. Engineers are expected to tag resources, right-size, use commitments wisely and design cost-aware architectures.

## Important concepts

- Cloud billing models; on-demand, reserved, savings plans, spot/preemptible
- Cost allocation: tags, accounts/projects, showback/chargeback
- Budgets, alerts and anomaly detection
- Right-sizing, autoscaling and scheduling non-production
- Kubernetes cost allocation (OpenCost)
- Unit economics and cost-aware architecture
- FinOps Framework phases and FOCUS billing data

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M19-002 | [Introduction to FinOps (free course, FinOps Foundation)](https://learn.finops.org/introduction-to-finops) | Course / Structured Programme | Beginner | Theoretical | Free (registration required) | Stage 3-4 | Free official introductory course from the FinOps Foundation |
| M19-001 | [FinOps Framework (FinOps Foundation)](https://www.finops.org/framework/) | Standard / Framework | Beginner-Intermediate | Theoretical | Free | Stage 4-6 | The industry-standard framework for cloud financial management, maintained under the Linux Foundation |
| M19-004 | [Infracost](https://www.infracost.io/docs/) | Official Documentation | Intermediate | Practical | Freemium | Stage 4-5 | Shifts cost awareness left into code review, a practical FinOps skill for engineers |
| M19-003 | [OpenCost](https://opencost.io/) | Official Documentation | Intermediate-Advanced | Practical | Free | Stage 5 | Vendor-neutral CNCF project for Kubernetes cost visibility; underpins several commercial tools |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M11-006 | [Microsoft Cloud Adoption Framework for Azure](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/) | Standard / Framework | Intermediate-Advanced | Free |

**Coverage:** 3 theoretical · 2 practical · 0 combined; 4 official docs/standards; 2 with hands-on practice.

## Practical exercises

1. Create budgets and alerts on every cloud account you use
2. Add Infracost to a Terraform pull-request workflow
3. Install OpenCost and report cost per namespace
4. Write a monthly cost review: top services, waste found, savings actions

## Related projects

- **A9 - Cloud cost optimisation system** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a9)

## Career relevance

Valued for Cloud, Cloud DevOps and Platform engineers; increasingly listed as 'preferred' in senior job descriptions.

## Core vs optional

Mandatory for all cloud roles: budgets, tagging, right-sizing. Optional: FinOps certification, commitment management.

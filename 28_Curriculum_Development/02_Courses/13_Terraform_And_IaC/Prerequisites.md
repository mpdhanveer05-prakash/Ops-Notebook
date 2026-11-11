# C13 Infrastructure as Code with Terraform and OpenTofu: Prerequisites

> Draft · 2026-11-11

## Required knowledge

| You need to be able to... | Why C13 needs it | Taught in |
|---|---|---|
| Explain service models and the shared-responsibility line | What IaC manages vs what the provider manages (L01, L18) | C16-L02 |
| Describe and create a cloud VM with cloud-init | VM provisioning (L11), Packer (L13) | C16-L05 |
| Explain virtual networks, subnets, routes and cloud firewalls | Network provisioning (L11) | C16-L08, C16-L09 |
| Explain cloud IAM concepts (identities, roles, policies) | Provider authentication, OIDC in pipelines (L11, L16) | C16-L16 |
| Explain how cloud pricing works and set a budget | Cost boxes, budget alerts, Infracost (L11, L15) | C16-L24 |
| Open your first cloud account safely (MFA, no root keys, budgets) | The one cloud lab (L11) | C16-L04 |
| Use Git: commit, branch, tag, pull request | Module versioning, pipelines (L09, L16) | C09-L09, C09-L10 |

## Recommended knowledge

| Helpful | Where it helps | Taught in |
|---|---|---|
| AWS networking and EC2 (or the Azure/GCP equivalent) | L11 and the P08 project | C17-L06, C17-L11 (or C18/C19) |
| Running containers with Docker | Docker provider labs (L02-L10), Packer docker builder (L13) | C12-L04, C12-L11 |
| Bash, YAML/JSON and `jq` | Reading state and plan JSON (L06, L15) | C06-L14, C06-L15 |
| Python basics | Pulumi lab (L17) | C05-L01 to C05-L05 |
| CI/CD pipeline basics | IaC pipeline (L16) | C11-L17, C11-L19 |
| Kubernetes basics (kind, Helm) | L10 and L12 deploy Brewbase to kind | C15-L01, C15-L17 |

Learners without C12 can still follow: the Docker commands needed in L02-L03 are explained in the lab, but C12-L04
and C12-L11 are strongly recommended.

## Self-assessment (10 questions)

1. In a cloud, what makes a subnet "public"?
2. Why is it a bad idea to create long-lived access keys for the root/owner account?
3. What does a stateful firewall do with return traffic for an allowed outbound connection?
4. What is cloud-init used for on a new VM?
5. Name two cloud resources that cost money even when nothing is using them.
6. What does `git tag v1.2.0` create, and why would a module consumer care?
7. What is the difference between a role and a user in cloud IAM?
8. In JSON, what is the difference between `{"a": [1, 2]}` and `{"a": {"1": 2}}`?
9. What does `docker run -p 8080:80 nginx` do?
10. Why should a pull request be reviewed before a change reaches production?

### Answer key

1. Its route table sends internet-bound traffic to an internet gateway (and instances have public addresses).
2. Root credentials cannot be scoped down; leaked keys give full control of the account and billing.
3. Allows it automatically, because it tracks the connection state.
4. Running first-boot configuration: installing packages, writing files, creating users, starting services.
5. Examples: NAT gateways, load balancers, public IPv4 addresses, unattached volumes and snapshots, idle databases.
6. A named, fixed reference to a commit; consumers pin to it so the module does not change under them.
7. A user is a long-lived identity for a person; a role is assumed temporarily by people or workloads and issues
   short-lived credentials.
8. The first is an object whose `a` is an array; the second is an object whose `a` is another object (map).
9. Runs NGINX and maps port 8080 on the host to port 80 in the container.
10. A second person catches mistakes and unintended effects; the review is also an audit record.

**Scoring:**
- **8-10 correct:** start C13.
- **5-7 correct:** start C13 after reviewing the C16 lessons behind the questions you missed (Q1-Q5, Q7).
- **Fewer than 5 correct:** take C16 first (and C09 if you missed Q6 and Q10).

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Computer | 8 GB RAM minimum (16 GB for L10), 4 CPU cores, 40 GB free disk; Linux, macOS or Windows with WSL2 |
| IaC tools | Terraform and OpenTofu (current 1.x), Packer, TFLint, Trivy, Checkov, Conftest, Infracost CLI |
| Runtime | Docker Engine, kind, Helm 4, kubectl |
| Comparative tools | Pulumi CLI (local backend), Python 3, cfn-lint, AWS CDK CLI (Node.js), Bicep CLI |
| Accounts | One cloud account with a budget alert (AWS default; Azure or Google Cloud fine); free GitHub account |
| Cost | Free for all labs if cloud resources from L11 are destroyed in the same session |

## Skip guidance for experienced learners

| Module | Test-out check | If you pass |
|---|---|---|
| M1 Foundations | Explain BSL vs MPL and the Terraform/OpenTofu split; run LAB02 on both tools in 20 minutes | Skip M1 |
| M2 Language | Fix LAB05 in under 45 minutes | Skip L03-L04; still do L05 if you needed hints |
| M3 State | Pass C13-SV2 | Skip M3 |
| M4 Modules and environments | Pass C13-SV1 | Skip M4 |
| M5 Real infrastructure | Show a configuration you wrote that provisions a network and VM with tags and budget alert; fix LAB12 | Skip L11-L12; do L13 if you have not used Packer |
| M6 Quality and delivery | Pass C13-SV3 | Skip M6 |
| M7 Other tools | Explain three concrete Terraform/OpenTofu differences and when you would choose CloudFormation or Bicep | Skip L17-L18; do L19 |

Learners who already hold a Terraform certification usually still benefit from L08 (import and drift), L14
(testing) and L19 (OpenTofu migration), which certifications cover lightly.

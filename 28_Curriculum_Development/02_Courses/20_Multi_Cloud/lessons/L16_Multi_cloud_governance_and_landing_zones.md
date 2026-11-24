---
id: C20-L16
title: "Multi-cloud governance and landing zones"
course: C20
module: C20-M6
lesson_number: 16
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A single-cloud organisation applies governance through one provider's hierarchy — AWS Organizations, Azure management groups, or GCP resource hierarchy. A multi-cloud organisation has three separate hierarchies with no native bridge between them. This lesson designs a governance model that each provider implements natively, then enforces it uniformly using Conftest Rego policies against Terraform plans, so the same rule (approved regions, required tags, no public storage) fails consistently whether the plan targets AWS, Azure, or GCP.

## 2. Prerequisites

- C20-L11: Workload identity federation across clouds
- C13-L15: Terraform modules and remote state

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Map resource hierarchies and guardrail mechanisms across AWS, Azure and Google Cloud
2. Design a common governance model with account vending, naming, tagging and guardrails
3. Enforce the same rules on Terraform plans for several providers with Conftest
4. Assess cloud posture across providers with an open-source scanner

## 4. Conceptual explanation

### Resource hierarchies compared

| Concept | AWS | Azure | Google Cloud |
|---|---|---|---|
| **Top level** | Root (AWS Organizations) | Tenant / Root management group | Organisation |
| **Grouping** | Organizational Unit (OU) | Management group | Folder |
| **Billing unit** | Account | Subscription | Project |
| **Guardrail mechanism** | Service Control Policies (SCPs) / Resource Control Policies (RCPs) | Azure Policy / RBAC | Organisation policies / IAM conditions |
| **Tag enforcement** | Tag policies | Azure Policy tag rules | Label constraints via org policies |
| **Account vending** | AWS Control Tower + Account Factory | Subscription vending machine | Project factory (Terraform) |

### Common governance model design

A multi-cloud governance model defines the requirements abstractly and each provider implements them natively:

| Requirement | AWS | Azure | Google Cloud |
|---|---|---|---|
| Approved regions | SCP: `Deny NotAction * if region not in [us-east-1, eu-west-1]` | Azure Policy: `deny` if `location` not in allowed list | Org policy: `gcp.resourceLocations` restricted to approved regions |
| Required tags/labels | Tag policy (enforcement) | Azure Policy: `require tag` | Org policy: label validation (manual or Rego) |
| No public storage | SCP: Deny `s3:PutBucketAcl` with public grants | Azure Policy: deny public access on storage accounts | Org policy: `storage.publicAccessPrevention = enforced` |
| MFA required | IAM condition: `aws:MultiFactorAuthPresent = true` | Entra conditional access policy | Org policy: 2FA requirement |

### Policy as code with Conftest and Rego

Conftest runs Rego policies against `terraform plan -out=plan.json` output. The same policy file can check plans targeting any provider:

```rego
# policies/required_tags.rego
package terraform.required_tags

import rego.v1

deny contains msg if {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}
    not resource.change.after.tags.team
    msg := sprintf("Resource %v is missing required tag 'team'", [resource.address])
}

deny contains msg if {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}
    not resource.change.after.tags.environment
    msg := sprintf("Resource %v is missing required tag 'environment'", [resource.address])
}
```

```rego
# policies/approved_regions.rego
package terraform.approved_regions

import rego.v1

approved_regions := {"us-east-1", "eu-west-1", "eu-central-1", "ap-south-1"}

deny contains msg if {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}
    region := resource.change.after.region
    not region in approved_regions
    msg := sprintf("Resource %v uses unapproved region '%v'", [resource.address, region])
}
```

### Cloud Security Posture Management with Prowler

Prowler is an open-source CSPM tool that checks cloud accounts against security frameworks (CIS, NIST, SOC2, PCI DSS). It supports AWS, Azure, and GCP.

```bash
# Install Prowler
pip install prowler

# Scan AWS account
prowler aws --compliance cis_2.0

# Scan GCP project
prowler gcp --project-id my-project

# Generate HTML report
prowler aws --output-formats html --output-directory ./prowler-reports
```

Prowler findings give a posture baseline. For multi-cloud governance, run Prowler against all accounts monthly and track finding trends.

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "Common governance model"
        RULES[Rego policies:\nrequired tags\napproved regions\nno public storage]
    end

    subgraph "Terraform CI pipeline"
        PLAN_AWS[terraform plan → plan.json\nAWS provider]
        PLAN_AZ[terraform plan → plan.json\nAzure provider]
        PLAN_GCP[terraform plan → plan.json\nGCP provider]
        CONFTEST[conftest test\n--policy policies/]
    end

    subgraph "Provider hierarchy enforcement"
        SCP[AWS SCPs\n+ Tag policies]
        AZPOL[Azure Policy\n+ Management groups]
        GCPORG[GCP Org policies\n+ Folders]
    end

    RULES --> CONFTEST
    PLAN_AWS --> CONFTEST
    PLAN_AZ --> CONFTEST
    PLAN_GCP --> CONFTEST
    CONFTEST -->|Pass| SCP
    CONFTEST -->|Pass| AZPOL
    CONFTEST -->|Pass| GCPORG

    style RULES fill:#4285f4,color:#fff
    style CONFTEST fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The tag policy that wasn't cross-provider:** A manufacturing company enforced tags in AWS using Tag Policies. All AWS resources had mandatory `team` and `cost-centre` tags. When they expanded to GCP, there was no equivalent enforcement — GCP labels were added to new projects optionally. 18 months later, 60% of GCP resources had no labels. Cost allocation was impossible for the GCP estate. Fix: add Rego policies to the CI pipeline that enforce the same label requirements on GCP Terraform plans as the Tag Policy enforces on AWS. Run Prowler to find existing unlabelled resources and create remediation tickets.

**The region that wasn't blocked:** A financial services company's AWS SCP blocked all regions except `us-east-1` and `eu-west-1`. Their GCP organisation policy had `gcp.resourceLocations` restricted similarly. But their Azure policy was misconfigured: it was set to `audit` mode instead of `deny`. An engineer accidentally deployed a storage account in `eastus2` (not approved). The company only discovered this during a quarterly Prowler scan. Fix: change Azure policies from `audit` to `deny`. Add a CI check that verifies all Azure policies are in `deny` mode before applying.

**The public S3 bucket that slipped through:** A team had an SCP blocking public ACLs on S3. A developer created a bucket using the console (not Terraform) and enabled a static website, which set the bucket policy to public. The SCP blocked ACL public grants but not public bucket policies. The bucket was public for 11 days before a Prowler scan found it. Post-incident: add a Rego policy checking `aws_s3_bucket_public_access_block.block_public_policy = true` to all S3 bucket plans, and add a Prowler check to the daily scan.

## 7. Technical demonstration

```bash
# Install Conftest
brew install conftest  # or download from GitHub releases

# Create the policy directory
mkdir -p policies/

cat > policies/required_tags.rego << 'EOF'
package terraform.required_tags

import rego.v1

required_tags := {"team", "environment", "cost-centre"}

deny contains msg if {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}
    some tag in required_tags
    not resource.change.after.tags[tag]
    msg := sprintf("Resource %v is missing required tag '%v'", [resource.address, tag])
}
EOF

cat > policies/approved_regions.rego << 'EOF'
package terraform.approved_regions

import rego.v1

approved := {
    "us-east-1", "eu-west-1", "eu-central-1", "ap-south-1",  # AWS
    "eastus", "westeurope", "southeastasia",                   # Azure
    "us-east1", "europe-west1", "asia-south1"                  # GCP
}

deny contains msg if {
    resource := input.resource_changes[_]
    resource.change.actions[_] in {"create", "update"}
    region := resource.change.after[r] 
    r in {"region", "location"}
    not region in approved
    msg := sprintf("Resource %v uses unapproved region '%v'", [resource.address, region])
}
EOF

cat > policies/no_public_storage.rego << 'EOF'
package terraform.no_public_storage

import rego.v1

deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket_public_access_block"
    resource.change.actions[_] in {"create", "update"}
    resource.change.after.block_public_policy != true
    msg := sprintf("S3 bucket %v does not block public policies", [resource.address])
}

deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "google_storage_bucket"
    resource.change.actions[_] in {"create", "update"}
    resource.change.after.public_access_prevention != "enforced"
    msg := sprintf("GCS bucket %v does not enforce public access prevention", [resource.address])
}
EOF

# Generate a Terraform plan and test it
cd labs/LAB16_governance/terraform/
terraform init
terraform plan -out=plan.bin
terraform show -json plan.bin > plan.json

# Run Conftest
conftest test plan.json --policy ../../policies/

# Expected output for a non-compliant plan:
# FAIL - plan.json - terraform.required_tags - Resource aws_s3_bucket.brewbase-logs is missing required tag 'cost-centre'
# FAIL - plan.json - terraform.approved_regions - Resource aws_s3_bucket.brewbase-logs uses unapproved region 'us-west-2'

# Fix the plan and re-run until all pass:
# PASS - 3 tests, 0 failures
```

## 8. Hands-on lab

See [labs/LAB16_governance/README.md](../labs/LAB16_governance/README.md).

**Goal:** Write Rego policies for required tags, approved regions, and no-public-storage. Run them with Conftest against provided Terraform plan JSON files for AWS, Azure, and GCP. At least one plan per provider must have a violation. Fix the plans and confirm all pass.

**Success criteria:**
- Each non-compliant plan produces at least one `FAIL` with a clear message
- Each fixed plan produces `PASS` for all three policies
- The same Rego policy file (with no provider-specific branching) applies to AWS, Azure, and GCP plans
- Written comparison of Conftest policy enforcement vs. provider-native guardrails (SCPs, Azure Policy)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Azure Policy in audit mode | Violations logged but not blocked | Change `effect` from `Audit` to `Deny`; retest |
| Rego policy accessing wrong JSON path | Policy never fires, even for violations | Use `terraform show -json plan.bin` and inspect the structure; Rego paths must match the actual JSON |
| SCP too broad | Legitimate operations blocked | Test SCPs with `aws iam simulate-principal-policy` before applying |
| No CSPM scan | Drift between IaC and actual cloud state | Run Prowler monthly and track findings |

## 10. Best practices

1. **Enforce in CI before provider-native guardrails** — Conftest catches violations before resources are created; SCPs/Azure Policy catch them at create time (a request that fails mid-deploy is harder to clean up than one that fails in CI).
2. **Set provider-native policies to `deny`, not `audit`** — `audit` mode is a monitoring tool, not a guardrail; deploy, verify, then switch to `deny`.
3. **Run CSPM monthly and track trends** — a posture that only gets checked when something breaks is not governance.
4. **Account vending automates baseline guardrails** — a manually configured account has human error; a vended account has the same SCP, tag policy, and baseline config every time.
5. **Keep the common governance model in a shared policy repo** — governance rules that exist only in one provider's console diverge; a shared policy repo is the single source of truth.

## 11. Knowledge check

1. The governance layer where "no public S3 bucket" is enforced as a hard block in AWS is:
   a) IAM policy on individual users
   b) Service Control Policy (SCP) on the AWS Organization or Organizational Unit
   c) AWS Config rule with auto-remediation
   d) CloudTrail event filter

2. A Conftest Rego policy that checks Terraform plans for all three providers (AWS, Azure, GCP):
   a) Must be written as three separate files, one per provider
   b) Can be a single file that checks the common JSON structure of `terraform show -json` output, with provider-specific resource type names where needed
   c) Only works for Terraform plans, not OpenTofu plans
   d) Requires provider-specific configuration in the `conftest.toml` file

3. Prowler is used to:
   a) Provision new cloud accounts with baseline configuration
   b) Scan existing cloud accounts against security frameworks and produce posture findings
   c) Enforce Rego policies on Terraform plans before deployment
   d) Monitor Kubernetes cluster security posture

4. The correct approach when a new team needs an AWS account for a new project is:
   a) Give the team owner console access to the management account to create the account
   b) Use an account vending machine (Control Tower + Account Factory) that creates the account with standard SCPs, tag policies, and baseline config already applied
   c) Create the account manually and apply guardrails later
   d) Reuse an existing account to reduce the total account count

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Rego policy that enforces a naming convention: all resource names must start with `brewbase-` for the `production` environment. Test it against two Terraform plans: one compliant, one non-compliant. The policy should pass for `brewbase-web-prod` and fail for `web-prod`.
2. Research AWS Service Control Policies vs. Resource Control Policies (RCPs). What is the difference? Which one controls what principals from outside the account can do to resources? In which release year were RCPs introduced?
3. Build a minimal Prowler scan workflow for the Brewbase AWS account. What CIS Benchmark checks are most relevant for Brewbase's threat model (a web application with a PostgreSQL database and S3 storage)? List 5 specific CIS checks with their IDs.

## 13. Lesson summary

Multi-cloud governance requires a common policy model and provider-specific implementation. AWS uses SCPs and tag policies; Azure uses Azure Policy and management groups; GCP uses organisation policies and folders. All three can be pre-validated by running Conftest Rego policies against `terraform show -json` plan output — the same Rego policy applies to all providers. Set provider-native guardrails to `deny`, not `audit`. Use Prowler for monthly CSPM scanning to detect configuration drift. Account vending machines ensure every new account starts with standard guardrails. Keep the shared policy repo as the single source of truth for governance rules.

## 14. Further learning

- [Open Policy Agent / Rego documentation](https://www.openpolicyagent.org/docs/latest/policy-language/) — Rego language reference
- [Conftest documentation](https://www.conftest.dev/) — policy testing for Terraform plans
- [Prowler documentation](https://docs.prowler.com/) — CSPM scanning for AWS, Azure, GCP
- [AWS Service Control Policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html) — SCP examples and limits
- [Azure Policy built-in definitions](https://docs.microsoft.com/en-us/azure/governance/policy/samples/) — ready-made policy examples
- [GCP Organisation Policy constraints](https://cloud.google.com/resource-manager/docs/organization-policy/org-policy-constraints) — available constraints

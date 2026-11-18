---
id: C13-L15
course: C13
module: C13-M5
title: Static scanning and an introduction to policy as code
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C13-L14]
environment: local
cost: "Free. Trivy, Checkov and Conftest are open-source; Infracost community tier is free."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Terraform 1.11+ or OpenTofu 1.9+", "Trivy 0.55+", "Checkov 3.2+", "Conftest 0.55+", "Infracost (community)"]
diagrams: []
labs: [C13-LAB15]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Static scanning and an introduction to policy as code

## 1. Lesson introduction

A `terraform plan` can succeed and produce a configuration that is insecure, non-compliant, or unexpectedly expensive. Static scanning tools analyse your Terraform code and plan JSON for misconfigurations before they reach a real environment. Policy-as-code tools go further: they let your organisation write, version, test, and enforce rules in code rather than in a wiki page nobody reads.

This lesson teaches you to run Trivy and Checkov against Terraform configurations, interpret and triage their findings, suppress a finding with a documented justification, write a Conftest (Rego) policy that blocks a plan from violating an organisational rule, and estimate the cost impact of a change with Infracost.

**The problem this lesson solves:** a pull request adds a public S3 bucket and an SSH port open to the internet. Neither `terraform validate` nor `terraform plan` flags these as problems. This lesson teaches you to build the gate that catches them.

## 2. Prerequisites

- [C13-L14](L14_Testing_Infrastructure_Code.md): test pipeline context (scanners run alongside tests).

**Self-check:**

1. What is the difference between a misconfiguration and a vulnerability? (Misconfiguration is a configuration choice that is insecure; vulnerability is a known CVE in software.)
2. What does `terraform show -json plan.out` produce? (A JSON representation of the plan file.)
3. What is Rego? (A policy language used by Open Policy Agent and Conftest.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Scan Terraform code and plan JSON with Trivy and Checkov and interpret findings by severity and context.
2. Suppress a finding with a documented justification and explain the risk of blanket skips.
3. Write a Conftest (Rego) policy that rejects a plan violating an organisational rule.
4. Estimate the cost impact of a change from a plan with Infracost.

## 4. Conceptual explanation

### 4.1 Misconfiguration scanning vs vulnerability scanning

| Type | What it finds | Examples |
|---|---|---|
| Misconfiguration | Insecure configuration choices | Public S3 bucket, SSH open to 0.0.0.0/0 |
| Vulnerability | Known CVEs in OS packages or libraries | CVE in a base image package |
| Secret detection | Hardcoded credentials in code | AWS key in a variable default |

Trivy and Checkov both scan misconfigurations. Trivy also scans for CVEs and secrets. KICS is an alternative open-source scanner. Terrascan was archived in 2024.

### 4.2 Trivy

Trivy (by Aqua Security) is a comprehensive scanner. For Terraform:

```bash
# Scan Terraform files (source code)
trivy config --severity HIGH,CRITICAL .

# Scan a plan JSON (more accurate — sees computed values)
terraform plan -out=plan.out
terraform show -json plan.out > plan.json
trivy config plan.json
```

Trivy was merged with tfsec; `tfsec` as a standalone tool is deprecated. Use `trivy config` instead.

Findings include an ID, severity, description, and a remediation suggestion. Example:

```
AVD-AWS-0086 (HIGH): Bucket does not have versioning enabled.
AVD-AWS-0094 (CRITICAL): Bucket ACL is set to public-read-write.
```

### 4.3 Checkov

Checkov (by Bridgecrew/Prisma Cloud) scans Terraform, CloudFormation, Kubernetes manifests, Dockerfiles and more. For Terraform:

```bash
# Scan directory
checkov -d . --framework terraform

# Scan plan JSON
checkov -f plan.json --framework terraform_plan

# Output as JUnit XML for CI
checkov -d . --output junitxml --output-file checkov-results.xml
```

Checkov returns a table of passed and failed checks with check IDs (e.g., `CKV_AWS_20`, `CKV2_AWS_6`).

### 4.4 Suppressing findings

An inline suppression tells the scanner to skip a check on a specific resource with a reason:

**Trivy (HCL annotation):**
```hcl
#trivy:ignore:AVD-AWS-0086
resource "aws_s3_bucket" "logs" {
  bucket = "brewbase-logs"
  # Versioning not needed for access logs; logs are immutable by design.
}
```

**Checkov (HCL annotation):**
```hcl
#checkov:skip=CKV_AWS_20:Public read is intentional for the static website bucket
resource "aws_s3_bucket_acl" "web" {
  bucket = aws_s3_bucket.web.id
  acl    = "public-read"
}
```

**Risk of blanket skips:** `#checkov:skip=ALL` or skipping entire check categories hides real issues. Every suppression must have a justification comment that a reviewer can evaluate. Blanket skips in production configurations are a code-review red flag.

### 4.5 Conftest and Rego

Conftest uses OPA (Open Policy Agent) Rego to evaluate structured data against policies. The input is a plan JSON file; the policy is a `.rego` file:

```rego
# policies/require_cost_centre.rego
package main

deny[msg] {
  resource := input.resource_changes[_]
  resource.change.after != null
  not resource.change.after.tags["cost-centre"]
  msg := sprintf("Resource %s is missing a cost-centre tag", [resource.address])
}
```

```bash
# Generate plan JSON
terraform plan -out=plan.out && terraform show -json plan.out > plan.json

# Run Conftest
conftest test plan.json -p policies/
```

Expected output:
```
FAIL - plan.json - main - Resource aws_instance.web is missing a cost-centre tag
1 test, 0 passed, 1 failure
```

### 4.6 Infracost

Infracost estimates the monthly cloud cost of a plan:

```bash
infracost breakdown --path .
infracost diff --path . --compare-to previous-plan.json
```

Infracost reads the plan and maps resources to cloud pricing. The `diff` command highlights cost increases and decreases between two plans, useful for pull request comments.

### Key terms

| Term | Meaning |
|---|---|
| Misconfiguration | A configuration choice that violates a security or compliance rule |
| Trivy | Open-source scanner for misconfigurations, CVEs and secrets (subsumes tfsec) |
| Checkov | Open-source multi-framework misconfiguration scanner |
| KICS | Open-source scanner covering 25+ frameworks (Checkmarx) |
| Conftest | CLI tool that evaluates structured data (plan JSON) against Rego policies |
| OPA | Open Policy Agent; the policy engine Conftest uses |
| Rego | Policy language used by OPA and Conftest |
| Infracost | Open-source tool that estimates cloud cost from a Terraform plan |
| Inline suppression | An annotation on a resource that skips a specific check with a justification |
| Sentinel | HashiCorp's proprietary policy-as-code language used in HCP Terraform |

## 5. Architecture and working principles

```mermaid
flowchart TD
    subgraph PR["Pull request"]
        CODE["Terraform HCL\n(.tf files)"]
        PLAN["terraform plan -out=plan.out\nterraform show -json plan.out > plan.json"]
    end

    subgraph Scanners["Scanners"]
        TRIVY["trivy config\nMisconfiguration scan"]
        CHECKOV["checkov -d . / -f plan.json\nMulti-framework scan"]
        CONFTEST["conftest test plan.json\nOrg policy enforcement"]
        INFRA["infracost diff\nCost estimate"]
    end

    subgraph Outcomes["Outcomes"]
        BLOCK["❌ PR blocked"]
        PASS["✅ PR approved"]
        COMMENT["💬 Cost summary posted to PR"]
    end

    CODE --> TRIVY
    CODE --> CHECKOV
    PLAN --> CONFTEST
    PLAN --> INFRA

    TRIVY -->|HIGH/CRITICAL finding| BLOCK
    CHECKOV -->|FAILED check| BLOCK
    CONFTEST -->|deny rule triggered| BLOCK
    TRIVY -->|clean| PASS
    CHECKOV -->|clean| PASS
    CONFTEST -->|no failures| PASS
    INFRA --> COMMENT
```

## 6. Real-world engineering examples

**E-commerce platform:** Trivy and Checkov run on every pull request. The security team wrote five Conftest policies: require a `cost-centre` tag, block public buckets, require encryption at rest, disallow SSH from 0.0.0.0/0, and require deletion protection on RDS. A suppression without a justification comment is a merge blocker.

**Startup:** Infracost posts a cost diff comment on every PR. When a developer accidentally added a NAT gateway (unexpected $32/month per AZ), the diff comment prompted a conversation before the merge.

**Financial services:** Sentinel policies in HCP Terraform enforce regulatory tagging requirements. Every resource must carry `data-classification` and `owner` tags. The policy runs as a mandatory check before any apply; it cannot be bypassed.

## 7. Technical demonstration

### 7.1 Scan Terraform code with Trivy

```bash
# Install Trivy (Ubuntu)
sudo apt-get install wget apt-transport-https gnupg
wget -qO - https://aquasecurity.github.io/trivy-repo/deb/public.key | sudo apt-key add -
echo "deb https://aquasecurity.github.io/trivy-repo/deb $(lsb_release -sc) main" | sudo tee /etc/apt/sources.list.d/trivy.list
sudo apt-get update && sudo apt-get install trivy

# Scan the configuration
trivy config --severity MEDIUM,HIGH,CRITICAL .
```

Expected output (with a misconfiguration):
```
2024-01-01T12:00:00Z INFO  Scanning for misconfigurations...
brewbase-infra/main.tf (terraform)
  CRITICAL: AVD-GEN-0001 - container running as root
    Container 'orders-api' is running as root
    See also: https://avd.aquasec.com/misconfig/avd-gen-0001
```

### 7.2 Scan a plan JSON with Checkov

```bash
# Install Checkov
pip install checkov

# Generate plan JSON
terraform plan -out=plan.out
terraform show -json plan.out > plan.json

# Scan
checkov -f plan.json --framework terraform_plan --compact
```

Expected output:
```
Check: CKV_DOCKER_2: "Ensure that HEALTHCHECK instructions have been added to container images"
  FAILED for resource: docker_container.orders_api
  File: plan.json
```

### 7.3 Write and run a Conftest policy

```rego
# policies/no_public_containers.rego
package main

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "docker_container"
  resource.change.after.ports[_].ip == "0.0.0.0"
  msg := sprintf(
    "Container %s binds port to 0.0.0.0 — use 127.0.0.1 for local services",
    [resource.address]
  )
}
```

```bash
# Install Conftest
wget https://github.com/open-policy-agent/conftest/releases/download/v0.55.0/conftest_0.55.0_Linux_x86_64.tar.gz
tar xzf conftest_0.55.0_Linux_x86_64.tar.gz
sudo mv conftest /usr/local/bin/

# Test the policy
conftest test plan.json -p policies/
```

### 7.4 Suppress a finding with justification

```hcl
# main.tf
#trivy:ignore:AVD-GEN-0001
resource "docker_container" "worker" {
  # The worker runs as root to access the Docker socket for job execution.
  # Mitigation: container is isolated with no network exposure.
  name  = "brewbase-worker"
  image = "brewbase-worker:1.0.0"
  user  = "root"
}
```

```bash
# Re-scan: the finding is suppressed
trivy config --severity HIGH,CRITICAL .
# No results found after suppression
```

### 7.5 Estimate cost with Infracost

```bash
# Install Infracost
curl -fsSL https://raw.githubusercontent.com/infracost/infracost/master/scripts/install.sh | sh
infracost auth login   # free community account

# Estimate
infracost breakdown --path .

# Diff against previous plan
infracost diff --path . --compare-to previous-plan.json
```

Expected diff output:
```
+ aws_nat_gateway.main  $32.40/month
  + Data processed: $0.045/GB
Monthly cost change: +$32.40 (+15%)
```

## 8. Hands-on lab

**Lab C13-LAB15:** "Break the gate: the pull request blocked by policy"

A pull request to the Brewbase cloud configuration fails CI with Trivy, Checkov and Conftest findings: a public storage bucket, an open SSH port, an unencrypted volume, a missing cost-centre tag, and a blanket skip hiding a real issue. You diagnose each finding, fix the legitimate ones, suppress the accepted risk with a proper justification, and get the pipeline green.

Follow the instructions in [labs/LAB15_Break_The_Gate/README.md](../labs/LAB15_Break_The_Gate/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Trivy/Checkov reports zero findings on a known-bad file | Scanner not targeting the right path or framework | Explicitly pass the directory or `--framework terraform` |
| Suppression annotation has no effect | Annotation is on the wrong line (must be directly above the resource) | Move the annotation to the line immediately before `resource "..."` |
| Conftest `input` is empty | Plan JSON was not generated correctly or path is wrong | Re-run `terraform show -json plan.out > plan.json` and verify the file is non-empty |
| `conftest test` passes even though the policy should trigger | Rego path traversal is incorrect (`[_]` missing on array) | Add `[_]` to iterate over `resource_changes` and `ports` arrays |
| Checkov fails with `ModuleNotFoundError` | Python dependency conflict | Install Checkov in a virtual environment: `python3 -m venv .venv && source .venv/bin/activate && pip install checkov` |
| Infracost returns `No resources found` | The configuration uses providers Infracost does not support (e.g., local/Docker) | Infracost supports AWS, Azure, GCP primarily; local providers return no cost data |
| Blanket skip (`#checkov:skip=ALL`) passes review | Reviewer did not check for justification | Add a CI check that fails on `skip=ALL` patterns |

## 10. Best practices

1. **Scan both source code and plan JSON.** Source scans are fast; plan scans see computed values and are more accurate.
2. **Never use blanket suppressions.** Every suppression must name a specific check ID and include a justification.
3. **Treat HIGH and CRITICAL findings as merge blockers.** MEDIUM findings should be reviewed but may be suppressed with a justification.
4. **Keep policy files in the same repository as the infrastructure code.** Policies drift when separated.
5. **Write tests for Rego policies.** Conftest supports `.rego` test files; use them to verify your deny rules trigger and pass as expected.
6. **Post Infracost diffs to pull requests.** Cost surprises caught before merge are cheaper than cost surprises on the bill.
7. **Review the scanner's maintained status before adopting it.** Terrascan was archived; tfsec merged into Trivy. Use only actively maintained tools.

## 11. Knowledge check

1. Which tool subsumes the deprecated `tfsec`?
   - a) Checkov
   - b) Trivy ✓
   - c) KICS
   - d) Conftest

2. What is the difference between scanning Terraform source files and scanning a plan JSON?
   - a) Plan JSON scanning is faster
   - b) Plan JSON scanning sees computed values that are unknown in source files ✓
   - c) Source file scanning finds more findings
   - d) There is no difference

3. What must accompany every inline suppression annotation?
   - a) A ticket number
   - b) The name of the approving engineer
   - c) A specific check ID and a justification comment ✓
   - d) A link to the security runbook

4. What is the input to a Conftest policy that evaluates a Terraform plan?
   - a) The `.tf` source files
   - b) The binary plan file (`plan.out`)
   - c) The plan JSON produced by `terraform show -json` ✓
   - d) The state file

5. Which Rego keyword signals a policy violation in a `deny` rule?
   - a) `fail`
   - b) `reject`
   - c) `deny` ✓ (the rule name itself; Conftest collects the message)
   - d) `block`

6. What does Infracost `diff` show?
   - a) The difference between two state files
   - b) The cost change between the current plan and a previous plan ✓
   - c) The difference between cloud provider pricing
   - d) The list of resources that changed

7. Sentinel is used in which platform?
   - a) GitHub Actions
   - b) GitLab CI
   - c) HCP Terraform ✓
   - d) Jenkins

## 12. Practical assignment

1. Run Trivy and Checkov against the Brewbase Terraform configuration from LAB11. Document every HIGH and CRITICAL finding.
2. Fix the two most severe findings by correcting the configuration.
3. Suppress one accepted-risk finding with a proper inline annotation and justification comment.
4. Write a Conftest policy in Rego that denies any `docker_container` resource that does not have an `environment` tag in its `labels` block.
5. Run `conftest test` against the plan JSON and verify the policy triggers and then passes after you add the label.

## 13. Lesson summary

Static scanners (Trivy, Checkov) find misconfigurations in Terraform source files and plan JSON before they reach real infrastructure. Findings should be fixed or suppressed with a specific check ID and a written justification — blanket suppressions hide real issues. Conftest and Rego let organisations write, version and enforce custom policies against plan JSON, catching violations that generic scanners cannot. Infracost estimates the monthly cost impact of a plan, surfacing unexpected cost increases in pull request reviews. These tools form the security and compliance layer of the IaC pipeline.

## 14. Further learning

- Trivy documentation: [Terraform misconfiguration scanning](https://aquasecurity.github.io/trivy/latest/docs/scanner/misconfiguration/)
- Checkov documentation: [Terraform scanning](https://www.checkov.io/5.Policy%20Index/terraform.html)
- Conftest: [https://www.conftest.dev/](https://www.conftest.dev/)
- OPA Rego documentation: [https://www.openpolicyagent.org/docs/latest/policy-language/](https://www.openpolicyagent.org/docs/latest/policy-language/)
- Infracost: [https://www.infracost.io/docs/](https://www.infracost.io/docs/)
- Next lesson: [L16 - IaC pipelines and GitOps for infrastructure](L16_IaC_Pipelines_And_GitOps_For_Infrastructure.md)

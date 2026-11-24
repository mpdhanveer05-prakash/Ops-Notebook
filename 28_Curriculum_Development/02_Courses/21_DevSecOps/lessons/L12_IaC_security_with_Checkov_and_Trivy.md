---
id: C21-L12
title: "IaC security with Checkov and Trivy"
course: C21
module: C21-M4
lesson_number: 12
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Infrastructure-as-code defines the attack surface before the first workload runs. A public S3 bucket, a security group with `0.0.0.0/0` inbound SSH, an IAM role with `*:*` actions — these misconfigurations are common and preventable at review time. This lesson scans Brewbase Terraform modules and Helm charts with Checkov and Trivy, writes two custom policies, fixes the high-severity findings, and adds both tools to CI.

## 2. Prerequisites

- C13-L15: Terraform security scanning basics
- C21-L11: Container image security in depth

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Scan Terraform, Kubernetes manifests, Helm charts and Dockerfiles with Checkov and Trivy
2. Write custom Checkov policies in YAML and Python for Brewbase-specific rules
3. Choose between scanning HCL source, rendered templates and plan JSON
4. Manage suppressions with justification and expiry in code review

## 4. Conceptual explanation

### IaC misconfiguration classes

| Class | Example | Tool that finds it |
|---|---|---|
| Public exposure | S3 bucket with `acl=public-read` | Checkov, Trivy |
| Missing encryption | RDS without `storage_encrypted=true` | Checkov |
| Wide IAM | Role with `Action: "*"` | Checkov |
| Missing logging | CloudTrail disabled, ALB access logs off | Checkov |
| Privileged container | `privileged: true` in pod spec | Trivy, Checkov (k8s) |
| Missing resource limits | No CPU/memory limits | Checkov (k8s) |
| Latest tag | `image: nginx:latest` | Checkov (k8s) |

### Checkov

Checkov scans Terraform HCL, Terraform plan JSON, Kubernetes YAML, Helm charts, Dockerfiles, CloudFormation, Bicep and more.

```bash
# Install
pip install checkov

# Scan Terraform HCL
checkov -d infra/terraform/

# Scan Terraform plan JSON (more accurate — sees computed values)
terraform plan -out=tfplan.binary
terraform show -json tfplan.binary > tfplan.json
checkov -f tfplan.json

# Scan Kubernetes manifests
checkov -d k8s/manifests/ --framework kubernetes

# Scan Helm charts (renders them first)
checkov -d charts/brewbase/ --framework helm

# Output in SARIF
checkov -d infra/ --output sarif --output-file checkov.sarif
```

**Note:** `tfsec` has been superseded by Trivy's `trivy config` command for Terraform scanning. Terrascan has been archived by Tenable. Checkov and Trivy are the two active open-source IaC scanners.

### Trivy config scanning

```bash
# Scan Terraform
trivy config infra/terraform/

# Scan Kubernetes manifests
trivy config k8s/manifests/

# Scan Helm (render first)
helm template brewbase charts/brewbase/ > rendered.yaml
trivy config rendered.yaml

# Output in SARIF
trivy config --format sarif --output trivy-config.sarif infra/
```

### Custom Checkov policies

**YAML policy (simple, declarative):**

```yaml
# policies/check_brewbase_required_tags.yml
metadata:
  name: "Brewbase required tags"
  id: CKV_CUSTOM_1
  category: "GENERAL_SECURITY"
definition:
  cond_type: "attribute"
  resource_types:
    - "aws_instance"
    - "aws_s3_bucket"
    - "aws_rds_instance"
  attribute: "tags.Environment"
  operator: "exists"
```

**Python policy (complex, imperative):**

```python
# policies/check_brewbase_encryption.py
from checkov.common.models.enums import CheckResult, CheckCategories
from checkov.terraform.checks.resource.base_resource_check import BaseResourceCheck

class BrewbaseRDSEncryption(BaseResourceCheck):
    def __init__(self):
        name = "Ensure Brewbase RDS instances are encrypted at rest"
        id = "CKV_BREWBASE_1"
        supported_resources = ["aws_db_instance", "aws_rds_cluster"]
        categories = [CheckCategories.ENCRYPTION]
        super().__init__(name=name, id=id, categories=categories, supported_resources=supported_resources)

    def scan_resource_conf(self, conf):
        storage_encrypted = conf.get("storage_encrypted")
        if storage_encrypted and storage_encrypted[0] is True:
            return CheckResult.PASSED
        return CheckResult.FAILED

scanner = BrewbaseRDSEncryption()
```

### Scanning HCL vs plan JSON vs rendered templates

| Scan target | Pros | Cons |
|---|---|---|
| **Terraform HCL** | Fast; no cloud access; works in pre-commit | Cannot see computed values; `for_each` and `count` may be inaccurate |
| **Terraform plan JSON** | Sees computed values; most accurate for IaC | Requires `terraform init` and cloud provider auth |
| **Rendered Helm/Kustomize** | Scans what actually deploys | Must re-render after values changes; some values not known until deploy |

**Best practice:** scan HCL in pre-commit (fast feedback), scan plan JSON in CI (accurate), scan rendered templates before deploy.

### Suppressions

```hcl
# Terraform inline suppression with reason
resource "aws_s3_bucket" "audit_logs" {
  bucket = "brewbase-audit-logs"

  #checkov:skip=CKV_AWS_19: "Audit bucket uses SSE-S3; KMS CMK cost not approved for this bucket"
  #checkov:skip=CKV_AWS_144: "Cross-region replication not required: audit logs are regional by policy"
}
```

**Note:** Unlike exceptions in vulnerability management, Checkov suppressions do not have an expiry date in the tool itself. Teams should add an expiry comment manually and audit suppressions in code review.

## 5. Architecture and working principles

```mermaid
graph TD
    HCL[Terraform HCL]
    PLAN[Terraform plan JSON]
    HELM[Helm chart YAML]
    MANIFESTS[k8s manifests]
    CHECKOV[Checkov\nbuilt-in + custom policies]
    TRIVY_CONFIG[trivy config\nbuilt-in rules]
    SARIF[SARIF report\nuploaded to code scanning]
    GATE{Gate: HIGH+}

    HCL --> CHECKOV
    PLAN --> CHECKOV
    HELM --> CHECKOV
    MANIFESTS --> CHECKOV
    HCL --> TRIVY_CONFIG
    MANIFESTS --> TRIVY_CONFIG
    CHECKOV --> SARIF
    TRIVY_CONFIG --> SARIF
    SARIF --> GATE

    style GATE fill:#fbbc04,color:#000
```

## 6. Real-world engineering examples

**The public S3 bucket nobody reviewed:** A team's Brewbase Terraform included an S3 bucket for storing export files. The developer copied from an example with `acl = "public-read"`. Checkov would have flagged `CKV_AWS_19` (S3 bucket public access). The bucket was not in the CI scan scope (Checkov scanned only `infra/terraform/`; the exports bucket was in `services/exports/terraform/`). Post-incident: Checkov scan scope changed to `--directory .` from repository root; a scan-scope audit was added to the security pipeline review.

**The Helm values file that bypassed the scan:** A team scanned their Helm chart with Trivy and it passed. The deployed configuration used a production `values.prod.yaml` that set `securityContext.privileged: true`. The base chart values set `privileged: false`. Trivy scanned the base values; production values were not scanned. Post-incident: a CI step renders the chart with each values file variant and scans each rendered output.

**The custom policy that found the untagged resource:** A team's cloud cost allocation required all resources to have an `Environment` tag. Standard Checkov checks only verify that tag keys commonly required by the provider exist. A custom YAML Checkov policy `CKV_CUSTOM_1` checked for the team's specific tag requirements. First run found 47 untagged resources across 12 Terraform modules.

## 7. Technical demonstration

```bash
# Install tools
pip install checkov
brew install aquasecurity/trivy/trivy

# --- Scan Terraform ---
echo "=== Checkov: Terraform HCL ==="
checkov -d infra/terraform/ \
  --output cli \
  --output sarif \
  --output-file checkov-terraform.sarif \
  --soft-fail

echo "=== Trivy: Terraform config ==="
trivy config infra/terraform/ \
  --format sarif \
  --output trivy-terraform.sarif

# --- Scan Kubernetes manifests ---
echo "=== Checkov: Kubernetes manifests ==="
checkov -d k8s/manifests/ \
  --framework kubernetes \
  --output sarif \
  --output-file checkov-k8s.sarif

# --- Scan Helm chart (render first) ---
echo "=== Rendering Helm chart ==="
helm template brewbase charts/brewbase/ \
  -f charts/brewbase/values.prod.yaml \
  > /tmp/rendered-brewbase.yaml

echo "=== Trivy: Rendered Helm templates ==="
trivy config /tmp/rendered-brewbase.yaml \
  --format sarif \
  --output trivy-helm.sarif

# --- Write custom policy ---
mkdir -p policies/

cat > policies/check_brewbase_required_tags.yml << 'EOF'
metadata:
  name: "Brewbase resources must have Environment tag"
  id: CKV_BREWBASE_TAGS_1
  category: "GENERAL_SECURITY"
definition:
  cond_type: "attribute"
  resource_types:
    - "aws_instance"
    - "aws_s3_bucket"
    - "aws_db_instance"
    - "aws_elasticache_cluster"
  attribute: "tags.Environment"
  operator: "exists"
EOF

cat > policies/check_brewbase_no_latest_image.py << 'EOF'
from checkov.common.models.enums import CheckResult, CheckCategories
from checkov.kubernetes.checks.resource.base_spec_check import BaseSpecCheck

class BrewbaseNoLatestImage(BaseSpecCheck):
    def __init__(self):
        name = "Brewbase: containers must not use the latest tag"
        id = "CKV_BREWBASE_K8S_1"
        supported_entities = ["Pod", "Deployment", "DaemonSet", "StatefulSet"]
        categories = [CheckCategories.SUPPLY_CHAIN]
        super().__init__(name=name, id=id, categories=categories, supported_entities=supported_entities)

    def scan_spec_conf(self, conf):
        containers = conf.get("spec", {}).get("containers", [])
        for container in containers:
            image = container.get("image", "")
            if ":latest" in image or ":" not in image:
                return CheckResult.FAILED
        return CheckResult.PASSED

scanner = BrewbaseNoLatestImage()
EOF

# Run with custom policies
checkov -d k8s/manifests/ \
  --external-checks-dir policies/ \
  --check CKV_BREWBASE_TAGS_1,CKV_BREWBASE_K8S_1

# --- Terraform plan JSON scan (more accurate) ---
# (Requires terraform init and provider credentials — example only)
# terraform plan -out=tfplan.binary
# terraform show -json tfplan.binary > tfplan.json
# checkov -f tfplan.json
```

## 8. Hands-on lab

See [labs/LAB12_iac_security/README.md](../labs/LAB12_iac_security/README.md).

**Goal:** Scan Brewbase Terraform modules (plan JSON from provided fixtures, no cloud account needed) and Helm chart; write two custom Checkov policies; fix the high-severity findings; add both tools to CI.

**Success criteria:**
- Both Checkov and Trivy run against Terraform and Kubernetes/Helm artefacts
- Two custom policies written, tested and passing
- High-severity findings fixed with before/after scan output
- Pipeline fails on a seeded public bucket misconfiguration and passes after fix

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Scanning only HCL, not plan JSON | computed values and `count`/`for_each` not evaluated | Scan plan JSON in CI for accurate results |
| Not rendering Helm with production values | Production misconfigurations missed | Render with each values file variant before scanning |
| Blanket `checkov:skip` without reason | Cannot audit which suppressions are justified | Require a comment explaining the business reason |
| Custom Python check not discovered | Check ID not in report | Ensure the file is in the `--external-checks-dir` path and class is instantiated |

## 10. Best practices

1. **Scan plan JSON in CI, HCL in pre-commit** — HCL scanning is fast but inaccurate for computed values; plan JSON is correct but slow.
2. **Render Helm with every values file variant** — base values are often overridden in production.
3. **Custom policies in the repository, not in a shared tool config** — policies as code means they are reviewed, tested and versioned.
4. **Every suppression must have a reason** — `#checkov:skip=CKV_BREWBASE_1: reason` enforced in code review.
5. **Run Checkov and Trivy** — different rule sets; Checkov's Python policies are more flexible; Trivy's rules are updated with its database.

## 11. Knowledge check

1. Scanning Terraform plan JSON is preferred over scanning HCL because:
   a) Plan JSON is a smaller file, so scans are faster
   b) Plan JSON contains computed values and resolved `count`/`for_each` expressions that the HCL source does not show
   c) Checkov cannot read HCL directly; it requires JSON input
   d) HCL scanning misses security group rules but plan JSON includes them

2. A `checkov:skip` comment in Terraform without an explanation:
   a) Causes Checkov to report an error about the missing reason
   b) Silently suppresses the finding — a code reviewer cannot determine why the skip is justified
   c) Is automatically rejected by Checkov's CI integration
   d) Has no effect; suppressions require a separate config file

3. Trivy `config` mode (as opposed to `vuln` mode) scans for:
   a) CVEs in installed OS packages
   b) Infrastructure-as-code misconfigurations in Terraform, Kubernetes manifests, Dockerfiles and similar files
   c) Secrets and credentials embedded in the code
   d) License compliance of imported packages

4. The `tfsec` tool used in older Terraform security scanning:
   a) Was deprecated and its checks were merged into Trivy's config scanning capability
   b) Was renamed to Checkov and continues development
   c) Was acquired by Snyk and is now Snyk Infrastructure as Code
   d) Remains the primary open-source Terraform scanner alongside Checkov

**Answers:** 1-b, 2-b, 3-b, 4-a

## 12. Practical assignment

1. Write a Checkov YAML policy that checks all Kubernetes Deployments in Brewbase have both `resources.requests` and `resources.limits` set for every container. Test it against a compliant and a non-compliant manifest.
2. Research the KICS (Keeping Infrastructure as Code Secure) tool by Checkmarx. How does its rule engine compare to Checkov? For which infrastructure types does it provide unique coverage not in Checkov or Trivy?
3. Design a CI pipeline stage that (a) scans Terraform HCL at pre-commit time for fast feedback, (b) scans Terraform plan JSON in the CI pipeline for accurate results, and (c) renders the Helm chart with both `values.yaml` and `values.prod.yaml` and scans each. Write the commands for each step.

## 13. Lesson summary

IaC security scanning catches misconfigurations before deployment. Checkov covers Terraform, Kubernetes, Helm, Dockerfiles and CloudFormation with both YAML and Python custom policies. Trivy's config mode provides a second engine. `tfsec` has been superseded by Trivy; Terrascan has been archived. Scan HCL in pre-commit for speed; scan plan JSON in CI for accuracy; render Helm with all values variants before scanning. Write custom policies for organisation-specific rules. Every suppression must have a business justification in the code comment.

## 14. Further learning

- [Checkov documentation](https://www.checkov.io/1.Welcome/What%20is%20Checkov.html) — custom policies and frameworks
- [Trivy config scanning](https://aquasecurity.github.io/trivy/latest/docs/scanner/misconfiguration/) — IaC misconfiguration rules
- [KICS](https://kics.io/) — alternative open-source IaC scanner
- [Checkov policy library](https://github.com/bridgecrewio/checkov/tree/main/checkov) — built-in checks reference

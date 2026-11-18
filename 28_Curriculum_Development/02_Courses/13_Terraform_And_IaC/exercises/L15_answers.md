# C13-L15 Static scanning and an introduction to policy as code: knowledge check answers

1. Static scanning tools analyse Terraform code and plan JSON without running infrastructure. They look for misconfigurations (such as an S3 bucket with public access enabled, an open security group rule, or an unencrypted volume) using rule libraries. Dynamic scanning tools probe running infrastructure or deployed applications. For Terraform, the relevant tools are static (Trivy, Checkov, tfsec, KICS) and policy-as-code tools (Conftest/OPA, Sentinel).

2. `terraform show -json plan.bin > plan.json` serialises the saved plan to JSON. Trivy and Checkov can scan both the source HCL (`trivy config .`) and the plan JSON (`trivy config plan.json`). Scanning the plan JSON is more accurate because it includes resource values after variable substitution and data source resolution — a misconfiguration hidden behind a variable is visible in the plan output.

3. An inline suppression with a reason is safer than a blanket skip because it is scoped to a specific finding, in a specific resource, with an explanation reviewers can audit. A blanket skip (`--skip-check CKV_AWS_18`) silences the rule everywhere in the repository, including future resources that may genuinely need it. Inline:
   ```hcl
   # checkov:skip=CKV_AWS_18:Logging enabled via org-wide CloudTrail; local bucket logging is redundant
   resource "aws_s3_bucket" "artifacts" { ... }
   ```

4. Rego is the policy language used by Open Policy Agent (OPA) and Conftest. A `deny` rule evaluates the input document (the plan JSON) and produces a set of denial messages. If the set is non-empty, Conftest exits non-zero. Example rule that rejects a resource without a `cost-centre` tag:
   ```rego
   deny[msg] {
     r := input.resource_changes[_]
     r.type == "aws_instance"
     not r.change.after.tags["cost-centre"]
     msg := sprintf("aws_instance.%s is missing the cost-centre tag", [r.address])
   }
   ```

5. Infracost reads the plan JSON and estimates the monthly cost of the change, broken down by resource and by line item. `infracost diff` shows the cost impact of a plan relative to the current state. It is useful for FinOps gates: a pipeline can fail or flag a PR when the estimated cost increase exceeds a threshold. Accuracy depends on Infracost's price database and the completeness of the plan JSON; usage-based costs (data transfer, requests) are estimated with defaults.

6. Checkov scans multiple frameworks (Terraform HCL, plan JSON, CloudFormation, Kubernetes manifests, Dockerfile, ARM templates). Its findings map to CIS Benchmarks, NIST, and cloud provider security best practices. Trivy (which absorbed tfsec) covers both IaC misconfigurations and vulnerability scanning for container images and OS packages. KICS is an open-source multi-framework scanner that covers many file formats; use it as an alternative or complement, not as the primary if you already have Trivy and Checkov.

7. Sentinel (HashiCorp) and OPA in HCP Terraform enforce policies on remote plans server-side, before an apply can run. They are managed by the platform team and cannot be bypassed by the engineer running the plan. Conftest runs locally or in CI and is easier to get started with; Sentinel and OPA in HCP Terraform are better for mandatory organisational controls at scale.

8. **b.** `--soft-fail` makes Checkov exit 0 (success) even when findings are present. Use it in a first-pass scan where you want to collect findings without breaking CI immediately. Remove `--soft-fail` once findings have been triaged and either fixed or suppressed with justifications.

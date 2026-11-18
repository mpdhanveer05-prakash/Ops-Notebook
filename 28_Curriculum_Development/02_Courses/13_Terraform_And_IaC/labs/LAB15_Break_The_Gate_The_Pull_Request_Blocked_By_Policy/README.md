# C13-LAB15 Break the gate: the pull request blocked by policy

> Lesson: [C13-L15 Static scanning and an introduction to policy as code](../../lessons/L15_Static_Scanning_And_An_Introduction_To_Policy_As_Code.md) · Tier: `local` · Cost: free · About 20 minutes · Status: draft, not yet run end to end

## Objective

A pull request to the Brewbase cloud configuration fails CI with Trivy, Checkov and Conftest findings: a public S3 bucket, an open SSH rule, an unencrypted volume, a missing cost-centre tag, and a blanket skip hiding a real issue. Fix the real issues, justify one acceptable suppression with a reason, and add a Rego policy for required tags. All three tools must pass on the final plan JSON.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native). Terraform 1.17.2 or OpenTofu 1.13.9. Trivy 0.76.2, Checkov 3.4.5, Conftest 0.71.1. No cloud account needed: the AWS provider is configured with skip flags and dummy credentials; only `terraform plan` is run. No cost.

## Prerequisites

Sections 1 to 7 of C13-L15 and a clean plan from LAB14 (or any Terraform configuration you are comfortable editing).

## Tools and versions

```
terraform version  # or: tofu version
trivy --version
checkov --version
conftest --version
```

Pinned versions used in CI: Terraform 1.17.2, OpenTofu 1.13.9, Trivy 0.76.2, Checkov 3.4.5, Conftest 0.71.1.

## What you will fix

```
files/
  baseline/main.tf    starting configuration with five seeded issues
  policy/tags.rego    skeleton Rego policy (you complete it)
  policy/tags_test.rego   test for your policy
```

## Steps

1. Set up and generate the initial plan JSON.
   ```bash
   bash setup.sh
   cd ~/c13-lab15
   terraform init
   terraform plan -out=plan.bin
   terraform show -json plan.bin > plan.json
   ```
2. Run all three tools against the plan JSON and record the findings.
   ```bash
   trivy config plan.json
   checkov -f plan.json --framework=terraform_plan --compact
   conftest test plan.json --policy policy/
   ```
3. Fix each real issue in `main.tf`. For the acceptable suppression, add an inline `# checkov:skip=...` comment with a one-line reason.
4. Complete `policy/tags.rego` to enforce a `cost-centre` tag on every AWS resource that is being created or updated.
5. Write at least one test for your policy in `policy/tags_test.rego` and run `opa test policy/`.
6. Re-generate the plan JSON and verify all three tools exit 0.
   ```bash
   terraform plan -out=plan.bin && terraform show -json plan.bin > plan.json
   trivy config plan.json --exit-code 1
   checkov -f plan.json --framework=terraform_plan --compact
   conftest test plan.json --policy policy/
   ```

## Validation

```bash
bash check.sh
```

It runs all three tools against the final plan JSON and checks for the targeted suppression comment in `main.tf`. Output is `PASS ...` or `FAIL ...` lines. To run the whole sequence unattended: `bash setup.sh && bash solution.sh && bash check.sh && bash cleanup.sh`.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `checkov` not found | Not installed | `pip install checkov==3.4.5` |
| `conftest` not found | Not installed | Download binary from conftest.dev releases |
| `conftest` exits non-zero on a valid policy | Syntax error in Rego | Run `opa check policy/` to validate Rego syntax |
| Checkov reports no findings on plan JSON | Wrong `--framework` | Use `--framework=terraform_plan` for plan JSON files |
| Trivy shows no findings | No misconfigurations in the fixed config | Expected — you fixed them |

## Cleanup

```bash
bash cleanup.sh
```

Removes the working directory and any generated files. No real cloud resources are created.

## Stretch goals

- Add Infracost: `infracost diff --path=plan.json` and record the estimated cost of the resources.
- Add a second Rego policy that rejects any `aws_s3_bucket` without versioning enabled.
- Run Checkov with a baseline file: generate the baseline from the initial scan, fix one finding, and verify only the unfixed findings appear in the diff.

# C13-L15 Static scanning and an introduction to policy as code: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: generating the plan JSON</summary>

Checkov and Conftest need the plan in JSON form:
```bash
terraform plan -out=plan.bin -var-file=baseline.tfvars
terraform show -json plan.bin > plan.json
```
Run `trivy config plan.json`, `checkov -f plan.json --framework=terraform_plan`, and `conftest test plan.json --policy policy/` against the same file.
</details>

<details>
<summary>Hint 2: identifying and suppressing an acceptable finding</summary>

After the initial scan, categorise each finding: is it a real risk, a false positive, or an organisational exception? For an acceptable exception (such as "logging handled by org-wide CloudTrail"), add an inline skip with a reason on the resource in `main.tf`. The comment format for Checkov is `# checkov:skip=CKV_ID:reason` on the line before the resource block.
</details>

<details>
<summary>Hint 3: writing a Conftest Rego policy</summary>

Conftest evaluates `deny` rules against `input` (the plan JSON). Start with the `resource_changes` array:
```rego
package main

deny[msg] {
  r := input.resource_changes[_]
  r.type == "aws_instance"
  not r.change.after.tags["cost-centre"]
  msg := sprintf("%s is missing the cost-centre tag", [r.address])
}
```
Save it as `policy/tags.rego` and run `conftest test plan.json --policy policy/`. Write tests for your policy in `policy/tags_test.rego`.
</details>

<details>
<summary>Hint 4: running all three tools in one command</summary>

A simple CI-ready script:
```bash
set -e
terraform show -json plan.bin > plan.json
trivy config plan.json --exit-code 1
checkov -f plan.json --framework=terraform_plan --compact
conftest test plan.json --policy policy/
echo "All gates passed"
```
`set -e` stops on the first failure. Add `--severity HIGH,CRITICAL` to Trivy to gate only on serious findings initially.
</details>

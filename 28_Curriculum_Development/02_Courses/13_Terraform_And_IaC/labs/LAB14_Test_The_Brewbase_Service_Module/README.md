# C13-LAB14 Test the Brewbase service module

> Lesson: [C13-L14 Testing infrastructure code](../../lessons/L14_Testing_Infrastructure_Code.md) · Tier: `local-containers` · Cost: free · About 15 minutes · Status: plan-mode tests run on Windows (Git Bash); apply-mode tests not run end to end

## Objective

Add TFLint, plan-mode tests with a mock provider (naming, labels, validation failures) and one apply-mode test against Docker to the LAB09 module, and run them with both `terraform test` and `tofu test`. Success: all tests pass, and a deliberately introduced naming bug is caught by a failing test.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine. Terraform 1.17.2 or OpenTofu 1.13.9, TFLint 0.66.0. `kreuzwerker/docker ~> 4.0` provider. No cloud account, no cost.

## Prerequisites

Sections 1 to 7 of C13-L14. The LAB09 module (or the reference module from `files/module/`). Familiarity with `for_each`, `variable` validation blocks and `lifecycle`.

## Tools and versions

```
terraform version  # or: tofu version
tflint --version
docker version
```

Pinned versions used: Terraform 1.17.2, OpenTofu 1.13.9, TFLint 0.66.0.

## What you will start with

```
files/
  module/           the brewbase-service module from LAB09
    main.tf, variables.tf, outputs.tf, versions.tf, .tflint.hcl
  solution/
    tests/plan.tftest.hcl      reference plan-mode tests
    integration/apply.tftest.hcl  reference apply-mode test
```

## What you will build

```
~/c13-lab14/
  module/            (copy of files/module/ as your starting point)
    tests/
      plan.tftest.hcl      plan-mode tests: naming, labels, validation failures
    integration/
      apply.tftest.hcl     apply-mode test: container exists and port is correct
    .tflint.hcl            TFLint configuration
```

## Steps

1. Set up and run TFLint.
   ```bash
   bash setup.sh
   cd ~/c13-lab14/module
   tflint --init
   tflint
   ```
2. Create `tests/plan.tftest.hcl` with a `mock_provider "docker" {}` block and at least three `run` blocks: one valid plan, one that expects a validation failure on `name`, and one that expects a validation failure on `image`.
3. Run the plan-mode tests.
   ```bash
   terraform test          # or: tofu test
   ```
4. Create `integration/apply.tftest.hcl` with `command = apply` and an assertion on the container's port mapping.
5. Run the apply-mode test (requires Docker).
   ```bash
   terraform test -filter=integration/apply.tftest.hcl
   ```
6. Introduce a deliberate naming bug (remove or weaken the `name` validation) and verify at least one test fails.
   ```bash
   # Break validation
   terraform test   # should report FAIL
   # Restore
   git checkout variables.tf
   terraform test   # should report PASS
   ```

## Validation

```bash
bash check.sh
```

It runs `tflint`, `terraform test` (plan-mode), the mutation check, and the apply-mode test (skipped if Docker is unavailable). Output is `PASS ...` or `FAIL ...` lines.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `terraform test: command not found` | Old Terraform version | Upgrade to 1.6+ or use OpenTofu 1.6+ |
| `Error: mock provider not found` | Mock provider name mismatch | The mock name must match the `source` in `required_providers` |
| `expect_failures` test does not fail | Validation was removed | Restore `variables.tf` with the validation block |
| Apply-mode test fails with Docker error | Docker not running | Start Docker or skip with `-filter=tests/` |

## Cleanup

```bash
bash cleanup.sh
```

Destroys any Docker resources created by the apply-mode test and removes the working directory.

## Stretch goals

- Add a test that verifies the `labels` output includes the `app` label with the correct value.
- Add a `check` block to `main.tf` that asserts the container's status is `running` after apply.
- Integrate `tflint` and `terraform test` into a simple shell script that acts as a local CI gate.

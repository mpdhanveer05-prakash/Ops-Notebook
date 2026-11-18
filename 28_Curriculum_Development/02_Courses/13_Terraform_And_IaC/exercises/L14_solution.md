# C13-L14 Testing infrastructure code: reference solution and marking notes

The reference code is in `labs/LAB14_Test_The_Brewbase_Service_Module/`; `solution.sh` applies it. This solution covers the broader practical assignment.

## Test file layout

```
modules/brewbase-service/
  tests/
    plan.tftest.hcl      plan-mode tests with mock provider (naming, labels, validation)
  integration/
    apply.tftest.hcl     apply-mode test against real Docker
  .tflint.hcl            TFLint configuration
```

## plan.tftest.hcl (excerpt)

```hcl
mock_provider "docker" {}

run "valid_name_plans_cleanly" {
  command = plan
  variables {
    name    = "orders-api"
    image   = "brewbase/orders-api:1.2.3"
    network = "brewbase-net"
  }
  assert {
    condition     = docker_container.this.name == "orders-api"
    error_message = "Container name must match input."
  }
}

run "rejects_uppercase_name" {
  command = plan
  variables {
    name    = "Orders-API"
    image   = "brewbase/orders-api:1.2.3"
    network = "brewbase-net"
  }
  expect_failures = [var.name]
}

run "rejects_latest_image" {
  command = plan
  variables {
    name    = "orders-api"
    image   = "brewbase/orders-api:latest"
    network = "brewbase-net"
  }
  expect_failures = [var.image]
}
```

## Mutation test

Introduce a deliberate naming bug (remove the `name` validation) and verify at least one test fails:
```bash
# Break the validation
sed -i 's/can(regex.*//;/error_message.*name/d' variables.tf
terraform test   # should report a failure
# Restore
git checkout variables.tf
terraform test   # should pass
```

## Marking notes

| Criterion | Evidence |
|---|---|
| TFLint passes | `tflint --chdir=.` returns no errors |
| Plan tests pass with both tools | `terraform test` and `tofu test` both exit 0 |
| Validation failure tests use `expect_failures` | `expect_failures = [var.name]` and `[var.image]` present |
| Mock provider used | `mock_provider "docker" {}` block present |
| Apply test present | `integration/apply.tftest.hcl` with `command = apply` |
| Mutation caught | Removing naming validation causes test failure |

Common errors: forgetting to run `terraform init` in the module directory before `terraform test`; writing assertions that reference provider-computed attributes not returned by the mock; running apply tests without Docker available.

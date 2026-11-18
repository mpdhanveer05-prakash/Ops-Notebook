---
id: C13-L14
course: C13
module: C13-M5
title: Testing infrastructure code
level: advanced
type: hands-on
estimated_minutes: 135
prerequisites: [C13-L09, C13-L12]
environment: local-containers
cost: "Free. Docker Engine and the Docker provider; no cloud accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Terraform 1.11+ or OpenTofu 1.9+", "TFLint 0.55+", "provider kreuzwerker/docker ~> 4.0"]
diagrams: []
labs: [C13-LAB14]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Testing infrastructure code

## 1. Lesson introduction

A Terraform configuration that passes `plan` can still create insecure resources, violate naming conventions, or fail to satisfy a contract that the module promises in its README. Infrastructure code without tests is production code you are afraid to change. The good news is that Terraform 1.6+ (and OpenTofu 1.6+) ship a built-in test framework that can test modules with mock providers — without touching real infrastructure — and with real providers in integration mode.

This lesson teaches the full IaC test pyramid: from formatting and validation at the bottom, through TFLint linting, plan-mode unit tests with mocks, and apply-mode integration tests at the top. It shows you how to write `.tftest.hcl` files, use `mock_provider` and `override_resource` to isolate tests, test variable validation and preconditions, and understand where Terratest-style Go tests add value.

**The problem this lesson solves:** the Brewbase service module in C13-LAB09 has no tests. A well-meaning change removes the mandatory `environment` label from containers, breaking the monitoring pipeline. This lesson teaches you to write a test that would have caught that.

## 2. Prerequisites

- [C13-L09](L09_Designing_Reusable_Modules.md): modules, variable validation, preconditions, postconditions.
- [C13-L12](L12_Kubernetes_And_Application_Infrastructure_With_Terraform.md): understanding provider configuration (needed for mock providers).

**Self-check:**

1. What does `terraform validate` check? (HCL syntax and type correctness; it does not call providers.)
2. What is a `precondition` in a Terraform resource? (An assertion evaluated before apply that blocks the apply if false.)
3. What does a module output? (Named values exported for use by the calling configuration.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Build a test strategy from formatting and validation through linting, plan-mode unit tests and integration tests.
2. Write `.tftest.hcl` files with `run` blocks, assertions, variables and expected failures.
3. Use `mock_provider` and `override_resource` to test modules without real infrastructure.
4. Explain where Terratest-style Go tests add value and what their cost is.

## 4. Conceptual explanation

### 4.1 The IaC test pyramid

```
         /\
        /  \
       / E2E\       End-to-end: deploy real infra, run app-level tests
      /------\
     /  Apply  \    Integration: `command = apply` with a real provider (e.g. Docker)
    /  (real)   \
   /------------\
  / Plan (mocks) \  Unit: `command = plan` with mock_provider; assertions on plan values
 /  .tftest.hcl  \
/----------------\
     TFLint         Linting: rule violations, deprecated usage, provider-specific rules
/----------------\
  fmt / validate    Formatting + syntax (cheapest, fastest)
```

Each level catches different problems. Run the cheapest levels first; fail fast. Apply-mode tests create and destroy real resources; they are slower and must clean up after themselves.

### 4.2 TFLint

TFLint is an open-source linter that checks for problems `validate` misses:

- Deprecated resource arguments
- Variables declared but unused
- Module calls with wrong argument types
- Provider-specific rules (e.g., AWS instance types that do not exist)

```bash
tflint --init
tflint --format compact
```

TFLint reads `.tflint.hcl` for configuration:

```hcl
# .tflint.hcl
plugin "docker" {
  enabled = true
  version = "0.3.0"
  source  = "github.com/terraform-linters/tflint-ruleset-docker"
}

rule "terraform_required_version" { enabled = true }
rule "terraform_naming_convention" { enabled = true }
```

### 4.3 `.tftest.hcl` files

A test file (placed in the module directory or a `tests/` subdirectory) contains `run` blocks:

```hcl
# tests/naming.tftest.hcl

variables {
  name        = "test-orders"
  image       = "nginx:1.27-alpine"
  environment = "dev"
}

run "container_name_has_environment_prefix" {
  command = plan

  assert {
    condition     = docker_container.this.name == "dev-test-orders"
    error_message = "Container name must be prefixed with environment"
  }
}
```

Key attributes:
- `command = plan` (default) or `command = apply`
- `assert` blocks with a `condition` (any Terraform expression) and `error_message`
- `variables` block overrides module inputs for the test
- `expect_failures` lists validation rules expected to fail (tests that your validation works)
- `module` block sets `source` to test a different module than the one in the current directory

### 4.4 Mock providers and overrides

`mock_provider` replaces a real provider with a fake that returns synthesized values:

```hcl
# tests/mock.tftest.hcl
mock_provider "docker" {
  mock_resource "docker_container" {
    defaults = {
      id = "mock-container-id"
    }
  }
}

run "labels_include_required_keys" {
  command = plan

  assert {
    condition     = contains(keys(docker_container.this.labels), "environment")
    error_message = "Container must have an 'environment' label"
  }
}
```

`override_resource` replaces a specific resource instance with mock values, useful when you need a real provider but want to avoid one expensive resource:

```hcl
override_resource {
  target = docker_image.base
  values = { image_id = "sha256:abc123" }
}
```

### 4.5 Testing variable validation and preconditions

```hcl
# variables.tf in module
variable "environment" {
  type = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging, or prod"
  }
}
```

```hcl
# tests/validation.tftest.hcl
run "rejects_invalid_environment" {
  command = plan
  variables {
    name        = "test-svc"
    image       = "nginx:alpine"
    environment = "sandbox"   # invalid value
  }
  expect_failures = [var.environment]
}
```

### 4.6 Terratest (Go)

Terratest is a Go testing library from Gruntwork that:
- Calls `terraform apply` from Go test code
- Runs assertions against live infrastructure (HTTP requests, SSH sessions, Kubernetes API calls)
- Cleans up with `defer terraform.Destroy()`

**Use Terratest when:** built-in `terraform test` cannot express the assertion (e.g., assert the HTTP endpoint returns 200, assert a database accepts connections).

**Cost:** Go knowledge required; each test run applies and destroys real infrastructure; slow (minutes to hours for cloud resources).

### Key terms

| Term | Meaning |
|---|---|
| `.tftest.hcl` | Built-in Terraform/OpenTofu test file format |
| `run` block | A test case within a `.tftest.hcl` file |
| `mock_provider` | Replaces a real provider with a fake for plan-mode testing |
| `override_resource` | Replaces a specific resource instance with mock values |
| `expect_failures` | List of validation/precondition blocks expected to fail in a test |
| TFLint | Open-source linter for Terraform configurations |
| Terratest | Go library for infrastructure integration tests |
| `check` block | Continuous assertion evaluated after every apply; not a test file |

## 5. Architecture and working principles

```mermaid
flowchart LR
    subgraph CI["CI pipeline"]
        FMT["terraform fmt -check\ntofu fmt -check"]
        VAL["terraform validate\ntofu validate"]
        LINT["tflint --format compact"]
        PLAN["terraform test (plan mode)\nmock_provider, assert"]
        APPLY["terraform test (apply mode)\nreal Docker provider"]
        E2E["smoke tests\n(curl, docker exec)"]
    end

    FMT --> VAL --> LINT --> PLAN --> APPLY --> E2E

    FMT -.->|"fails: formatting"| X1["❌ PR blocked"]
    LINT -.->|"fails: rule violation"| X2["❌ PR blocked"]
    PLAN -.->|"fails: assertion"| X3["❌ PR blocked"]
    APPLY -.->|"fails: resource error"| X4["❌ PR blocked"]
```

## 6. Real-world engineering examples

**Platform team:** a reusable ECS service module has 12 `.tftest.hcl` files. Plan-mode tests use mock providers to verify naming, IAM policy structure, and log group naming in under 30 seconds. One apply-mode test against a real AWS account runs weekly in a dedicated sandbox.

**Startup:** a Docker-based module has three TFLint rules and two plan-mode tests. The team discovered a missing environment label on a container during a code review — after adding a test, the same mistake is caught in CI within 10 seconds.

**Financial services:** custom TFLint rules enforce that all S3 buckets have versioning enabled and all resources have a `cost-centre` tag. The rules run on every pull request and block merge until passing.

## 7. Technical demonstration

### 7.1 Run TFLint on the Brewbase service module

```bash
cd modules/brewbase-service
tflint --init
tflint --format compact
```

Expected output (with a naming violation):
```
modules/brewbase-service/main.tf:14:1: Warning - Missing version constraint for provider "kreuzwerker/docker" (terraform_required_providers)
modules/brewbase-service/variables.tf:3:1: Error - variable "nme" is not used (terraform_unused_variable)
2 issue(s) found.
```

### 7.2 Write and run a plan-mode test with a mock provider

```hcl
# modules/brewbase-service/tests/naming.tftest.hcl
mock_provider "docker" {}

variables {
  name        = "orders"
  image       = "node:22-alpine"
  environment = "dev"
  network     = "brewbase-net"
}

run "name_includes_environment" {
  command = plan

  assert {
    condition     = startswith(docker_container.this.name, "dev-")
    error_message = "Container name must start with the environment prefix"
  }
}

run "environment_label_present" {
  command = plan

  assert {
    condition     = lookup(docker_container.this.labels, "environment", "") == "dev"
    error_message = "Container must carry an environment label"
  }
}
```

```bash
terraform test
# or
tofu test
```

Expected output:
```
tests/naming.tftest.hcl... in progress
  run "name_includes_environment"... pass
  run "environment_label_present"... pass
tests/naming.tftest.hcl... tearing down
tests/naming.tftest.hcl... pass
Success! 2 passed, 0 failed.
```

### 7.3 Test that validation rejects bad input

```hcl
# tests/validation.tftest.hcl
mock_provider "docker" {}

run "rejects_empty_name" {
  command = plan
  variables {
    name        = ""
    image       = "nginx:alpine"
    environment = "dev"
    network     = "net"
  }
  expect_failures = [var.name]
}
```

### 7.4 Apply-mode test against Docker

```hcl
# tests/integration.tftest.hcl
# No mock_provider — uses the real Docker provider

variables {
  name        = "test-orders-integration"
  image       = "nginx:1.27-alpine"
  environment = "test"
  network     = "brewbase-test-net"
}

run "container_runs" {
  command = apply

  assert {
    condition     = docker_container.this.running == true
    error_message = "Container must be running after apply"
  }
}
```

```bash
# Apply-mode tests create real Docker resources
terraform test -filter=tests/integration.tftest.hcl
# Terraform creates the container, asserts it is running, then destroys it
```

## 8. Hands-on lab

**Lab C13-LAB14:** "Test the Brewbase service module"

Add TFLint, plan-mode tests with a mock provider (naming, label validation, expected failures) and one apply-mode test against Docker to the LAB09 module, and run them with both `terraform test` and `tofu test`.

Follow the instructions in [labs/LAB14_Test_Brewbase_Service_Module/README.md](../labs/LAB14_Test_Brewbase_Service_Module/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Error: mock_provider is not supported` | Using Terraform < 1.7 or OpenTofu < 1.7 | Upgrade to Terraform 1.7+ or OpenTofu 1.7+ |
| `Error: Variables may not be used here` in assert condition | Referencing a `var.` directly in an assert; use resource attributes instead | Reference `resource_type.name.attribute` in assert conditions |
| Test passes but resource was not created | Plan-mode test with `command = plan`; plan never applies | Use `command = apply` for integration tests that need real resources |
| `expect_failures` test does not fail | The validation condition is not triggered by the test inputs | Verify the invalid input actually violates the validation condition |
| Apply-mode test leaves orphaned resources | Test interrupted before teardown | Run `terraform test` again; it will clean up on the next run; or manually run `terraform destroy` with the test variables |
| TFLint `plugin not found` | Plugin not installed | Run `tflint --init` |
| `tofu test` and `terraform test` produce different results | Version-specific features used (e.g., OpenTofu-only `override_module`) | Check the version compatibility matrix; use the intersection of features |

## 10. Best practices

1. **Run fmt, validate and TFLint on every pull request.** These are fast and catch the most common errors.
2. **Write plan-mode tests with mock providers for all module assertions.** They run in seconds and do not require cloud access.
3. **Keep one apply-mode integration test per module.** It is slower but catches provider behaviour that mocks miss.
4. **Test your validation rules.** For every `validation` block, write an `expect_failures` test with an invalid input.
5. **Place tests in a `tests/` subdirectory.** Terraform ignores subdirectories by default during plan/apply; tests do not pollute the root.
6. **Clean up apply-mode tests deterministically.** The test framework handles cleanup if the test completes normally; if interrupted, document the cleanup command.
7. **Use `check` blocks for continuous postcondition assertions.** Unlike `precondition`, a `check` block runs after every apply and reports warnings without blocking.

## 11. Knowledge check

1. What is the main advantage of plan-mode tests with `mock_provider` over apply-mode tests?
   - a) They test more infrastructure properties
   - b) They run without creating real resources, so they are fast and free ✓
   - c) They are supported by all versions of Terraform
   - d) They are easier to write

2. Which file format does the built-in Terraform test framework use?
   - a) `.go`
   - b) `.tftest.hcl` ✓
   - c) `.tfvars`
   - d) `.hcl.test`

3. What does `expect_failures = [var.environment]` assert?
   - a) The `environment` variable must be set
   - b) The plan must fail with an error on the `environment` variable's validation block ✓
   - c) The `environment` variable will be ignored
   - d) The apply must fail

4. Which block replaces a real provider with a fake one for testing?
   - a) `override_provider`
   - b) `fake_provider`
   - c) `mock_provider` ✓
   - d) `test_provider`

5. What is the main cost of Terratest-style Go integration tests compared to built-in `terraform test`?
   - a) Terratest does not support assertions
   - b) Terratest requires Go knowledge and always applies real infrastructure ✓
   - c) Terratest is slower to write
   - d) Terratest cannot test modules

6. Where should `.tftest.hcl` files be placed to avoid affecting normal `plan` and `apply` runs?
   - a) In the root directory alongside `main.tf`
   - b) In a `tests/` subdirectory ✓
   - c) In a separate repository
   - d) In the `.terraform` directory

7. What does TFLint catch that `terraform validate` does not?
   - a) HCL syntax errors
   - b) Type mismatches
   - c) Provider-specific rule violations, unused variables, and deprecated arguments ✓
   - d) State file corruption

8. A `check` block differs from a `precondition` block in that:
   - a) `check` blocks run before the apply; `precondition` blocks run after
   - b) `check` blocks report warnings after apply without blocking; `precondition` blocks block the apply ✓
   - c) `check` blocks are only available in OpenTofu
   - d) `check` blocks can only reference data sources

## 12. Practical assignment

1. Take the Brewbase service module from LAB09 and add a `.tflint.hcl` configuration that enables the Docker plugin and the `terraform_naming_convention` rule.
2. Write two plan-mode tests with `mock_provider`: one that asserts the container name follows the convention `{environment}-{name}`, and one that asserts the `environment` label is set.
3. Write one `expect_failures` test that verifies the `environment` variable rejects the value `"sandbox"`.
4. Write one apply-mode integration test that creates a real Docker container and asserts it is running.
5. Run all tests with `terraform test` and ensure they pass.

## 13. Lesson summary

The IaC test pyramid starts with `fmt` and `validate`, adds TFLint for linting, then `.tftest.hcl` files for plan-mode unit tests (using `mock_provider` to avoid real infrastructure) and apply-mode integration tests. The built-in test framework supports `assert` blocks, `expect_failures` for validation testing, and `override_resource` for partial mocking. Terratest-style Go tests add value for end-to-end assertions but require Go knowledge and cloud access. `check` blocks provide continuous postcondition assertions after every apply, complementing the test suite.

## 14. Further learning

- Terraform documentation: [Tests](https://developer.hashicorp.com/terraform/language/tests)
- OpenTofu documentation: [Testing](https://opentofu.org/docs/language/tests/)
- TFLint: [https://github.com/terraform-linters/tflint](https://github.com/terraform-linters/tflint)
- Terratest: [https://terratest.gruntwork.io/](https://terratest.gruntwork.io/)
- Next lesson: [L15 - Static scanning and an introduction to policy as code](L15_Static_Scanning_And_An_Introduction_To_Policy_As_Code.md)

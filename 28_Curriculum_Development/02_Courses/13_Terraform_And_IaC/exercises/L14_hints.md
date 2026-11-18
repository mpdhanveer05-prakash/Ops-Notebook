# C13-L14 Testing infrastructure code: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: writing the first plan-mode test</summary>

Create `tests/plan.tftest.hcl`. A minimal test file:
```hcl
run "valid_inputs_plan_cleanly" {
  command = plan
  variables {
    name    = "test-svc"
    image   = "nginx:1.27"
    network = "test-net"
  }
  assert {
    condition     = docker_container.this.name == "test-svc"
    error_message = "Container name should match input."
  }
}
```
Run with `terraform test` from the module directory (not the root). The test framework initialises the module in a temporary directory.
</details>

<details>
<summary>Hint 2: using a mock provider</summary>

Add a `mock_provider "docker"` block at the top of the test file or in a separate `.tftest.hcl` file. The mock provider returns generated values for computed attributes, so the test does not need Docker running:
```hcl
mock_provider "docker" {}

run "naming_check" {
  command = plan
  ...
}
```
The mock provider intercepts all provider calls; no real Docker connection is made.
</details>

<details>
<summary>Hint 3: testing validation failures with expect_failures</summary>

To verify that the `name` validation rejects uppercase letters:
```hcl
run "rejects_uppercase_name" {
  command = plan
  variables {
    name  = "My-Service"
    image = "nginx:1.27"
  }
  expect_failures = [var.name]
}
```
The test passes only if the validation error fires. If the name is accepted, the test fails.
</details>

<details>
<summary>Hint 4: writing the apply-mode integration test</summary>

An apply test actually creates resources. Use it sparingly and always clean up:
```hcl
run "apply_and_check_port" {
  command = apply
  variables { ... }
  assert {
    condition     = docker_container.this.ports[0].external == 8080
    error_message = "Port should be 8080."
  }
}
```
The test framework destroys resources after the test file completes. Ensure Docker is running when you execute this test.
</details>

# C13-L14 Testing infrastructure code: knowledge check answers

1. The IaC test pyramid, from cheapest to most expensive: (1) `terraform fmt` and `validate` — catch syntax and type errors instantly; (2) TFLint — static analysis for provider-specific rules and best practices; (3) plan-mode tests (`command = plan`) — assert on the plan without touching real infrastructure, using mock providers; (4) apply-mode tests (`command = apply`) — apply real resources and assert on outputs, then destroy; (5) end-to-end / integration tests (Terratest-style Go tests) — full application-level assertions after apply. Each layer catches different classes of error and costs proportionally more.

2. ```hcl
   run "rejects_latest_image" {
     command = plan
     variables {
       image = "nginx:latest"
     }
     expect_failures = [var.image]
   }
   ```
   `expect_failures` lists the check or variable whose validation is expected to fail. The test passes only if that failure occurs; if the plan succeeds, the test fails.

3. `mock_provider` lets tests run `plan` without real API credentials. It returns mock values for computed attributes (such as container IDs or IP addresses) so assertions can reference them. `override_resource` replaces a specific resource's behaviour with static values, useful when one resource has side effects (such as a random password generator) that would change on every plan run.

4. TFLint goes beyond `terraform validate` by checking provider-specific rules. For example, it can detect that an AWS instance type does not exist, that a required tag is missing, or that a deprecated argument is used. It reads provider rule sets (plug-ins) and can enforce organisation-wide naming conventions. `validate` only checks HCL syntax, type correctness, and reference validity.

5. A `check` block asserts that a condition is true after every apply and during `plan -refresh-only`. It differs from a `postcondition` in that it does not block apply on failure — it records a warning or error in the state but lets the apply continue. This makes it suitable for continuous assertions (such as "the health check endpoint returns 200") that should be monitored without blocking infrastructure changes.

6. `terraform test` uses the HCL test framework built into Terraform and OpenTofu and runs `.tftest.hcl` files. Terratest is a Go testing framework that calls Terraform via CLI and makes HTTP or CLI assertions after apply. `terraform test` is simpler and built-in; Terratest is more powerful for end-to-end assertions but requires Go skills and much longer run times. Use `terraform test` for unit and integration tests on modules; consider Terratest when you need to verify running application behaviour.

7. Add `override_data` to replace the data source with a mock value:
   ```hcl
   override_data {
     target = data.docker_registry_image.worker
     values = { sha256_digest = "sha256:abc123" }
   }
   ```
   Or use `mock_provider` to intercept all data source calls from the provider. The test then runs without network access.

8. **b.** The `variables` block inside a `run` block sets variable values for that run only, overriding the module defaults and any external `.tfvars` files. This lets you test different input combinations without separate variable files.

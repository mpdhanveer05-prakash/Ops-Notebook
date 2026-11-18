# C13-L09 Designing reusable modules: knowledge check answers

1. **b.** Provider blocks belong in the root module. A reusable module declares `required_providers` in its `versions.tf` to state minimum version constraints, but it must not configure the provider — that is the caller's responsibility. Putting a `provider` block inside a reusable module breaks `for_each` on `module` blocks and makes clean removal harder.

2. **c.** A Git URL with `?ref=` pins the module to a specific tag, branch or commit hash. Registry modules pin with the `version` argument and version constraint syntax. Local paths are unversioned.

3. **Minor (1.3.0).** An optional input with a safe default (`null`) is a backward-compatible addition: existing callers work unchanged. A consumer's plan after upgrading should show no changes because the default preserves the previous behaviour.

4. Renaming `network` to `network_name` removes the old argument name, so every caller breaks with `Unsupported argument`. The module author should have released this as `2.0.0` (a major version — breaking change). If released as `1.3.0`, callers who pin with `~> 1.0` would pick it up automatically and break.

5. Signs a module has become too complicated: more than ten required inputs; a boolean `enable_X` for every sub-feature instead of separate optional blocks; internal `module` calls three levels deep. Fix: split into smaller single-responsibility modules, make parameters truly optional, or flatten the nesting.

6. ```hcl
   module "svc" {
     for_each = var.services
     source   = "./modules/service"
     name     = each.key
     network  = docker_network.net.name
   }
   ```
   The address of the container inside the `db` instance is `module.svc["db"].docker_container.this`.

7. A `provider` block inside a reusable module prevents the caller from using `for_each` on the `module` block (Terraform/OpenTofu forbids a `provider` block in a module that is called with `for_each`). It also makes the module harder to test and harder to remove. Instead, the module declares `required_providers` with minimum version constraints and optionally uses `configuration_aliases` to accept multiple provider configurations passed by the caller.

8. **b.** OpenTofu supports OCI (container registry) module sources; Terraform does not. This is one of the feature divergences between the two tools.

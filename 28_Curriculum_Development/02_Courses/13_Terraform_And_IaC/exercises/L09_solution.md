# C13-L09 Designing reusable modules: reference solution and marking notes

The reference code for the lab is in `labs/LAB09_A_Brewbase_Service_Module/`; `solution.sh` applies it. This solution covers the broader practical assignment, which extends the lab scenario.

## Module interface (brewbase-http-service)

`variables.tf` — required:
```hcl
variable "name"    { type = string; description = "Container name (lowercase alphanumeric and hyphens)." }
variable "image"   { type = string; description = "Docker image. Must include a pinned tag, not ':latest'." }
variable "network" { type = string; description = "Docker network to attach the container to." }
```

Optional:
```hcl
variable "env"         { type = map(string); default = {}; description = "Environment variables." }
variable "port"        { type = number; default = null; description = "Host port to publish. null = no published port." }
variable "labels"      { type = map(string); default = {}; description = "Extra Docker labels." }
variable "health_path" { type = string; default = "/"; description = "HTTP path for the health check." }
variable "memory_mb"   { type = number; default = null; description = "Memory limit in MiB. null = no limit." }
```

Validations:
```hcl
validation {
  condition     = can(regex("^[a-z0-9-]+$", var.name))
  error_message = "name must be lowercase alphanumeric and hyphens only."
}
validation {
  condition     = !endswith(var.image, ":latest")
  error_message = "Pin the image tag: ':latest' is not reproducible."
}
```

## SemVer release history

| Tag | Change | Type |
|---|---|---|
| `v1.0.0` | Initial release with all required inputs and `port`, `env`, `labels` | — |
| `v1.1.0` | Add optional `health_path` (default `/`) and `memory_mb` (default `null`) | Minor — backward-compatible |
| `v2.0.0` | Rename `network` to `network_name` | Major — breaks every caller |

## CHANGELOG entry for v2.0.0

```
## v2.0.0 (breaking)

### Breaking changes

- `network` input renamed to `network_name` to match the Docker provider attribute name.
  Callers must update every `module` block: change `network = ...` to `network_name = ...`.
```

## Expected plan after v1.1.0 upgrade

```
No changes. Your infrastructure matches the configuration.
```

The new inputs default to `null`, which means "not set", preserving the existing container definition.

## Marking notes

| Criterion | Evidence |
|---|---|
| Module has no `provider` block | `grep -r "^provider" modules/` returns nothing |
| Validations catch bad name and `:latest` | Plan with bad input shows the author's error message |
| `v1.1.0` upgrade is no-change | Plan output shows `No changes` |
| `v2.0.0` CHANGELOG explains rename | CHANGELOG present with upgrade instructions |
| Module pinned by `?ref=` in root | `source` URL contains `?ref=v1.0.0` |
| Docs list all inputs | README or generated output has type, default, description per input |

Common errors: forgetting `terraform init -upgrade` before planning a newer tag; using a branch ref instead of a tag (mutable and not reproducible); putting a `provider` block in the module to avoid configuring it in the root.

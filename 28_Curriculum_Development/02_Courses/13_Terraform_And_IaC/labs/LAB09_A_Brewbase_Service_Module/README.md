# C13-LAB09 A Brewbase service module

> Lesson: [C13-L09 Designing reusable modules](../../lessons/L09_Designing_Reusable_Modules.md) · Tier: `local-containers` · Cost: free · About 90 to 120 minutes · Status: draft, not yet run end to end

## Objective

Extract a **service module** (container, network attachment, labels, optional health check) from the LAB04 stack, use it for four Brewbase services, version it with a Git tag, consume `v1.0.0` from Git, then release `v1.1.0` with a new optional input. Success: upgrading the root to `v1.1.0` plans **no changes** for the existing services.

## Environment and cost

Ubuntu 24.04 with Docker Engine, `git`, `jq` and Terraform 1.16.x or OpenTofu 1.12.x. Free. The module "registry" is a local Git repository addressed as `git::file:///...?ref=v1.0.0`, so no hosting account is needed. Host ports 8091 and 8092 must be free. Images: `postgres:17-alpine`, `valkey/valkey:8-alpine`, `nginx:1.27-alpine`.

## Prerequisites

C13-L04, C13-L08, C09-L10 (tags) and sections 1 to 8 of C13-L09.

## Tools and versions

Terraform 1.16.7 or OpenTofu 1.12.12, `kreuzwerker/docker ~> 4.0` in the root and `>= 4.0` in the module, git. `TOOL=tofu` selects OpenTofu.

## What you will build

```text
~/c13-lab09/
  module-repo/   a Git repository: main.tf variables.tf outputs.tf versions.tf README.md CHANGELOG.md
  root/          main.tf calling module "svc" with for_each over four services
```

## Steps

1. `bash setup.sh` creates an empty `module-repo/` Git repository and the root configuration. Read `root/main.tf`: it already calls the module for `db`, `cache`, `orders` and `web`.
2. Design the module in `module-repo/` (the interface first). Inputs: `name` (validated), `image` (no `:latest`), `network`, `env` (list, default empty), `port` (number, default null), `labels` (map, default empty), `health_test` (list, default null). Resources: an image, a container with a network attachment, `dynamic` blocks for ports, labels and the health check; the module adds a `managed-by` label. Outputs: `container_name`, `container_id`. Add `versions.tf` with the provider requirement as a **minimum** (`>= 4.0`), a `README.md` and a `CHANGELOG.md`.
3. Commit and tag: `git add -A && git commit -m "v1.0.0" && git tag v1.0.0` (set `user.name` and `user.email` if git asks).
4. Consume it: `cd ~/c13-lab09/root && terraform init && terraform apply`. Look at `.terraform/modules/modules.json` to see how the source and ref were recorded. `terraform plan` is clean; `terraform state list` shows `module.svc["db"].docker_container.this` and so on.
5. Release `v1.1.0`: add an optional input `memory_mb` (number, default `null`, validated to be at least 16 when set) that sets the container `memory`, and a new output `image_id`. Update `CHANGELOG.md`, commit, tag `v1.1.0`.
6. Upgrade: change `?ref=v1.0.0` to `?ref=v1.1.0` in `root/main.tf`, run `terraform init -upgrade`, and `terraform plan`. Expected: `No changes.` because the default keeps behaviour.
7. Optional: set `memory_mb = 128` for one service and read the plan: an update or a replacement? (See the plan's `forces replacement` markers.)

## Validation

```bash
bash check.sh
```

Checks the tags, README, CHANGELOG, validation and variable descriptions in the module, that the root pins a tag and consumes `v1.1.0`, that four module instances exist in state and four containers run, and that the plan is clean after the upgrade. `bash solution.sh` performs steps 3 to 6 with the reference module. Output is `PASS ...` / `FAIL ...`; non-zero exit on failure.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Error: Failed to download module` | Wrong `git::file://` path or the tag does not exist | Check `git -C module-repo tag` and the absolute path |
| `Module source has changed` | You edited `?ref=` without re-initialising | `terraform init -upgrade` |
| Plan wants to replace containers after the upgrade | A default changed in the new version | Fix the module default; a minor release must not change behaviour |
| `Unsupported argument` for `memory` | Provider too old | Check the provider version in the lock file |
| `fatal: unable to auto-detect email address` | git identity not set | `git config user.name ...` and `user.email` in the repository |

## Cleanup

```bash
bash cleanup.sh
```

Destroys the stack and deletes `~/c13-lab09` (including the module repository). Verify `docker ps -a --filter name=c13-lab09-` is empty.

## Stretch goals

- Run `terraform-docs markdown table .` in the module to generate the input and output tables (install it first; see lesson 7.7).
- Add a `moved` block inside the module for a rename and release it as `v1.2.0`; explain why a consumer needs nothing else.
- Break compatibility on purpose (make a new input required) and release it as `v2.0.0`; explain how semantic versioning signals the change.

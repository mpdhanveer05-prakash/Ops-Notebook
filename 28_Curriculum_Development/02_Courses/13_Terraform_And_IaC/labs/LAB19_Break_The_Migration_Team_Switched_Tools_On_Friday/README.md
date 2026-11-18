# C13-LAB19 Break the migration: the team switched tools on Friday

> Lesson: [C13-L19 Choosing and migrating - Terraform, OpenTofu and the rest](../../lessons/L19_Choosing_And_Migrating_Terraform_OpenTofu_And_The_Rest.md) · Tier: `local-containers` · Cost: free · About 30 minutes · Status: draft, not yet run end to end

## Objective

A repository half-migrated to OpenTofu has three seeded faults: state encryption enabled with the key missing in CI, a Terraform-only feature in one module, and a lock file with mixed registry addresses. Restore a no-change plan on OpenTofu, document the migration runbook and write a tool recommendation. Validation: `tofu plan -detailed-exitcode` exits 0.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native). Terraform 1.9+ and OpenTofu 1.9+ installed side by side (tenv is recommended). Docker Engine. No cloud account, no cost.

## Prerequisites

Sections 1 to 7 of C13-L19 and a working understanding of Terraform state files and the lock file.

## Tools and versions

```
terraform version    # 1.9+
tofu version         # 1.9+
docker version
```

Install both with tenv: `tenv tf install 1.9.0 && tenv opentofu install 1.9.0`.

## What you will find

```
~/c13-lab19/
  main.tf                   Brewbase Docker configuration
  versions.tf               required_providers block
  .terraform.lock.hcl       FAULT 2: checksums from registry.terraform.io
  modules/
    brewbase-service/
      main.tf               FAULT 3: Terraform-only feature (ephemeral resource or write_only)
      variables.tf
      outputs.tf
  backend.tf                FAULT 1: encryption block referencing env var that is not set
  decisions.md              YOU WRITE: classification table + runbook + recommendation
```

## Steps

1. Set up the lab environment.
   ```bash
   bash setup.sh
   cd ~/c13-lab19
   ```
2. Try to initialise and plan with OpenTofu and observe the first error.
   ```bash
   tofu init
   tofu plan
   ```
3. Classify each fault (encryption, lock file, Terraform-only feature). Write the fault table in `decisions.md` before making any changes.
4. Fix fault 1: resolve the encryption key issue (export the key or remove the encryption block).
5. Fix fault 2: delete the stale lock file and re-run `tofu init` to regenerate it from the OpenTofu registry.
6. Fix fault 3: replace or remove the Terraform-only feature in the module (see hint 3 in `exercises/L19_hints.md`).
7. Run `tofu plan -detailed-exitcode` and verify exit code 0.
8. Write the migration runbook and tool recommendation in `decisions.md`.

## Validation

```bash
bash check.sh
```

It runs `tofu plan -detailed-exitcode` and verifies exit code 0, checks that the lock file contains `registry.opentofu.org` provider sources, and verifies `decisions.md` exists. Output is `PASS ...` or `FAIL ...` lines.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `No encryption key configured` | `TOFU_ENCRYPTION_KEY` not set | `export TOFU_ENCRYPTION_KEY=<lab-key>` (see setup.sh output) |
| `does not match any of the checksums` | Lock file from Terraform registry | Delete `.terraform.lock.hcl`, run `tofu init` |
| `An argument named "X" is not expected` | Terraform-only attribute in module | Remove or replace with OpenTofu-compatible equivalent |
| `tofu: command not found` | OpenTofu not installed | Install with tenv: `tenv opentofu install 1.9.0` |
| Plan exits 2 after all fixes | A resource was changed outside Terraform | Run `tofu plan` output to identify the drift; revert or adopt |

## Cleanup

```bash
bash cleanup.sh
```

Destroys the Docker containers and networks and removes the working directory.

## Stretch goals

- Try the migration in reverse: start with the OpenTofu-fixed configuration and migrate it back to Terraform. Record any additional steps required.
- Enable state encryption on a fresh configuration, verify it is unreadable, then disable it safely and verify the state is readable again.
- Write a CI check that fails if `.terraform.lock.hcl` contains `registry.terraform.io` entries in an OpenTofu project.

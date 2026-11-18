# C13-L19 Choosing and migrating - Terraform, OpenTofu and the rest: reference solution and marking notes

The reference code is in `labs/LAB19_Break_The_Migration_Team_Switched_Tools_On_Friday/`; `solution.sh` applies the fix. This solution covers the broader practical assignment.

## Faults in the broken migration

| Fault | Symptom | Fix |
|---|---|---|
| State encryption key missing in CI | `No encryption key` or unreadable state | Set `TOFU_ENCRYPTION_KEY` env var in runner; or remove encryption block |
| Lock file with Terraform registry checksums | `does not match any of the checksums` | Delete `.terraform.lock.hcl`, run `tofu init` |
| Terraform-only feature in one module | `Unsupported block type` or unknown attribute | Remove or rewrite the feature (check OpenTofu compatibility docs) |

## Migration runbook (abbreviated)

```bash
# 1. Backup state
terraform state pull > backup-$(date +%Y%m%d).tfstate

# 2. Align versions
export TF_VERSION=1.9.0   # last Terraform version before divergence
export TOFU_VERSION=1.9.0  # matching OpenTofu

# 3. Remove lock file and cache
rm -f .terraform.lock.hcl
rm -rf .terraform/

# 4. Init with OpenTofu
tofu init

# 5. Plan — must exit 0
tofu plan -detailed-exitcode
# Exit 0 = success. Exit 2 = changes (investigate). Exit 1 = error (fix).

# 6. If exit 0, migration is complete
tofu apply  # optional: apply any pending changes
```

## Rollback procedure

If `tofu plan` exits non-zero after `init`, restore the original state and switch back:
```bash
terraform state push backup-$(date +%Y%m%d).tfstate
terraform plan -detailed-exitcode   # verify Terraform still plans cleanly
```

## Tool recommendation (sample)

**Recommendation: OpenTofu** for teams with open-source compliance requirements or no HCP Terraform subscription.

**Primary reason:** MPL-2.0 licence removes the BSL ambiguity for organisations building internal platforms or tooling on top of IaC automation.

**Secondary reasons:**
- State encryption built-in (no third-party wrapper needed).
- Active community under the Linux Foundation; CNCF membership signals governance stability.
- Current compatibility with the Terraform provider ecosystem.

**Risks:**
- Registry divergence: some providers are only on `registry.terraform.io` and have no OpenTofu mirror.
- Feature divergence will grow; any new Terraform language feature (Stacks, newer HCL constructs) requires evaluation before adoption.

**Revisit when:** a critical provider is unavailable on the OpenTofu registry, or a Terraform language feature has no OpenTofu equivalent and the team needs it.

## Marking notes

| Criterion | Evidence |
|---|---|
| `plan -detailed-exitcode` exits 0 | Exit code confirmed in terminal output |
| Lock file regenerated from OpenTofu registry | `.terraform.lock.hcl` has `registry.opentofu.org` provider sources |
| Encryption handled | Either key present in env or encryption block removed |
| Runbook written | Step-by-step commands with expected exit codes |
| Tool recommendation present | Decision, primary reason, risks, criteria for review |

Common errors: running `plan` before `init` (uses stale providers); not backing up state before migration; forgetting that the encryption key must be in every environment that runs `tofu` commands, not only CI.

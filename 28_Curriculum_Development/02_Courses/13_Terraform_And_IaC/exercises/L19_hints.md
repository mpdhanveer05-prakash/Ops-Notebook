# C13-L19 Choosing and migrating - Terraform, OpenTofu and the rest: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: diagnosing the broken migration</summary>

Run `tofu init` on the half-migrated repository. Read the first error carefully — it will be one of: (a) state encryption key missing (`No encryption key configured`); (b) lock file checksum mismatch (`does not match any of the checksums`); (c) Terraform-only feature in a module (`Unsupported block type` or similar). Fix the first error, re-run `init`, and repeat until `init` succeeds, then `plan`.
</details>

<details>
<summary>Hint 2: fixing the lock file</summary>

The lock file contains provider checksums from the Terraform registry. Delete `.terraform.lock.hcl` and `.terraform/` and run `tofu init`. OpenTofu will regenerate the lock file from its own registry (`registry.opentofu.org`). If a provider is not mirrored there, you may need to use a `terraform_registry_override` or mirror the provider manually.
</details>

<details>
<summary>Hint 3: handling state encryption</summary>

If the state is encrypted (OpenTofu `encryption {}` block was enabled in CI), the key must be in `TOFU_ENCRYPTION_KEY` or the equivalent variable. For the lab, the key is in `lab.env` or the hints file. If you want to remove encryption: add `fallback {}` to the encryption block, run `tofu apply` to re-write state unencrypted, then remove the `encryption {}` block entirely and run `tofu init -reconfigure`.
</details>

<details>
<summary>Hint 4: writing the migration runbook</summary>

A runbook has: pre-migration checks (version pinning, state backup), step-by-step commands, expected output at each step, rollback procedure (re-run with Terraform if `plan` exits non-zero), and post-migration verification (`plan -detailed-exitcode` exits 0). Keep it short enough to follow under pressure.
</details>

<details>
<summary>Hint 5: writing the tool recommendation</summary>

Structure it as: decision (Terraform or OpenTofu), primary reason (licence, features, existing investment, team skills), secondary reasons (two or three bullet points), risks (one or two), and when to revisit. One page or less. Avoid "both are good" conclusions — commit to a recommendation with clear criteria.
</details>

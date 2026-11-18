---
id: C13-L19
course: C13
module: C13-M6
title: Choosing and migrating - Terraform, OpenTofu and the rest
level: advanced
type: mixed
estimated_minutes: 120
prerequisites: [C13-L17, C13-L18]
environment: local
cost: "Free. All tools used are open-source; no cloud accounts required."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Terraform 1.11+", "OpenTofu 1.9+", "jq"]
diagrams: []
labs: [C13-LAB19]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Choosing and migrating - Terraform, OpenTofu and the rest

## 1. Lesson introduction

In August 2023, HashiCorp re-licensed Terraform from MPL-2.0 to the Business Source Licence (BSL 1.1). The community forked it as **OpenTofu** under the Linux Foundation, continuing under the MPL-2.0 licence. By late 2024, Terraform 1.10 introduced HCP Terraform Stacks and state encryption; OpenTofu 1.8 added early variable evaluation and 1.9 added provider `for_each`. The two tools are still largely compatible but diverge on some features.

This lesson teaches you how to choose between Terraform and OpenTofu for a new project, how to migrate an existing configuration and its state between them, how to verify the migration produced a no-change plan, and how to diagnose failures caused by version-specific features, registry address changes, or encrypted state. It also gives you a decision matrix covering the full IaC landscape: Terraform, OpenTofu, Pulumi, CloudFormation/CDK, Bicep and Crossplane.

**The problem this lesson solves:** a team migrated their repository from Terraform to OpenTofu on a Friday afternoon. By Monday, CI is broken: state encryption is enabled with the key missing in CI, one module uses a Terraform-only feature, and the lock file has mixed registry addresses. This lesson teaches you to plan and execute the migration safely.

## 2. Prerequisites

- [C13-L17](L17_Pulumi_Infrastructure_In_A_General_Purpose_Language.md): Pulumi model (for the decision matrix).
- [C13-L18](L18_Cloud_Native_IaC_CloudFormation_CDK_And_Bicep.md): CloudFormation, CDK and Bicep (for the decision matrix).

**Self-check:**

1. What is the BSL 1.1 licence? (A source-available licence that restricts use in competing products; it is not an open-source licence.)
2. What does `terraform init -upgrade` do? (Re-downloads providers and modules, respecting version constraints, and updates the lock file.)
3. What is the `.terraform.lock.hcl` file? (A lock file recording the exact provider versions and checksums selected during `init`.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare Terraform and OpenTofu on licence, governance, features, registries, managed services and compatibility, and recommend one for a scenario.
2. Migrate a configuration and its state between Terraform and OpenTofu and verify a no-change plan.
3. Diagnose migration failures caused by version-specific features, registry addresses and encrypted state.
4. Produce a tool-selection recommendation covering team skills, cloud mix, compliance and cost.

## 4. Conceptual explanation

### 4.1 Terraform vs OpenTofu feature comparison

| Dimension | Terraform 1.11+ | OpenTofu 1.9+ |
|---|---|---|
| Licence | BSL 1.1 (not open-source) | MPL-2.0 (open-source) |
| Governance | HashiCorp (IBM) | Linux Foundation / OpenTofu TSC |
| State encryption | Native (1.10+) | Native (1.7+) |
| Provider `for_each` | Not yet (as of 1.11) | Yes (1.9+) |
| `-exclude` flag | Not yet | Yes (1.9+) |
| Early variable evaluation | Not yet (workspace-limited) | Yes (1.8+) |
| OCI registries | Not yet | Yes (1.8+) |
| HCP Terraform Stacks | Yes (1.10+) | No (uses alternative backends) |
| Registry | registry.terraform.io | registry.opentofu.org + registry.terraform.io |
| Managed service | HCP Terraform | Community: Spacelift, env0, Scalr, etc. |
| CLI compatibility | Base reference | Drop-in replacement for most configs |

### 4.2 Compatibility window and divergence risk

Terraform and OpenTofu started as a fork at Terraform 1.5.7. For configurations that use only stable, shared features, switching is typically a drop-in replacement: change the binary, run `init`, get a no-change plan.

**Divergence risk areas:**
- Terraform-only features: HCP Terraform Stacks, some newer language features
- OpenTofu-only features: `provider for_each`, state encryption, `-exclude`, early variable evaluation
- Registry addresses: `registry.terraform.io/hashicorp/aws` vs `registry.opentofu.org/hashicorp/aws`
- Lock file checksums: each tool generates different checksums for the same provider

### 4.3 Migration steps: Terraform → OpenTofu

```
1. Backup state
   terraform state pull > backup.tfstate

2. Align versions
   - Confirm the configuration uses no Terraform-only features
   - Update required_version to allow OpenTofu

3. Install OpenTofu
   snap install opentofu --classic   # or via package manager

4. Re-init with OpenTofu
   tofu init -upgrade

5. Run a plan
   tofu plan
   # Expect: no changes

6. Update CI
   - Replace 'terraform' with 'tofu' in CI scripts
   - Add OPENTOFU_VERSION to CI environment
```

### 4.4 State encryption (OpenTofu 1.7+)

OpenTofu supports native state encryption using a key management block:

```hcl
# backend.tf
terraform {
  encryption {
    key_provider "pbkdf2" "my_passphrase" {
      passphrase = var.state_encryption_passphrase
    }
    method "aes_gcm" "default_method" {
      keys = key_provider.pbkdf2.my_passphrase
    }
    state {
      method = method.aes_gcm.default_method
    }
  }
}
```

**Migration failure when enabling encryption:** if `TF_ENCRYPTION` or `var.state_encryption_passphrase` is missing in CI, the init will fail with:

```
Error: Missing required argument
  "passphrase" is required when using the pbkdf2 key provider
```

Always add the encryption key to CI secrets before enabling encryption. Never enable encryption and migrate in the same commit.

### 4.5 Registry addresses and the lock file

The `.terraform.lock.hcl` file records exact provider versions and their checksums. When switching between tools:

```hcl
# Old lock file (Terraform registry)
provider "registry.terraform.io/hashicorp/aws" {
  version = "5.80.0"
  hashes  = ["h1:...", ...]
}

# New lock file (OpenTofu registry — different checksums)
provider "registry.opentofu.org/hashicorp/aws" {
  version = "5.80.0"
  hashes  = ["h1:...", ...]
}
```

Delete the lock file and run `tofu init` to generate a new one with the correct registry addresses. The state file is unaffected; only the lock file and `.terraform/providers` directory change.

### 4.6 Decision matrix: full IaC landscape

| Tool | Best for | Avoid when |
|---|---|---|
| **Terraform** | Teams with existing investment; HCP Terraform users; compliance requiring commercial support | Compliance requires open-source licence; using OpenTofu-only features |
| **OpenTofu** | Open-source requirement; provider `for_each` needed; self-managed state encryption | HCP Terraform Stacks required; full HashiCorp support contract required |
| **Pulumi** | Teams fluent in Python/TypeScript/Go; complex logic; existing test infrastructure | Small teams with no general-purpose language skills; large existing HCL investment |
| **CloudFormation / CDK** | AWS-only; day-one AWS feature support; existing CDK investment | Multi-cloud; non-AWS infrastructure |
| **Bicep** | Azure-only; existing ARM investment; Microsoft support required | Multi-cloud; non-Azure infrastructure |
| **Crossplane** | Kubernetes-native infrastructure management; GitOps purists | Teams without deep Kubernetes knowledge; small teams |

### Key terms

| Term | Meaning |
|---|---|
| BSL 1.1 | Business Source Licence; restricts use in competing products; not open-source |
| OpenTofu | Open-source fork of Terraform 1.5.7, governed by the Linux Foundation |
| Lock file | `.terraform.lock.hcl`; records exact provider versions and checksums |
| State encryption | Encrypting the state file at rest (OpenTofu 1.7+; Terraform 1.10+) |
| Provider `for_each` | OpenTofu 1.9+ feature for creating multiple provider instances dynamically |
| `-exclude` | OpenTofu 1.9+ flag to exclude specific resources from a plan or apply |
| Compatibility window | The set of features shared between Terraform and OpenTofu |
| Crossplane | Kubernetes-based IaC framework managing cloud resources as Kubernetes CRDs |

## 5. Architecture and working principles

```mermaid
%% C13-D12
flowchart TD
    subgraph Decision["Choose your tool"]
        Q1{"Multi-cloud or\nsingle cloud?"}
        Q2{"Open-source\nlicence required?"}
        Q3{"Team language\nskills?"}
        Q4{"Cloud?"}

        TOFU["OpenTofu"]
        TF["Terraform"]
        PULUMI["Pulumi"]
        CFN["CloudFormation / CDK"]
        BICEP["Bicep"]
    end

    Q1 -->|Multi-cloud| Q2
    Q1 -->|Single cloud AWS| Q4
    Q1 -->|Single cloud Azure| BICEP

    Q2 -->|Yes| TOFU
    Q2 -->|No, commercial OK| Q3

    Q3 -->|Python / TS / Go| PULUMI
    Q3 -->|HCL is fine| TF

    Q4 -->|AWS, need day-one support| CFN
    Q4 -->|AWS, multi-service| Q3
```

## 6. Real-world engineering examples

**Open-source startup:** an open-source startup hosting a public SaaS product chose OpenTofu after the BSL relicensing. Their legal team determined BSL was incompatible with their commitment to open-source tooling. The migration from Terraform 1.5 took two hours: install, re-init, verify no-change plan.

**Enterprise with HCP Terraform:** a large enterprise with 200 Terraform workspaces in HCP Terraform stayed on Terraform. They depend on HCP Terraform Stacks, Sentinel policies, and audit logging. The commercial support contract is a compliance requirement.

**Friday migration disaster:** a team enabled OpenTofu state encryption, deleted the old lock file, and merged to `main` — all in one PR. CI failed immediately: the encryption passphrase was not in the GitHub Actions secret store. They had to restore from the state backup (which they had, fortunately) and re-do the migration in three separate PRs.

## 7. Technical demonstration

### 7.1 Check for Terraform-only features before migrating

```bash
# Search for HCP Terraform Stacks syntax (Terraform-only)
grep -r "component\b\|orchestrate\b\|deploy\b" --include="*.tf" .

# Search for OpenTofu-only features (if moving back to Terraform)
grep -r "for_each\s*=\s*{" --include="*.tf" . | grep -v "resource\|data\|module"
# provider for_each is OpenTofu-only
```

### 7.2 Migrate from Terraform to OpenTofu

```bash
# Step 1: backup state
terraform state pull > backup-$(date +%F).tfstate

# Step 2: install OpenTofu
snap install opentofu --classic
tofu version
# OpenTofu v1.9.x

# Step 3: delete the lock file (checksums differ between registries)
rm .terraform.lock.hcl

# Step 4: re-init
tofu init -upgrade

# Step 5: verify no-change plan
tofu plan
# Expected: No changes. Your infrastructure matches the configuration.

# Step 6: commit the new lock file
git add .terraform.lock.hcl
git commit -m "Migrate from Terraform to OpenTofu"
```

### 7.3 Diagnose a mixed-registry lock file

```bash
# Symptom: plan fails with provider checksum mismatch
grep "registry.terraform.io" .terraform.lock.hcl
# registry.terraform.io/hashicorp/aws (old, Terraform registry)

grep "registry.opentofu.org" .terraform.lock.hcl
# No results — lock file was not regenerated

# Fix: delete and regenerate
rm .terraform.lock.hcl
tofu init -upgrade
```

### 7.4 Diagnose encrypted state without a key

```bash
# Symptom: tofu init fails
# Error: Missing required argument: "passphrase" is required

# Check where the encryption passphrase is expected
grep -A5 "key_provider" backend.tf

# Fix: set the environment variable before running tofu
export TF_VAR_state_encryption_passphrase="$(vault kv get -field=passphrase secret/terraform/encryption)"
tofu init
tofu plan
```

### 7.5 Verify a no-change plan after migration

```bash
# A clean migration produces:
tofu plan
# No changes. Your infrastructure matches the configuration.

# If the plan shows changes, investigate:
tofu plan -out=post-migration.plan
tofu show -json post-migration.plan | jq '.resource_changes[] | select(.change.actions != ["no-op"])'
```

## 8. Hands-on lab

**Lab C13-LAB19:** "Break the migration: the team switched tools on Friday"

A repository is half-migrated to OpenTofu: state encryption is enabled with the key missing in CI, one module uses a Terraform-only feature, and the lock file has mixed registry addresses. You diagnose each failure, fix the migration, verify a no-change plan, and document the safe migration procedure.

Follow the instructions in [labs/LAB19_Break_The_Migration/README.md](../labs/LAB19_Break_The_Migration/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Error: Missing required argument: passphrase` after enabling encryption | Encryption key not set in the environment before `tofu init` | Set `TF_VAR_state_encryption_passphrase` or the equivalent env var before running `tofu` |
| `Error: checksum mismatch` on provider | Lock file still has checksums from the old registry | Delete `.terraform.lock.hcl` and run `tofu init -upgrade` |
| Plan shows unexpected resource changes after migration | A provider version difference between tools produced different defaults | Pin provider versions explicitly in `required_providers`; check the provider changelog |
| `Error: Unsupported argument: for_each` in a provider block | Trying to use OpenTofu-only `provider for_each` with Terraform | Either stay on Terraform (without that feature) or complete the migration to OpenTofu |
| CI still uses `terraform` binary after migration | CI script not updated | Search and replace `terraform` with `tofu` in all workflow files |
| State file is inaccessible after enabling encryption | Encrypted with a key that was then lost | Restore from the state backup taken before enabling encryption |
| `terraform state pull` returns an empty state | Backend credentials expired or backend config is wrong | Re-configure the backend and ensure credentials are valid |

## 10. Best practices

1. **Migrate in separate PRs.** Never combine a migration with encryption changes, feature additions or provider upgrades.
2. **Back up state before every migration step.** `terraform state pull > backup-$(date +%F).tfstate` takes seconds and saves hours.
3. **Verify a no-change plan after migration.** A no-change plan is the proof that the migration was successful.
4. **Never enable encryption without testing the key in CI first.** Set the CI secret, verify `tofu init` succeeds, then merge the encryption configuration.
5. **Delete the lock file when switching tools.** Checksums differ between Terraform and OpenTofu registries; a stale lock file causes init failures.
6. **Document the tool version in `required_version`.** Pin to a minimum version to prevent junior engineers from accidentally running the wrong tool.
7. **Keep a decision record.** When you choose a tool (or switch), write a short ADR (Architecture Decision Record) explaining why. Tool choices outlast the engineers who made them.

## 11. Knowledge check

1. What licence did HashiCorp apply to Terraform in August 2023?
   - a) MIT
   - b) Apache-2.0
   - c) BSL 1.1 ✓
   - d) GPL-3.0

2. What is the main governance difference between Terraform and OpenTofu?
   - a) OpenTofu is maintained by Google
   - b) Terraform is maintained by HashiCorp (IBM); OpenTofu is governed by the Linux Foundation ✓
   - c) They are governed by the same organisation
   - d) OpenTofu has no governance structure

3. Why must the lock file be deleted and regenerated when migrating from Terraform to OpenTofu?
   - a) The lock file is incompatible between Terraform versions
   - b) The registry addresses and checksums differ between the two tools ✓
   - c) The lock file contains binary data
   - d) OpenTofu does not support lock files

4. Which OpenTofu feature allows creating multiple provider instances dynamically?
   - a) `count` on the provider block
   - b) `for_each` on the provider block ✓
   - c) Multiple provider blocks with aliases
   - d) `dynamic` on the provider block

5. What does a no-change plan after migration prove?
   - a) The migration is complete and no manual cleanup is needed
   - b) The new tool reads the same state and produces the same desired configuration ✓
   - c) The provider versions are identical
   - d) The lock file is correct

6. If you need to migrate from Terraform to OpenTofu but one module uses a Terraform-only feature, what should you do first?
   - a) Enable the feature in OpenTofu
   - b) Rewrite the module to use a compatible alternative before migrating ✓
   - c) Delete the module from the state
   - d) Use both tools simultaneously

7. Which tool is best suited for a team that manages infrastructure across AWS, Azure and GCP?
   - a) CloudFormation
   - b) Bicep
   - c) Terraform or OpenTofu ✓
   - d) AWS CDK

8. A team enables OpenTofu state encryption but forgets to add the key to CI. What is the immediate consequence?
   - a) The state file is deleted
   - b) CI `tofu init` fails with a missing argument error ✓
   - c) The plan succeeds but apply fails
   - d) The state file becomes unreadable permanently

## 12. Practical assignment

1. Install both Terraform 1.11 and OpenTofu 1.9 side-by-side on your machine (use `tfenv` and `tofuenv` or install manually to different paths).
2. Create a simple Terraform configuration that provisions a Docker network. Apply it with Terraform. Verify the state is created.
3. Migrate to OpenTofu following the steps in Section 7.2: back up state, delete the lock file, re-init with OpenTofu, verify a no-change plan.
4. Enable OpenTofu state encryption on the local backend with a passphrase stored in an environment variable. Apply and verify the state file is now unreadable as plain text.
5. Write a one-page tool-selection recommendation for a hypothetical team: 5 engineers, AWS-only, compliance requires open-source tooling, one engineer knows TypeScript. Cover Terraform, OpenTofu, Pulumi, CloudFormation and CDK.

## 13. Lesson summary

Terraform and OpenTofu are largely compatible but diverge on licence (BSL vs MPL-2.0), governance (HashiCorp/IBM vs Linux Foundation), and features (HCP Terraform Stacks vs state encryption/provider `for_each`). Migrating between them is safe when planned carefully: back up state, check for tool-specific features, delete the lock file, re-init, and verify a no-change plan. The most common migration failures are a missing encryption key in CI, a stale lock file with mixed registry addresses, and undiscovered tool-specific features. The right tool depends on team skills, cloud mix, compliance requirements and cost — no single tool is best for every team.

## 14. Further learning

- OpenTofu: [https://opentofu.org/](https://opentofu.org/)
- OpenTofu migration guide: [https://opentofu.org/docs/intro/migration/](https://opentofu.org/docs/intro/migration/)
- Terraform BSL announcement: [https://www.hashicorp.com/blog/hashicorp-adopts-business-source-license](https://www.hashicorp.com/blog/hashicorp-adopts-business-source-license)
- OpenTofu feature differences: [https://opentofu.org/docs/intro/opentofu-vs-terraform/](https://opentofu.org/docs/intro/opentofu-vs-terraform/)
- Crossplane: [https://www.crossplane.io/](https://www.crossplane.io/)
- This is the final lesson in the C13 Terraform & IaC course. Proceed to [C14 - Ansible and Configuration Management](../../14_Ansible_And_Configuration_Management/).

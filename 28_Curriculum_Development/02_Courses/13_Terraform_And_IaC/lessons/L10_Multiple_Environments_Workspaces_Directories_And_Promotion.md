---
id: C13-L10
course: C13
module: C13-M3
title: Multiple environments - workspaces, directories and promotion
level: advanced
type: hands-on
estimated_minutes: 135
prerequisites: [C13-L06, C13-L07, C13-L09]
environment: local-containers
cost: "Free. kind, kubectl, Helm and the Docker provider; no cloud accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "kind 0.26+", "kubectl", "Helm 3.17+", "Terraform 1.11+ or OpenTofu 1.9+", "provider hashicorp/helm ~> 2.0", "provider hashicorp/kubernetes ~> 2.0"]
diagrams: []
labs: [C13-LAB10]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Multiple environments - workspaces, directories and promotion

## 1. Lesson introduction

Every team needs at least two environments: a place where mistakes are cheap and a place where they are not. The question is how to manage them without duplicating configuration, without sharing state, and without letting a "small" change slip through to production because someone forgot to swap workspaces.

Terraform and OpenTofu offer two native approaches: **workspaces** (a lightweight state-namespace switch) and **directory-per-environment** (separate root configurations that share modules). Neither is universally better; each fits a different risk and team-size profile. Above them sit orchestration layers such as **Terragrunt** and **HCP Terraform Stacks** that solve the remaining friction. This lesson compares all three, shows how to build dev, staging and prod on the same modules, and teaches how to promote a module version safely between environments.

**The problem this lesson solves:** teams that share a backend key between environments accidentally apply a change to prod when they meant dev. The wrong-workspace problem is real and common; this lesson teaches you to design it away.

## 2. Prerequisites

- [C13-L06](L06_Understanding_And_Managing_State.md): state files, backends, workspaces concept.
- [C13-L07](L07_Remote_State_Locking_And_Team_Workflows.md): remote backends, locking, partial configuration.
- [C13-L09](L09_Designing_Reusable_Modules.md): modules, versioning, calling with `module` blocks.

**Self-check:**

1. What command creates and immediately switches to a new workspace? (`terraform workspace new <name>`)
2. What is the purpose of a backend configuration key? (It identifies which state file to read and write.)
3. How do you pin a module to a Git tag? (Use `?ref=vX.Y.Z` on the source URL.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare CLI workspaces, directory-per-environment and orchestration layers (Terragrunt, HCP Terraform Stacks) for multi-environment layouts and choose the right fit.
2. Build dev, staging and prod environments from the same modules with separate state files and environment-specific variable values.
3. Promote a module version from dev to staging to prod through code review, keeping each environment on a known good pinned version.
4. Diagnose environment mix-ups such as a shared backend key, the wrong workspace selected, or credentials that grant access to the wrong account.

## 4. Conceptual explanation

### 4.1 CLI workspaces

A **workspace** is a named state namespace within a single backend configuration. By default every configuration is in the `default` workspace.

```bash
terraform workspace new dev
terraform workspace new staging
terraform workspace new prod
terraform workspace list   # dev, staging, prod, * default
terraform workspace select dev
```

Inside configuration, `terraform.workspace` returns the active name, so you can branch on it:

```hcl
locals {
  is_prod   = terraform.workspace == "prod"
  min_count = local.is_prod ? 3 : 1
}
```

**Limits of workspaces:**
- A single backend block means the same credentials reach every environment. Teams often need separate cloud accounts per environment.
- It is easy to run `apply` while the wrong workspace is selected; there is no structural guard.
- All environments share the same variable defaults; overriding per environment requires a `.tfvars` file or `-var` flags passed correctly every time.
- OpenTofu 1.9+ supports early variable evaluation that lets backend configuration reference variables — this helps but does not remove the workspace-credential coupling.

Workspaces work best for a single team managing a single cloud account where lightweight isolation of state is enough.

### 4.2 Directory-per-environment

A common pattern is to have one directory per environment, each with its own backend key and `.tfvars` file, all calling the same child modules:

```
infra/
  modules/
    brewbase-service/
  environments/
    dev/
      main.tf       # calls modules, sets dev defaults
      backend.tf    # key = "dev/brewbase.tfstate"
      dev.tfvars
    staging/
      main.tf
      backend.tf    # key = "staging/brewbase.tfstate"
      staging.tfvars
    prod/
      main.tf
      backend.tf    # key = "prod/brewbase.tfstate"
      prod.tfvars
```

Each directory gets its own `init` and its own state, so a plan in `prod/` cannot accidentally touch `dev/` state. Per-environment credentials are configured in the backend block or via environment variables set before you `cd` into the directory.

The downside is boilerplate: `main.tf` in each environment tends to look almost identical. This is the problem orchestration layers solve.

### 4.3 Orchestration layers

**Terragrunt** wraps Terraform/OpenTofu to generate backend configuration, inject common inputs and enforce a DRY layout. A `terragrunt.hcl` at the environment root sets the backend key once; child `terragrunt.hcl` files declare only the unique inputs. `terragrunt run-all plan` runs all configurations in dependency order.

**HCP Terraform Stacks** (Terraform 1.10+) is a first-class feature: a `.tfstack.hcl` file defines components and a `.tfdeploy.hcl` file defines deployment contexts (environments) with per-context inputs and credentials. Stacks run on HCP Terraform's managed service.

### 4.4 Promoting a module version

Each environment pins the module it uses to a specific version tag. Promotion means raising the pinned version in an environment after it has been validated in the one before:

```hcl
# environments/dev/main.tf
module "brewbase" {
  source  = "git::https://github.com/example/brewbase-module.git?ref=v1.3.0"
  # ... inputs
}

# environments/prod/main.tf
module "brewbase" {
  source  = "git::https://github.com/example/brewbase-module.git?ref=v1.2.1"
  # ... inputs
}
```

A pull request that bumps `staging` from `v1.2.1` to `v1.3.0` triggers a plan review before merge. When staging is healthy, a second PR bumps prod.

### Key terms

| Term | Meaning |
|---|---|
| Workspace | A named state namespace within a single backend configuration |
| Root module | The directory where you run `init`, `plan`, `apply` |
| Backend key | The path that uniquely identifies a state file within a backend |
| Promotion | The act of advancing a pinned module version from one environment to the next |
| `terraform.workspace` | Built-in string holding the active workspace name |
| `prevent_destroy` | Lifecycle argument that blocks `destroy` on a resource |
| Terragrunt | Open-source wrapper adding DRY backend config and ordered multi-module runs |
| HCP Terraform Stacks | First-class multi-environment layout feature in HCP Terraform |

## 5. Architecture and working principles

```mermaid
%% C13-D07
flowchart TD
    subgraph Repo["Git repository"]
        M["modules/brewbase-service\nv1.2.1 → v1.3.0"]
        ED["environments/dev\npins v1.3.0"]
        ES["environments/staging\npins v1.3.0"]
        EP["environments/prod\npins v1.2.1"]
    end

    subgraph Backends["Remote state backends"]
        SD["dev.tfstate\nbackend key: dev/"]
        SS["staging.tfstate\nbackend key: staging/"]
        SP["prod.tfstate\nbackend key: prod/"]
    end

    subgraph Clusters["Local kind clusters"]
        KD["kind cluster: dev"]
        KS["kind cluster: staging"]
        KP["kind cluster: prod"]
    end

    ED -->|state| SD
    ES -->|state| SS
    EP -->|state| SP

    ED -->|helm release| KD
    ES -->|helm release| KS
    EP -->|helm release| KP

    ED -->|calls| M
    ES -->|calls| M
    EP -->|calls| M

    M -->|PR: bump staging| ES
    ES -->|smoke tests pass| EP
```

The key safety principle: separate backend keys guarantee that an `apply` in `prod/` can never write to `dev/` state. Credentials passed to each root module or environment directory determine which cluster receives the Helm releases.

## 6. Real-world engineering examples

**E-commerce platform:** a retailer maintains three directory-per-environment roots, each pointing to a different AWS account. The pipeline sets `AWS_PROFILE` to the account-specific profile before running in each directory. A change to the ECS task definition module is applied to `dev` on merge, to `staging` on a tag, and to `prod` only after a manual approval gate.

**SaaS startup:** a small team uses workspaces (dev, prod) in a single AWS account. They accept the credential-sharing risk because separate accounts add complexity they cannot yet justify. They guard against the wrong workspace with a CI check that reads the workspace name from `terraform.tfstate` and fails if it does not match the branch name.

**Financial services firm:** Terragrunt manages 40+ microservice configurations across three environments. Each `terragrunt.hcl` file is under 20 lines; Terragrunt generates the backend block and injects the shared inputs. `terragrunt run-all plan --terragrunt-working-dir environments/prod` produces a plan for every configuration that would change.

## 7. Technical demonstration

### 7.1 Workspace approach (single cluster demo)

```bash
# Initialize and create workspaces
cd infra/workspace-demo
terraform init

terraform workspace new dev
terraform workspace new staging
terraform workspace new prod

# Apply dev
terraform workspace select dev
terraform apply -var-file=dev.tfvars -auto-approve

# Check the workspace expression
terraform console
> terraform.workspace
"dev"
> local.is_prod
false
```

Expected output on `workspace list`:
```
  default
* dev
  prod
  staging
```

### 7.2 Directory-per-environment with kind clusters

```bash
# Each environment directory has its own backend key
cd infra/environments/dev
terraform init                  # creates dev/brewbase.tfstate
terraform apply -var-file=dev.tfvars -auto-approve

cd ../staging
terraform init
terraform apply -var-file=staging.tfvars -auto-approve

# Verify clusters are independent
kubectl config get-contexts
# kind-dev, kind-staging, kind-prod
kubectl --context kind-dev get pods -n brewbase
kubectl --context kind-staging get pods -n brewbase
```

### 7.3 Promote a module version

```bash
# 1. Update environments/staging/main.tf
#    module "brewbase" { source = "...?ref=v1.3.0" }
# 2. Plan
cd infra/environments/staging
terraform init -upgrade          # fetches v1.3.0
terraform plan -var-file=staging.tfvars -out=staging.plan

# 3. Review plan output — only the upgraded module resources should change
# 4. Apply after code review
terraform apply staging.plan

# 5. Run smoke tests; if healthy, open PR to bump prod
```

### 7.4 Diagnosing a shared backend key

```bash
# Symptom: dev apply modified prod state
terraform state list            # shows prod resources in dev state
grep "key" backend.tf           # key = "brewbase.tfstate" (missing environment prefix!)
# Fix:
# dev:  key = "dev/brewbase.tfstate"
# prod: key = "prod/brewbase.tfstate"
terraform init -reconfigure     # re-registers the corrected key
```

## 8. Hands-on lab

**Lab C13-LAB10:** "Break the environments: the dev change that hit prod"

Three directory-per-environment roots (dev, staging, prod) each create a kind cluster and deploy Brewbase with the Helm provider. A seeded bug shares the same backend key across two environments, and the pipeline script does not select the correct workspace before applying.

Follow the instructions in [labs/LAB10_Break_The_Environments/README.md](../labs/LAB10_Break_The_Environments/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `apply` in dev destroys prod resources | Two environments share the same backend key | Give each environment a unique key prefix (`dev/`, `staging/`, `prod/`) |
| `Error: workspace already exists` | Running `workspace new` twice | Use `workspace select <name>` if the workspace already exists |
| Wrong cluster receives the Helm release | kubeconfig context not set before `apply` | Export `KUBECONFIG` or set `config_path` explicitly in the Helm provider |
| Plan shows no changes but resources are missing in the cluster | Different workspace is selected than the one that owns the state | Run `terraform workspace list` and select the correct workspace |
| `terraform init -upgrade` downloads old module | Module cache is stale | Delete `.terraform/modules` and run `init -upgrade` again |
| `prevent_destroy` blocks intentional teardown | Lifecycle rule is in a shared module | Override with `lifecycle { prevent_destroy = false }` in the calling config |
| OpenTofu early variable evaluation errors | Backend config references a variable not yet evaluated | Ensure variable is in a `variables.tf` without a `default` and pass it with `-var` or `TF_VAR_` |

## 10. Best practices

1. **Never share a backend key across environments.** Each environment must have a unique key, ideally with an environment-name prefix.
2. **Use separate credentials per environment.** Even within a single cloud account, prefer separate IAM roles or service accounts so a misconfiguration in dev cannot act on prod.
3. **Pin module versions per environment.** Prod should always be on a version that has passed dev and staging.
4. **Add `prevent_destroy = true` on critical resources in prod.** This creates a mandatory code-review barrier before destruction.
5. **Name all resources with the environment.** A naming convention like `brewbase-prod-orders-api` makes it immediately visible if a resource ends up in the wrong environment.
6. **Use workspaces only for lightweight isolation.** For multi-account or high-compliance environments, use directory-per-environment or an orchestration layer.
7. **Automate the promotion PR.** A script or workflow that opens a pull request to bump a module version reduces manual error.

## 11. Knowledge check

1. What is the main advantage of directory-per-environment over CLI workspaces?
   - a) It is faster to apply
   - b) Each environment can use separate credentials and backend configurations ✓
   - c) It requires less configuration
   - d) It is the only approach supported by OpenTofu

2. What does `terraform.workspace` return in the `default` workspace?
   - a) `null`
   - b) `""`
   - c) `"default"` ✓
   - d) An error

3. You run `terraform apply -var-file=prod.tfvars` from the `prod/` directory but nothing deploys to the prod cluster. What is the most likely cause?
   - a) The prod.tfvars file has a syntax error
   - b) The kubeconfig context is set to the dev cluster ✓
   - c) The module version is too old
   - d) The backend key is missing

4. Which Terraform lifecycle argument prevents a resource from being destroyed?
   - a) `ignore_changes`
   - b) `create_before_destroy`
   - c) `prevent_destroy` ✓
   - d) `replace_triggered_by`

5. In a directory-per-environment layout, what is the purpose of running `terraform init` in each environment directory separately?
   - a) To download provider plugins only once
   - b) To configure each directory with its own backend and download the pinned module versions ✓
   - c) To create the kind clusters
   - d) To validate variable values

6. You notice that after a module version bump in `staging`, prod still runs the old version. The team says they applied the bump everywhere. What do you check?
   - a) The module source URL in prod's `main.tf` ✓
   - b) The workspace name
   - c) The backend key
   - d) The provider version

7. What problem does Terragrunt solve that plain directory-per-environment does not?
   - a) State locking
   - b) Remote backends
   - c) DRY backend configuration and ordered multi-module runs ✓
   - d) Provider version pinning

8. HCP Terraform Stacks uses which file to define deployment contexts (environments)?
   - a) `.tfvars`
   - b) `.tfstack.hcl`
   - c) `.tfdeploy.hcl` ✓
   - d) `backend.tf`

## 12. Practical assignment

1. Create a three-environment layout (dev, staging, prod) for a simple configuration that creates a Docker network and deploys an nginx container.
2. Each environment must have a unique backend key, an environment-specific variable file, and a `prevent_destroy = true` on the prod container.
3. Apply dev, then staging, then prod.
4. Update the module or container version in dev, verify it applies cleanly, then promote it to staging by opening a simulated code review (a separate branch + plan output).
5. Document in a `NOTES.md` file one mistake you deliberately introduced (wrong workspace, shared key, etc.) and how you detected and fixed it.

## 13. Lesson summary

Managing multiple environments safely is about structural isolation, not discipline. Workspaces add lightweight state namespacing but share credentials and are error-prone. Directory-per-environment separates state, credentials and variable values at the cost of some boilerplate. Orchestration layers (Terragrunt, HCP Terraform Stacks) reduce that boilerplate. Promotion is the practice of advancing a pinned module version from dev through staging to prod via code review. The most dangerous mistake — sharing a backend key — is entirely preventable with a naming convention.

## 14. Further learning

- Terraform documentation: [Workspaces](https://developer.hashicorp.com/terraform/language/state/workspaces)
- Terraform documentation: [HCP Terraform Stacks](https://developer.hashicorp.com/terraform/language/stacks)
- Terragrunt: [https://terragrunt.gruntwork.io/docs/](https://terragrunt.gruntwork.io/docs/)
- OpenTofu early variable evaluation: [https://opentofu.org/docs/language/settings/backends/configuration/](https://opentofu.org/docs/language/settings/backends/configuration/)
- Next lesson: [L11 - Provisioning a cloud network and compute](L11_Provisioning_A_Cloud_Network_And_Compute.md)

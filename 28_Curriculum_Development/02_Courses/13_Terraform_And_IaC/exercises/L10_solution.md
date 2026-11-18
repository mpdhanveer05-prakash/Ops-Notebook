# C13-L10 Multiple environments - workspaces, directories and promotion: reference solution and marking notes

The reference code for the lab is in `labs/LAB10_Break_The_Environments_Dev_Change_That_Hit_Prod/`; `solution.sh` applies the fix. This solution covers the broader practical assignment.

## Directory layout

```
infra/
  modules/brewbase-service/   (from LAB09)
  environments/
    dev/
      main.tf         calls module, sets dev defaults
      backend.tf      key = "dev/brewbase.tfstate"
      dev.tfvars
    staging/
      main.tf
      backend.tf      key = "staging/brewbase.tfstate"
      staging.tfvars
    prod/
      main.tf         adds prevent_destroy lifecycle
      backend.tf      key = "prod/brewbase.tfstate"
      prod.tfvars
```

## backend.tf per environment (example for dev)

```hcl
terraform {
  backend "local" {
    path = "dev.tfstate"
  }
}
```

For the lab (using local backends), each environment uses a different `path`. For a shared remote backend, use `key = "dev/brewbase.tfstate"`.

## prod/main.tf — prevent_destroy

```hcl
module "brewbase" {
  source  = "../../modules/brewbase-service"
  ...
}

resource "docker_container" "web" {
  ...
  lifecycle {
    prevent_destroy = true
  }
}
```

## Promotion sequence

1. Apply dev; verify plan is clean.
2. Open a branch for staging: bump `?ref=v1.0.0` to `?ref=v1.1.0` in `staging/main.tf`.
3. Run `terraform init -upgrade && terraform plan -var-file=staging.tfvars -out=staging.plan` in `staging/`.
4. Review the plan in a pull request; merge after approval.
5. `terraform apply staging.plan`.
6. If staging is healthy, repeat for prod.

## Marking notes

| Criterion | Evidence |
|---|---|
| Three independent states | Each directory has its own state file or backend key; `state list` in one env does not show another's resources |
| Unique backend keys | No two `backend.tf` files share the same key or path |
| `prevent_destroy` on prod container | `terraform destroy` in prod fails with lifecycle error |
| Promotion via branch + plan review | PR exists or branch shows the version bump separately per environment |
| `NOTES.md` documents one mistake | Mistake, detection method and fix are described |

Common errors: applying to prod before staging; using `terraform.workspace` in a directory-per-environment layout (confusing with the workspace approach); running `init` only once and sharing the `.terraform` directory across environments.

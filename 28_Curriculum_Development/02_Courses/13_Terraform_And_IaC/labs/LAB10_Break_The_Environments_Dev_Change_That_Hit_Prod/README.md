# C13-LAB10 Break the environments: the dev change that hit prod

> Lesson: [C13-L10 Multiple environments - workspaces, directories and promotion](../../lessons/L10_Multiple_Environments_Workspaces_Directories_And_Promotion.md) · Tier: `local-k8s` · Cost: free · About 35 minutes · Status: draft, not yet run end to end

## Objective

Three environments (dev, staging, prod) each create a kind cluster and deploy Brewbase with the Helm provider. The provided layout has two environments sharing a backend key and a pipeline script that forgets to select the correct workspace before applying. Reproduce the incident safely, restructure to directory-per-environment, and promote a module version. Validation: three independent states and plans.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine. kind 0.33.0, kubectl, Helm 3.17+. Terraform 1.9+ or OpenTofu 1.9+. Providers: `tehcyx/kind ~> 0.9`, `hashicorp/helm ~> 2.17`, `hashicorp/kubernetes ~> 2.38`. No cloud account, no cost.

## Prerequisites

Sections 1 to 7 of C13-L10. Working knowledge of kind clusters and the Helm provider from C13-L12.

## Tools and versions

```
terraform version  # or: tofu version
kind version
kubectl version --client
helm version
```

## What you will find (broken layout)

```
~/c13-lab10/
  broken/
    workspace-layout/
      main.tf         FAULT: pipeline script does not select workspace before apply
      backend.tf      FAULT: dev and staging share the same backend key
      pipeline.sh     FAULT: missing workspace select
    modules/
      brewbase-cluster/   cluster + Helm release module
```

## What you will build (fixed layout)

```
~/c13-lab10/
  fixed/
    environments/
      dev/            main.tf, backend.tf (key=dev/), dev.tfvars
      staging/        main.tf, backend.tf (key=staging/), staging.tfvars
      prod/           main.tf, backend.tf (key=prod/), prod.tfvars, prevent_destroy
    modules/
      brewbase-cluster/   same module, pinned by ?ref=
```

## Steps

1. Set up and reproduce the failure.
   ```bash
   bash setup.sh
   cd ~/c13-lab10/broken/workspace-layout
   terraform init && bash pipeline.sh   # watch dev change hit the wrong cluster
   ```
2. Record which cluster received the change and why (shared backend key + wrong workspace).
3. Build the directory-per-environment layout in `fixed/`. Give each environment directory a unique backend key and a `.tfvars` file. Add `prevent_destroy` on the prod cluster resource.
4. Apply all three environments.
   ```bash
   for env in dev staging prod; do
     cd ~/c13-lab10/fixed/environments/$env
     terraform init && terraform apply -var-file=${env}.tfvars -auto-approve
   done
   ```
5. Verify three independent kind clusters.
   ```bash
   kind get clusters   # should list: c13-lab10-dev, c13-lab10-staging, c13-lab10-prod
   ```
6. Promote the module version from dev to staging: bump `?ref=` in `staging/main.tf`, plan, review, apply.
7. Run `terraform plan -detailed-exitcode` in each environment and verify exit code 0.

## Validation

```bash
bash check.sh
```

It verifies three clusters exist, each environment has a unique state file, and each plan exits 0.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Prod cluster destroyed by apply | Missing `prevent_destroy` | Add `lifecycle { prevent_destroy = true }` to the kind_cluster resource in prod |
| Three clusters with same name | Naming not environment-scoped | Add `name = "c13-lab10-${var.env}"` to the cluster resource |
| `Error: workspace already exists` | Running `workspace new` twice | Use `workspace select` if the workspace exists |
| `helm` release fails with connection error | kubeconfig context pointing at wrong cluster | Export `KUBECONFIG` or set `config_path` explicitly in Helm provider |

## Cleanup

```bash
bash cleanup.sh
```

Destroys all three kind clusters and removes the working directory.

## Stretch goals

- Add a CI script that checks the backend key in each environment's `backend.tf` and fails if any two share the same key.
- Try the Terragrunt approach: convert one environment to a `terragrunt.hcl` layout and compare the boilerplate.

# C13-L12 Kubernetes and application infrastructure with Terraform: reference solution and marking notes

The reference code is in `labs/LAB12_Break_The_Platform_Stack_The_Cluster_Came_Back_Empty/`; `solution.sh` applies the two-stage fix. This solution covers the broader practical assignment.

## Two-stage layout

```
infra/
  cluster/           Stage 1 — creates the kind cluster
    main.tf          kind_cluster.brewbase resource
    outputs.tf       endpoint, cluster_ca_certificate, token
    backend.tf       key = "platform.tfstate"
    versions.tf
  platform/          Stage 2 — installs add-ons and GitOps bootstrap
    main.tf          kubernetes_namespace, helm_release (argocd), Application CR
    providers.tf     kubernetes and helm providers from remote_state outputs
    remote_state.tf  data.terraform_remote_state.cluster
    backend.tf       key = "workloads.tfstate"
    versions.tf
```

## cluster/outputs.tf

```hcl
output "endpoint" {
  value = kind_cluster.brewbase.endpoint
}

output "cluster_ca_certificate" {
  value     = kind_cluster.brewbase.cluster_ca_certificate
  sensitive = true
}

output "token" {
  value     = kind_cluster.brewbase.client_certificate
  sensitive = true
}
```

## platform/providers.tf

```hcl
data "terraform_remote_state" "cluster" {
  backend = "local"
  config  = { path = "../cluster/terraform.tfstate" }
}

provider "kubernetes" {
  host                   = data.terraform_remote_state.cluster.outputs.endpoint
  cluster_ca_certificate = base64decode(data.terraform_remote_state.cluster.outputs.cluster_ca_certificate)
  token                  = data.terraform_remote_state.cluster.outputs.token
}

provider "helm" {
  kubernetes {
    host                   = data.terraform_remote_state.cluster.outputs.endpoint
    cluster_ca_certificate = base64decode(data.terraform_remote_state.cluster.outputs.cluster_ca_certificate)
    token                  = data.terraform_remote_state.cluster.outputs.token
  }
}
```

## Marking notes

| Criterion | Evidence |
|---|---|
| Split into two directories | `cluster/` and `platform/` applied separately |
| Providers read from remote state | No resource output referenced directly in provider block |
| `terraform plan` works on a fresh cluster | Plan does not error on provider configuration |
| Argo CD installed | `helm_release.argocd` present and `helm list -n argocd` shows it deployed |
| Namespace deletion recovery | Delete namespace manually, re-plan shows `1 to add`, apply restores it |

Common errors: referencing `kind_cluster.brewbase.endpoint` directly in the provider block (the original bug); forgetting to run Stage 1 first; using a stale cluster CA after the cluster was replaced.

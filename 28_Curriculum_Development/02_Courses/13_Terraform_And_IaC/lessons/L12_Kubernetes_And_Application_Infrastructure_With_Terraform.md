---
id: C13-L12
course: C13
module: C13-M4
title: Kubernetes and application infrastructure with Terraform
level: advanced
type: hands-on
estimated_minutes: 135
prerequisites: [C13-L09, C13-L11, C15-L03]
environment: local-k8s
cost: "Free. kind, kubectl, Helm and the Docker provider; no cloud accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "kind 0.26+", "kubectl", "Helm 3.17+", "Terraform 1.11+ or OpenTofu 1.9+", "provider hashicorp/kubernetes ~> 2.0", "provider hashicorp/helm ~> 2.0"]
diagrams: []
labs: [C13-LAB12]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Kubernetes and application infrastructure with Terraform

## 1. Lesson introduction

Terraform is a natural tool for creating Kubernetes clusters. The same `plan` and `apply` workflow that provisions a VPC and VM can spin up a kind cluster, install add-ons with the Helm provider, and create namespaces and RBAC with the Kubernetes provider. It is a powerful combination — but it has a subtle design trap that breaks real pipelines: when a configuration tries to both create a cluster and configure it in a single apply, the providers that connect to the cluster have no endpoint to point at until the cluster exists. Terraform plans all resources at once; it does not know the endpoint at plan time, so the provider configuration is `(known after apply)`, and the plan fails.

This lesson teaches the two-stage layout that avoids that trap, where to let Terraform manage in-cluster resources and where to hand off to GitOps or Helm, and how to diagnose the failure modes that emerge when clusters are replaced, resources are deleted outside Terraform, or provider configuration is wrong.

**The problem this lesson solves:** teams that add Kubernetes workloads to their cluster configuration discover that every cluster replacement breaks the next plan. This lesson shows how to design a split that makes replacements safe.

## 2. Prerequisites

- [C13-L09](L09_Designing_Reusable_Modules.md): modules, provider passing.
- [C13-L11](L11_Provisioning_A_Cloud_Network_And_Compute.md): two-stage patterns, `terraform_remote_state`.
- C15-L03 (Kubernetes core concepts): pods, deployments, namespaces, RBAC.

**Self-check:**

1. What error appears when a provider configuration references a resource output? ("`known after apply`" in provider block.)
2. What does `terraform_remote_state` do? (Reads outputs from another configuration's state.)
3. What is a Helm release? (A deployed instance of a chart in a cluster.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create a kind cluster and configure the `kubernetes` and `helm` providers from its outputs.
2. Explain the provider-configuration-from-unknown-values problem and design a two-stage layout that avoids it.
3. Decide where Terraform should stop and GitOps or Helm should take over for in-cluster resources.
4. Diagnose failures caused by provider configuration, cluster replacement, and resources deleted outside Terraform.

## 4. Conceptual explanation

### 4.1 The unknown-values problem

The `kubernetes` and `helm` providers need a cluster endpoint and credentials to configure themselves. In a one-stage configuration, those values come from the cluster resource:

```hcl
resource "kind_cluster" "this" { name = "brewbase" }

provider "kubernetes" {
  host                   = kind_cluster.this.endpoint       # unknown at plan time
  cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
  token                  = kind_cluster.this.token
}
```

When Terraform evaluates this plan, `kind_cluster.this.endpoint` is `(known after apply)`. Terraform cannot configure the provider, so the plan fails with an error like:

```
Error: Provider configuration depends on resource that is not yet known
```

This is not a limitation of kind specifically; the same applies to EKS, AKS, GKE, or any cluster whose credentials are not known before creation.

### 4.2 The two-stage layout

The solution is to split the configuration into two stacks with separate state:

**Stage 1 (platform stack):** Creates the cluster. Outputs the endpoint, CA certificate, and token (or kubeconfig).

**Stage 2 (workloads stack):** Reads Stage 1 outputs via `terraform_remote_state` or by passing them as variables. Configures the providers from those known values, then creates namespaces, RBAC, add-ons, and application Helm releases.

```hcl
# Stage 2 — provider configured from known values
data "terraform_remote_state" "platform" {
  backend = "local"
  config  = { path = "../platform/terraform.tfstate" }
}

provider "kubernetes" {
  host                   = data.terraform_remote_state.platform.outputs.endpoint
  cluster_ca_certificate = base64decode(data.terraform_remote_state.platform.outputs.ca_cert)
  token                  = data.terraform_remote_state.platform.outputs.token
}
```

Stage 1 must be applied before Stage 2. This dependency is explicit, not managed by Terraform itself — it is the pipeline's responsibility.

### 4.3 What to manage in Terraform vs GitOps

Terraform is well-suited for **cluster-scoped, low-churn infrastructure**: namespaces, cluster roles, service accounts, storage classes, add-ons (ingress-nginx, cert-manager, metrics-server), and the GitOps agent bootstrap.

Terraform is a poor fit for **application releases that change frequently**: deployments, services, config maps that change per commit. Those belong in a GitOps tool (Argo CD, Flux) or a Helm values pipeline.

The recommended handoff point: Terraform installs Argo CD via the Helm provider (one release, rarely updated). Argo CD then pulls application manifests from Git and manages everything in the cluster beyond that point.

### Key terms

| Term | Meaning |
|---|---|
| kind | Kubernetes-in-Docker; runs a full cluster inside Docker containers |
| kubernetes provider | Terraform provider that manages Kubernetes resources (namespaces, RBAC, etc.) |
| helm provider | Terraform provider that manages Helm releases |
| Two-stage layout | Separating cluster creation (stage 1) from workload configuration (stage 2) |
| `terraform_remote_state` | Data source that reads outputs from another configuration's state file |
| GitOps bootstrap | Using Terraform to install only the GitOps agent; application state then managed by Git |
| Cluster replacement | A change that forces `taint`/`replace` on the cluster resource, destroying and recreating it |

## 5. Architecture and working principles

```mermaid
%% C13-D09
flowchart TD
    subgraph Stage1["Stage 1 — platform stack"]
        KC["kind_cluster.brewbase\nEndpoint, CA, token outputs"]
    end

    subgraph State["Remote state"]
        S1["platform.tfstate\noutputs: endpoint, ca_cert, token"]
    end

    subgraph Stage2["Stage 2 — workloads stack"]
        RMS["data.terraform_remote_state.platform"]
        KP["kubernetes provider\nhost = endpoint"]
        HP["helm provider\nkubernetes block"]
        NS["kubernetes_namespace\nbrewbase, monitoring"]
        RBAC["kubernetes_cluster_role_binding\nbrewbase-admin"]
        ARGO["helm_release.argocd\nv5.x, namespace=argocd"]
    end

    subgraph GitOps["GitOps — Argo CD"]
        APP["Application CRs\norders-api, inventory-api\nweb, worker, postgres, valkey"]
    end

    KC -->|writes| S1
    S1 -->|read by| RMS
    RMS --> KP
    RMS --> HP
    KP --> NS
    KP --> RBAC
    HP --> ARGO
    ARGO -->|bootstraps| APP
```

## 6. Real-world engineering examples

**Platform team at a fintech company:** a single Terraform configuration creates an EKS cluster (stage 1). A second configuration reads the cluster outputs and installs cert-manager, external-secrets, and the Argo CD bootstrap (stage 2). Every microservice team then submits Argo CD `Application` CRs via pull request; Terraform never touches application-layer resources.

**Startup with a single engineer:** a kind-based dev environment uses a one-file configuration that bypasses the two-stage rule by using a `null_resource` to wait for the cluster. This works until the cluster is replaced — then the provider loses its connection mid-plan. The engineer learns the lesson the hard way and splits the configuration.

**Managed Kubernetes service migration:** when a team migrates from GKE to EKS, only Stage 1 changes. Stage 2 is provider-agnostic (namespaces, RBAC, Helm releases work the same on any cluster), so the workloads stack needs only a new remote state path.

## 7. Technical demonstration

### 7.1 Stage 1 — create a kind cluster

```hcl
# platform/main.tf
terraform {
  required_providers {
    kind = { source = "tehcyx/kind", version = "~> 0.7" }
  }
}

resource "kind_cluster" "brewbase" {
  name = "brewbase-dev"
  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"
    node {
      role = "control-plane"
    }
  }
}

output "endpoint"   { value = kind_cluster.brewbase.endpoint }
output "ca_cert"    { value = kind_cluster.brewbase.cluster_ca_certificate }
output "token"      { value = kind_cluster.brewbase.token; sensitive = true }
```

```bash
cd platform
terraform init && terraform apply -auto-approve
```

Expected output:
```
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
Outputs:
endpoint = "https://127.0.0.1:PORT"
```

### 7.2 Stage 2 — configure providers and install add-ons

```hcl
# workloads/main.tf
data "terraform_remote_state" "platform" {
  backend = "local"
  config  = { path = "${path.module}/../platform/terraform.tfstate" }
}

provider "kubernetes" {
  host                   = data.terraform_remote_state.platform.outputs.endpoint
  cluster_ca_certificate = base64decode(data.terraform_remote_state.platform.outputs.ca_cert)
  token                  = data.terraform_remote_state.platform.outputs.token
}

provider "helm" {
  kubernetes {
    host                   = data.terraform_remote_state.platform.outputs.endpoint
    cluster_ca_certificate = base64decode(data.terraform_remote_state.platform.outputs.ca_cert)
    token                  = data.terraform_remote_state.platform.outputs.token
  }
}

resource "kubernetes_namespace" "brewbase" {
  metadata { name = "brewbase" }
}

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "7.8.0"
  namespace        = "argocd"
  create_namespace = true
}
```

```bash
cd workloads
terraform init && terraform apply -auto-approve
```

### 7.3 Diagnosing cluster replacement failure

```bash
# Cluster was recreated; stage 2 plan fails:
# Error: Post "https://127.0.0.1:PORT/api/v1/namespaces": dial tcp: connection refused

# Step 1: verify stage 1 state matches the running cluster
cd platform
terraform plan     # should show no changes

# Step 2: re-read the endpoint (cluster port may have changed)
terraform output endpoint

# Step 3: re-apply stage 2 (new credentials are now in state)
cd workloads
terraform init     # re-reads remote state
terraform plan
terraform apply
```

### 7.4 Detecting resources deleted outside Terraform

```bash
# Delete a namespace manually
kubectl delete namespace brewbase

# Next plan shows drift
cd workloads
terraform plan
# kubernetes_namespace.brewbase must be replaced (resource not found)

# Apply to restore
terraform apply
```

## 8. Hands-on lab

**Lab C13-LAB12:** "Break the platform stack: the cluster came back empty"

A single configuration creates a kind cluster and installs add-ons with the Helm provider. A seeded change forces cluster replacement and the next plan fails with provider connection errors. You diagnose the failure, refactor the configuration into the two-stage layout, and re-apply cleanly.

Follow the instructions in [labs/LAB12_Break_The_Platform_Stack/README.md](../labs/LAB12_Break_The_Platform_Stack/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Provider configuration depends on resource that is not yet known` | Provider block references a resource output in a one-stage config | Split into two stacks; configure provider from known remote state |
| `dial tcp: connection refused` on plan after cluster recreation | Cluster endpoint or port changed; stage 2 state still has old endpoint | Re-apply stage 1 to update outputs, then re-init and plan stage 2 |
| Helm release stuck in `pending-install` | Kubernetes cluster not healthy or image pull failed | Check `kubectl get pods -n <namespace>`; inspect events |
| `Error: namespaces "brewbase" not found` | Namespace deleted outside Terraform | Run `terraform apply` to restore; consider adding `ignore_changes` for external deletions |
| `Error: resource already exists` on apply | Resource was created manually before Terraform managed it | Import with `terraform import` or delete the manual resource |
| Argo CD does not reconcile after Helm install | Argo CD pods not ready yet; Application CRs applied before server is healthy | Add a `time_sleep` or check Argo CD pod status before applying Application CRs |
| `terraform_remote_state` returns empty outputs | Stage 1 has not been applied, or the state path is wrong | Apply stage 1 first; verify the path in the `config` block |

## 10. Best practices

1. **Always use the two-stage layout.** One stage for cluster creation, one stage for in-cluster resources. Never configure a provider from an unknown value.
2. **Hand off application releases to GitOps.** Terraform manages the GitOps agent bootstrap only; Argo CD or Flux manages application state.
3. **Use `sensitive = true` on token outputs.** Cluster credentials in state must be marked sensitive.
4. **Pin Helm chart versions.** Unpinned charts upgrade on every `terraform init -upgrade`, which can silently change cluster behaviour.
5. **Tag all Kubernetes resources with an environment label.** Helps distinguish resources managed by Terraform from those managed by GitOps.
6. **Destroy stages in reverse order.** Always destroy stage 2 before stage 1 to avoid orphaned resources and provider errors.
7. **Use `terraform refresh` sparingly.** Refreshing against a broken cluster can corrupt state; prefer `terraform plan` with explicit flags.

## 11. Knowledge check

1. Why does a one-stage Terraform configuration that creates a cluster and configures the Kubernetes provider fail on the first plan?
   - a) The kind provider is not supported
   - b) The provider configuration depends on a value that is unknown until the cluster is created ✓
   - c) The Kubernetes API is not available locally
   - d) Terraform only supports one provider per configuration

2. What does `terraform_remote_state` read?
   - a) A live API endpoint
   - b) The outputs of another configuration's state file ✓
   - c) The plan file of another configuration
   - d) A shared variable file

3. After a cluster replacement, what is the first thing to do before re-running stage 2?
   - a) Delete the stage 2 state file
   - b) Re-apply stage 1 so the outputs reflect the new cluster ✓
   - c) Re-install kubectl
   - d) Update the Helm chart version

4. Where should Brewbase application Helm releases be managed?
   - a) In the same stage 1 configuration as the cluster
   - b) In stage 2, using the helm provider ✓ (with Argo CD as the preferred alternative for frequently-changing apps)
   - c) Directly with `helm install` on the CLI
   - d) In a Dockerfile

5. What argument on a Terraform output marks its value as sensitive?
   - a) `protected = true`
   - b) `sensitive = true` ✓
   - c) `secret = true`
   - d) `no_log = true`

6. A developer manually deletes the `brewbase` namespace. What does the next `terraform plan` show?
   - a) No changes (Terraform does not detect manual changes)
   - b) The namespace will be recreated ✓
   - c) The entire cluster will be replaced
   - d) An error that the state is corrupt

## 12. Practical assignment

1. Create a two-stage layout for Brewbase on kind: stage 1 creates a cluster with two nodes; stage 2 reads the cluster outputs and creates the `brewbase` namespace, a service account, and installs the ingress-nginx Helm chart.
2. Apply both stages in order and verify with `kubectl get pods -A`.
3. Simulate a cluster replacement by tainting the cluster resource in stage 1 and re-applying. Document the error you see when you try to run stage 2 without first re-applying stage 1.
4. Fix the error by re-applying stage 1 first, then re-applying stage 2.

## 13. Lesson summary

Managing Kubernetes with Terraform requires a two-stage layout because providers must be configured from known values. Stage 1 creates the cluster and outputs its credentials; stage 2 reads those outputs and configures the Kubernetes and Helm providers. Terraform is best at cluster-scoped infrastructure (namespaces, RBAC, add-ons, the GitOps agent). Application releases should be handed to Argo CD or Flux, which reconcile continuously from Git. The most dangerous failure mode is a one-stage configuration that breaks every time the cluster is replaced.

## 14. Further learning

- Terraform documentation: [Kubernetes provider](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs)
- Terraform documentation: [Helm provider](https://registry.terraform.io/providers/hashicorp/helm/latest/docs)
- HashiCorp blog: [Managing Kubernetes with Terraform](https://www.hashicorp.com/blog/deploy-any-resource-with-the-new-kubernetes-provider-for-hashicorp-terraform)
- Argo CD documentation: [Getting started](https://argo-cd.readthedocs.io/en/stable/getting_started/)
- Next lesson: [L13 - Building machine images with Packer](L13_Building_Machine_Images_With_Packer.md)

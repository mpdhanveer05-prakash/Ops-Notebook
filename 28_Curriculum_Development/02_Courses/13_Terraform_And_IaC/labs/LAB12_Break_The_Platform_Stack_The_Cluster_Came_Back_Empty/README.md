# C13-LAB12 Break the platform stack: the cluster came back empty

> Lesson: [C13-L12 Kubernetes and application infrastructure with Terraform](../../lessons/L12_Kubernetes_And_Application_Infrastructure_With_Terraform.md) · Tier: `local-k8s` · Cost: free · About 25 minutes · Status: draft, not yet run end to end

## Objective

A single configuration creates a kind cluster and installs add-ons with the Helm provider. A seeded change forces cluster replacement and the next plan fails with provider connection errors; a namespace was also deleted by hand. Split the stack into cluster and platform layers, restore the add-ons and hand Brewbase deployment to a GitOps bootstrap. Validation: both layers plan cleanly and add-ons are Ready.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine. kind 0.33.0, kubectl, Helm 3.17+. Terraform 1.9+ or OpenTofu 1.9+, provider `tehcyx/kind ~> 0.9`, `hashicorp/kubernetes ~> 2.38`, `hashicorp/helm ~> 2.17`. No cloud account, no cost.

## Prerequisites

Sections 1 to 7 of C13-L12. Familiarity with `kubectl` and Helm charts.

## Tools and versions

```
terraform version  # or: tofu version
kind version
kubectl version --client
helm version
```

## What you will start with

```
~/c13-lab12/
  broken/
    main.tf      BROKEN: single-stage cluster + Helm add-ons + Brewbase deployment
```

The broken configuration has the `helm` and `kubernetes` providers configured from `kind_cluster.brewbase` outputs directly — the provider-configuration-from-unknown-values bug. After kind recreates the cluster, these providers point at the old endpoint.

## What you will build

```
~/c13-lab12/
  cluster/     Stage 1: creates the kind cluster, outputs endpoint + CA + token
  platform/    Stage 2: installs add-ons (Argo CD) using terraform_remote_state
  argo-app/    GitOps bootstrap: Argo CD Application CR for Brewbase
```

## Steps

1. Set up and reproduce the failure.
   ```bash
   bash setup.sh
   cd ~/c13-lab12/broken
   terraform init && terraform apply -auto-approve
   # Force cluster replacement (simulated):
   kind delete cluster --name c13-lab12
   terraform plan   # should fail with provider connection error
   ```
2. Identify the error in the plan output. Record it in a `notes.md` file.
3. Create `cluster/` with the `kind_cluster` resource and three outputs: `endpoint`, `cluster_ca_certificate`, `token`. Apply it.
4. Create `platform/` with `data.terraform_remote_state.cluster`, providers configured from that data source, `kubernetes_namespace.brewbase`, and `helm_release.argocd`. Apply it.
5. Verify add-ons are running.
   ```bash
   kubectl --context kind-c13-lab12 get pods -n argocd
   ```
6. Create the Argo CD `Application` CR for Brewbase in `argo-app/`.
7. Run `terraform plan -detailed-exitcode` in both `cluster/` and `platform/` and verify exit code 0.

## Validation

```bash
bash check.sh
```

It verifies: both plan stages exit 0, the kind cluster is running, Argo CD pods are Ready, and the Brewbase namespace exists.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `connection refused` in plan | kind cluster not running or providers using old endpoint | Re-apply Stage 1 to get fresh outputs; then Stage 2 |
| `helm provider 3.x configuration syntax error` | Helm provider 3.x changed its kubernetes block syntax | Pin `hashicorp/helm ~> 2.17` or update the kubernetes block |
| `namespace not found` after Stage 2 apply | Namespace deleted outside Terraform | The plan will show it as `1 to add`; apply to restore it |
| `argocd pods not Ready` | Image pull or resource limits | Check `kubectl describe pod -n argocd`; ensure internet access |

## Cleanup

```bash
bash cleanup.sh
```

Destroys both Terraform stages and deletes the kind cluster.

## Stretch goals

- Add a Brewbase `Application` CR that points at a Git repository and watch Argo CD sync the first deployment.
- Simulate a cluster replacement by running `terraform apply -replace=kind_cluster.brewbase` and verify Stage 2 recovers automatically.

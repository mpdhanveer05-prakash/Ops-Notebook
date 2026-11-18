# C15-LAB36: One chart, three clouds – an offline comparison

> Tier: `local-k8s` · Cost: free (no cloud account required) · Time: 45 to 60 minutes · Lesson: [C15-L36](../../lessons/L36_Managed_Kubernetes_Compared_EKS_AKS_And_GKE.md)
> **Status:** draft.

## Objective

Take the Brewbase Helm chart from C15-LAB18 and produce three provider-specific values files (`values-eks.yaml`, `values-aks.yaml`, `values-gke.yaml`). Validate all three with `helm template` piped to `kubeconform`. Write a comparison document evaluating EKS, AKS and GKE for the given company profile (see exercises/L36_solution.md for the reference).

## Prerequisites

Completed [C15-LAB18](../LAB18_Write_The_Brewbase_Helm_Chart/README.md): the Brewbase Helm chart exists at `~/c15-lab18/brewbase/`. No cloud account is required for this lab.

## Tools and versions

| Tool | Version |
|---|---|
| Helm | v3.17+ |
| kubeconform | v0.6.7 |
| kubectl (for `kubectl explain`) | v1.37.0 (optional) |

## Parts

### Part 1: Install kubeconform

```bash
curl -L https://github.com/yannh/kubeconform/releases/download/v0.6.7/kubeconform-linux-amd64.tar.gz | tar xz -C ~/.local/bin/
chmod +x ~/.local/bin/kubeconform
```

### Part 2: Write the three values files

Create `values-eks.yaml`, `values-aks.yaml`, and `values-gke.yaml` in `~/c15-lab18/`. Each must override:
- `storageClassName` (gp3 / managed-csi / standard-rwo)
- Load balancer annotations (AWS NLB / Azure Standard LB / GCP Tier 1)
- ServiceAccount identity annotation key (EKS Pod Identity / AKS Workload Identity / GKE Workload Identity Federation)

### Part 3: Validate all three offline

```bash
helm template brewbase ~/c15-lab18/brewbase/ -f values-eks.yaml | \
  kubeconform -kubernetes-version 1.37.0 -strict -summary
# Expected: Valid: N, Invalid: 0, Errors: 0
```

Repeat for AKS and GKE values files.

### Part 4: Write the comparison document

Produce a Markdown document covering: control-plane responsibility, node management recommendation, identity mechanism, storage class choice, estimated monthly control-plane cost, and your recommendation for a company with the profile in the assignment (exercises/L36_solution.md). Include the kubeconform validation output as an appendix.

## Validation

No automated check: the deliverable is the comparison document and the three values files. Self-check:
- `helm lint ~/c15-lab18/brewbase/ -f values-eks.yaml` exits 0.
- `helm template ... | kubeconform ...` exits 0 for all three provider files.
- The comparison document has all six required sections.

## Cleanup

No cluster was created; nothing to delete.

## Honest status

Authored without Docker. All Helm and kubeconform commands are standard and well-documented. **Not run end to end.**

# C15-L36 assignment: reference solution and marking notes

## Comparison document structure (reference)

### Company profile
50 engineers, AWS-first (existing RDS, IAM, VPCs), EU-only data residency requirement, no existing cloud Kubernetes experience.

### Control-plane responsibility

| Dimension | EKS | AKS | GKE Standard |
|---|---|---|---|
| Control plane managed by | AWS | Azure | Google |
| Control plane cost | $0.10/hr (~$73/mo) | $0 (or $0.10/hr for SLA) | $0.10/hr after 1 free |
| Support window | 14 months standard; extended extra cost | 1 year | 14 months (regular); 24 months (Rapid) |
| Kubernetes version lag | 1-2 minors behind upstream | 1-2 minors | 0-1 minors (fastest releases) |

### Node management recommendation

For a team with no existing cloud Kubernetes experience: **managed node groups (EKS)** with auto-scaling. Managed node groups handle OS patching and kubelet upgrades automatically. Avoid Fargate for Brewbase because StatefulSets (PostgreSQL, RabbitMQ, Valkey) require EBS volumes, which Fargate does not support in the same way as EC2.

### Identity mechanism

EKS: **Pod Identity** via IAM roles and OIDC; annotate the ServiceAccount with the IAM role ARN. This maps directly to the team's existing AWS IAM expertise. No static credentials required.

### Storage class

For EKS: `gp3` (GP3 is the current default EBS CSI StorageClass in EKS 1.23+, replacing `gp2`). Set in `values-eks.yaml`:

```yaml
postgres:
  storageClassName: gp3
valkey:
  storageClassName: gp3
rabbitmq:
  storageClassName: gp3
```

### Estimated monthly cost (EKS)

| Component | Cost |
|---|---|
| EKS control plane | ~$73/mo |
| 3× m5.large worker nodes | ~$207/mo |
| EBS volumes (30 Gi total) | ~$3/mo |
| **Total (approximate)** | **~$283/mo** |

### Recommendation

**EKS.** The team is AWS-first: existing RDS, IAM policies, VPCs, and AWS support contracts are reusable. EKS Pod Identity removes the credential management problem. EU region support is mature (eu-west-1, eu-central-1). The main complexity is the VPC CNI pod limit; enable prefix delegation from day one. EKS has more operational depth than AKS or GKE at this team size because of existing AWS expertise.

**When to reconsider:** if the team later moves to multi-cloud or the workload needs Autopilot-style zero-node-management (then GKE Autopilot); if the company is acquired by an Azure-first organisation (then AKS).

## kubeconform validation output (expected)

```
$ helm template brewbase brewbase/ -f values-eks.yaml | kubeconform -kubernetes-version 1.37.0 -strict -summary
Summary: 12 resources found parsing stdin - Valid: 12, Invalid: 0, Errors: 0, Skipped: 0
```

## Marking table (10 points)

| Criterion | Evidence | Points |
|---|---|---|
| Document covers all six required sections | Document structure | 3 |
| Three values files exist and differ in storageClassName, LB annotations | File diff | 2 |
| kubeconform validation passes for all three files | Terminal output in appendix | 2 |
| Recommendation is specific to the given constraints with reasoning | Recommendation section | 2 |
| Cost estimate present with source date | Table with pricing page reference | 1 |

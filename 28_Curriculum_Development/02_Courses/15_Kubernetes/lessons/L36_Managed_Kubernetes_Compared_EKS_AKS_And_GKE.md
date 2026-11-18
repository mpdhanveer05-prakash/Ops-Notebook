---
id: C15-L36
course: C15
module: C15-M9
title: Managed Kubernetes compared - EKS, AKS and GKE
level: advanced
type: mixed
estimated_minutes: 135
prerequisites: [C15-L02, C15-L33]
environment: local-k8s
cost: "Free"
tools: ["kubectl 1.32+", "kind 0.27+"]
diagrams: []
labs: [C15-LAB36]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Managed Kubernetes compared - EKS, AKS and GKE

## 1. Lesson introduction

The Brewbase team has been building on a kind cluster. It is time to decide where production runs. EKS, AKS and GKE each manage the control plane on your behalf, but every other decision—node pools, networking, identity, upgrades, storage, cost—is still yours to make, and each cloud makes different choices about how those pieces fit together.

This lesson does not require cloud access. You learn the shared responsibility split, compare the three platforms across the dimensions that matter for a real production workload, and practice adapting the Brewbase Helm chart for each provider by writing values files and validating them offline.

By the end you will be able to walk into a cloud evaluation, ask the right questions, and produce a justified recommendation for a given organisation, workload, and team size.

**The problem this lesson solves:** choosing a cloud Kubernetes platform based on brand familiarity instead of technical fit.

## 2. Prerequisites

- [C15-L02](L02_Cluster_Architecture_Control_Plane_And_Nodes.md): control-plane components, the kubelet and the node model.
- [C15-L33](L33_Building_A_Cluster_With_Kubeadm.md): what managing a control plane yourself actually involves (certificate rotation, etcd backups, upgrades). You need this context to appreciate what a managed service removes.

**Self-check:**

1. What components run on the control plane? (kube-apiserver, kube-controller-manager, kube-scheduler, etcd, cloud-controller-manager.)
2. What does a cloud-controller-manager do? (It integrates Kubernetes with cloud-provider APIs: creates load balancers for Services, attaches volumes for PVCs, adds routes for pods.)
3. What is a StorageClass? (A template for dynamic PVC provisioning that maps to a storage backend: a cloud disk type, an NFS server, a local disk.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare EKS, AKS and GKE on control-plane responsibility, node management modes, networking, identity, upgrades, support windows and pricing.
2. Map cluster features used in this course (StorageClasses, LoadBalancer Services, Gateway API, autoscaling, workload identity) to each provider's implementation.
3. Adapt a Helm chart's values for each provider and validate the rendered manifests offline.
4. Justify a managed or self-managed choice for a given organisation, workload and team size.

## 4. Conceptual explanation

### 4.1 Shared responsibility for managed control planes

A managed Kubernetes service removes control-plane operations from your team's responsibilities. The boundary is not the same on every platform.

| Responsibility | Self-managed (kubeadm) | EKS | AKS | GKE |
|---|---|---|---|---|
| etcd backups | You | AWS | Microsoft | Google |
| Control-plane HA | You | AWS | Microsoft | Google |
| Control-plane upgrades | You | Shared (you trigger) | Shared (you trigger) | Shared (auto or you trigger) |
| Node OS patching | You | You (or AWS for Fargate/Auto) | You (or AKS Automatic) | You (or GKE Autopilot) |
| Node kubelet upgrades | You | You | You | You (or Autopilot) |
| Add-on management | You | You | Partial (some are managed) | Partial (some are managed) |
| Certificate rotation | You | AWS | Microsoft | Google |

**What you still own regardless of the platform:**

- Your workload manifests, Helm charts, and GitOps repository.
- Node sizing, instance types, and node pool configuration.
- Network policies, RBAC, pod security, and workload identity.
- Application-level backups (database dumps, Velero for PVCs).
- Upgrading your own add-ons (Argo CD, cert-manager, monitoring stack).
- Application incidents and performance.

### 4.2 Node management modes

Each platform offers a spectrum from fully managed nodes to self-managed.

**EKS:**

| Mode | Description | Use case |
|---|---|---|
| Self-managed nodes | You create EC2 instances, install the EKS-optimised AMI | Maximum control; existing EC2 automation |
| Managed node groups | EKS creates and replaces nodes; you pick the AMI and instance type | Standard production workloads |
| Fargate | AWS runs each pod on its own micro-VM; no node management | Short-lived, bursty, compliance-isolated workloads |
| Auto Mode (2024) | EKS fully manages nodes: selects instance types, patches OS, drains on upgrade | Minimal ops overhead; reduced tuning control |

**AKS:**

| Mode | Description |
|---|---|
| Node pools (Standard) | You manage VMSS (VM Scale Sets); AKS handles Kubernetes integration |
| Automatic (2024) | AKS manages node pools, selects SKUs, applies OS patches automatically |
| Virtual Nodes | Burst to Azure Container Instances (ACI) for serverless pod execution |

**GKE:**

| Mode | Description |
|---|---|
| Standard | You manage node pools; GKE handles control plane |
| Autopilot | Google manages nodes and system pods; you pay per pod resource request |

**Operational tradeoff:** managed node modes reduce toil but reduce flexibility. Fargate and Autopilot do not support DaemonSets or privileged containers, which matters for observability agents and CNI plugins.

### 4.3 Networking

Each provider uses a different CNI and different load-balancer integration.

| Feature | EKS | AKS | GKE |
|---|---|---|---|
| Default CNI | Amazon VPC CNI | Azure CNI Overlay (default since 2023) or Azure CNI | GKE VPC-native (alias IPs) |
| Pod IP allocation | Each pod gets a real VPC IP (or from an overlay CIDR) | Pods in an overlay or in the VNet | Pods from VPC alias IP ranges |
| eBPF dataplane | Cilium (bring-your-own) or AWS VPC CNI with eBPF (limited) | Cilium (preview) | Dataplane V2 (Cilium-based, eBPF) |
| LoadBalancer integration | AWS Load Balancer Controller (ALB for HTTP, NLB for TCP) | Azure Load Balancer (L4); AGIC for Application Gateway | GKE Ingress (GCE LB); GKE Gateway |
| Gateway API support | AWS Load Balancer Controller (Gateway API conformant) | AGIC partial; Azure Application Gateway for Containers (GA) | GKE Gateway Controller (GA) |
| NetworkPolicy | Calico (self-install) or Cilium; not built into VPC CNI | Azure NPM or Cilium | Dataplane V2 includes NetworkPolicy; Calico add-on |

**Key differences:**

- EKS VPC CNI gives each pod a real VPC IP, consuming EC2 secondary IPs. This limits the number of pods per node to the ENI limit. The VPC CNI with custom networking or prefix delegation mitigates this.
- GKE VPC-native uses alias IP ranges, which are reserved in the VPC but not assigned to EC2/VM interfaces directly. Pod IPs are routable within the VPC without NAT.
- AKS Azure CNI Overlay uses a private overlay CIDR (similar to Flannel/VXLAN) so pod IPs are not directly routable in the Azure VNet; this reduces VNet IP consumption.

### 4.4 Identity: workload identity per cloud

Each cloud has its own mechanism for giving pods access to cloud APIs without static credentials.

**EKS – Pod Identity (recommended; replaces aws-auth ConfigMap):**

```yaml
# Annotation on the ServiceAccount
metadata:
  annotations:
    eks.amazonaws.com/role-arn: arn:aws:iam::123456789012:role/brewbase-orders-role
```

A Pod Identity Association links the ServiceAccount to an IAM role. The node's IMDS does not expose the role to all pods; only pods using the annotated ServiceAccount receive credentials via a projected token.

The older `aws-auth` ConfigMap approach is deprecated in EKS Auto Mode and scheduled for removal.

**AKS – Workload Identity with Entra ID (Azure AD):**

```yaml
metadata:
  annotations:
    azure.workload.identity/client-id: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
```

AKS uses OIDC federation: the cluster issues OIDC tokens; Azure AD trusts them and exchanges them for Entra ID managed identity credentials. The `azure-workload-identity` mutating webhook injects environment variables and a projected token into pods.

**GKE – Workload Identity Federation:**

```yaml
metadata:
  annotations:
    iam.gke.io/gcp-service-account: brewbase-orders@my-project.iam.gserviceaccount.com
```

Kubernetes ServiceAccounts are linked to GCP service accounts via IAM policy bindings. The GKE metadata server intercepts IMDS requests from the pod and returns credentials for the bound GCP service account.

### 4.5 Storage classes and CSI drivers

| Provider | Default StorageClass | CSI driver | Snapshots |
|---|---|---|---|
| EKS | `gp3` (EBS) via `ebs.csi.aws.com` | AWS EBS CSI Driver (must install on older EKS; bundled on newer) | VolumeSnapshotClass supported |
| AKS | `managed-csi` (Premium SSD v2) | Azure Disk CSI (`disk.csi.azure.com`); Azure File CSI for RWX | Snapshots via VolumeSnapshotClass |
| GKE | `standard-rwo` (Balanced PD) | GCE PD CSI (`pd.csi.storage.gke.io`); Filestore CSI for RWX | Snapshots supported |

All three support ReadWriteOnce (RWO) for block storage. For ReadWriteMany (RWX), use Azure Files, GKE Filestore, or Amazon EFS (with the EFS CSI driver).

### 4.6 Kubernetes version support windows

| Provider | Minor versions supported | Patch cadence | Standard support end | Extended support |
|---|---|---|---|---|
| EKS | N, N-1, N-2, N-3 (14 months from GA) | Monthly patches | 14 months | +12 months (extra cost); Amazon Linux 2 EOL matters |
| AKS | N, N-1, N-2 (1 year LTS option) | Weekly patches | ~1 year | LTS tier: 2 years from GA |
| GKE | N, N-1, N-2, N-3 (Standard ≈14 months; Autopilot auto-upgrades) | Regular channel default | ~14 months (Standard) | Extended support: +1 year at extra cost |

Amazon Linux 2 (AL2) reached end of life in June 2025. EKS nodes using AL2 no longer receive security patches. Migrate to AL2023.

### 4.7 Pricing model

| Provider | Control-plane fee | Free tier | Node cost | Egress cost |
|---|---|---|---|---|
| EKS | $0.10/hr per cluster (~$73/month) | None | EC2 on-demand / Spot / Savings Plans | Standard AWS egress rates |
| AKS | Free (Standard tier) or $0.10/hr (Premium tier for SLA) | Standard tier is free | Azure VM pricing | Standard Azure egress rates |
| GKE | Free for 1 Autopilot or Standard cluster (Zonal); $0.10/hr Autopilot or Regional Standard | 1 free zonal cluster | GCE VM pricing | Standard Google egress rates |

**Cost factors beyond control-plane fees:**

- Load balancer costs (per LB hour + per GB processed).
- Storage (per GB per month, snapshot retention).
- Cross-AZ traffic (most clouds charge for inter-AZ pod-to-pod traffic, which Kubernetes makes easy to generate).
- NAT gateway (pods behind NAT pay per GB).

### 4.8 Other options: OpenShift, Rancher, on-prem

| Platform | Description | When to consider |
|---|---|---|
| Red Hat OpenShift (ROSA, ARO, RHOCP) | Kubernetes + opinionated add-ons (monitoring, registry, CI) with RHEL support | Enterprise support contracts, compliance, Red Hat ecosystem |
| Rancher-managed RKE2 | Rancher manages Kubernetes on any infra (bare metal, vSphere, cloud) | Multi-cloud or on-prem with central management |
| k3s / k0s | Lightweight self-managed distributions | Edge, IoT, dev; not production control-plane HA |
| VMware Tanzu | Kubernetes on vSphere; vSphere Supervisor integrates native VMs | Existing VMware licensing and operations teams |

### Key terms

| Term | Definition |
|---|---|
| **Managed node group** | Node pool where the cloud provider creates and replaces EC2/VM instances |
| **Fargate / Autopilot** | Serverless pod execution; no node management required |
| **VPC CNI** | CNI that assigns real VPC IPs to pods (AWS-specific term) |
| **Pod Identity / Workload Identity** | Cloud-native mechanism for giving pods short-lived cloud API credentials |
| **ENI limit** | Per-instance limit on EC2 network interfaces, which caps pods per node with VPC CNI |
| **OIDC federation** | Trust relationship allowing a Kubernetes-issued token to be exchanged for cloud credentials |
| **Extended support** | Paid option to continue receiving patches for older Kubernetes versions beyond standard window |

## 5. Architecture and working principles

```mermaid
%% C15-D28 Responsibility split - self-managed vs managed vs autopilot modes
flowchart LR
    subgraph EKS
        EKS_CP["Control plane\n(AWS-managed)"]
        EKS_NODE["Managed Node Group\n(EC2 + EBS CSI)"]
        EKS_ID["Pod Identity\n(IAM role via OIDC)"]
        EKS_NET["VPC CNI\n(real VPC IPs)"]
    end
    subgraph AKS
        AKS_CP["Control plane\n(Azure-managed)"]
        AKS_NODE["Node pool\n(VMSS + Azure Disk CSI)"]
        AKS_ID["Workload Identity\n(Entra ID via OIDC)"]
        AKS_NET["Azure CNI Overlay\n(private overlay CIDR)"]
    end
    subgraph GKE
        GKE_CP["Control plane\n(Google-managed)"]
        GKE_NODE["Standard/Autopilot\n(GCE PD CSI)"]
        GKE_ID["Workload Identity Fed.\n(GCP SA via OIDC)"]
        GKE_NET["VPC-native\n(alias IP ranges)"]
    end
```

## 6. Real-world engineering examples

**Example 1 – Choosing Autopilot for a bursty analytics pipeline:**

A data team runs Spark jobs that spike to 500 cores for 20 minutes per hour. On GKE Autopilot, they pay only for the pod resource requests during the burst; there are no idle node costs. The trade-off is no DaemonSet observability agents (use the GKE-managed logging instead) and no privileged containers.

**Example 2 – EKS ENI limits blocking a dense workload:**

A team runs hundreds of small pods per node on `c5.xlarge` instances (max 4 ENIs, up to 58 pods). They hit the ENI limit. Options: switch to prefix delegation (assigns a /28 to each ENI, multiplying pod capacity), switch to a larger instance type, or replace VPC CNI with Cilium in overlay mode.

**Example 3 – AKS workload identity replacing a static secret:**

The Brewbase orders service was using a Kubernetes Secret containing a storage account access key. After migrating to AKS Workload Identity, the Secret is deleted. The pod uses an annotated ServiceAccount; Azure AD issues a managed identity token at pod startup. No rotation required; the token expires in 24 hours automatically.

## 7. Technical demonstration

This lesson's lab is offline (no cloud access required). The demonstration shows how to adapt values and validate manifests.

**Write a provider-specific values file:**

```yaml
# values-eks.yaml
storageClass:
  name: gp3

service:
  type: LoadBalancer
  annotations:
    service.beta.kubernetes.io/aws-load-balancer-type: external
    service.beta.kubernetes.io/aws-load-balancer-nlb-target-type: ip

serviceAccount:
  annotations:
    eks.amazonaws.com/role-arn: arn:aws:iam::123456789012:role/brewbase-role

gateway:
  className: aws
```

```yaml
# values-aks.yaml
storageClass:
  name: managed-csi-premium

service:
  type: LoadBalancer
  annotations:
    service.beta.kubernetes.io/azure-load-balancer-internal: "true"

serviceAccount:
  annotations:
    azure.workload.identity/client-id: "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

podLabels:
  azure.workload.identity/use: "true"

gateway:
  className: azure-application-lb
```

```yaml
# values-gke.yaml
storageClass:
  name: standard-rwo

service:
  type: LoadBalancer
  annotations:
    cloud.google.com/load-balancer-type: External

serviceAccount:
  annotations:
    iam.gke.io/gcp-service-account: brewbase@my-project.iam.gserviceaccount.com

gateway:
  className: gke-l7-global-external-managed
```

**Render each and validate with kubeconform:**

```bash
# Install kubeconform (offline schema validation)
# https://github.com/yannh/kubeconform

for ENV in eks aks gke; do
  helm template brewbase ./chart -f values-${ENV}.yaml \
    > /tmp/rendered-${ENV}.yaml
  kubeconform -strict -summary /tmp/rendered-${ENV}.yaml
  echo "${ENV}: $?"
done
# eks: 0
# aks: 0
# gke: 0
```

**Diff between provider renders:**

```bash
diff /tmp/rendered-eks.yaml /tmp/rendered-gke.yaml | head -40
# Shows storage class, annotations, gateway class differences
```

## 8. Hands-on lab

**C15-LAB36: One chart, three clouds – an offline comparison**

Create three values files adapting the Brewbase chart for EKS, AKS and GKE. Each file specifies the storage class, load balancer annotations, workload identity annotations, and Gateway class for that provider. Render each with `helm template` and validate with `kubeconform`. Write a brief comparison table recording the differences.

**Success criteria:** all three rendered manifests pass `kubeconform --strict`; the comparison table explains why each annotation differs.

See [labs/LAB36_One_Chart_Three_Clouds_An_Offline_Comparison/README.md](../labs/LAB36_One_Chart_Three_Clouds_An_Offline_Comparison/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| LoadBalancer Service stays `<pending>` | Cloud LB controller not installed or wrong annotations | Verify controller is running; check annotations match controller's expected format |
| Pods cannot access S3/Azure Storage/GCS | Workload identity not configured; pod uses node's instance profile | Annotate the ServiceAccount; verify the OIDC provider is set up for the cluster |
| `Too many pods` node status | ENI limit reached (EKS VPC CNI) | Enable prefix delegation or switch to larger instance type |
| StorageClass not found | Wrong `storageClass.name` in values | `kubectl get storageclasses` on the actual cluster; update values |
| Fargate/Autopilot pod stuck Pending | DaemonSet or privileged container requested | Remove privileged flag; use cloud-managed observability; check Fargate profile selector |
| Cross-AZ network costs spike | Pods communicating across AZs | Use topology spread constraints to co-locate client and server pods; use `internalTrafficPolicy: Local` |

## 10. Best practices

1. **Pick the node mode that matches your team's operational capacity.** Autopilot and Fargate reduce toil but remove tuning levers; use them when you want to focus on the application, not the infrastructure.
2. **Use workload identity in all three clouds.** Static credentials in Secrets rotate manually and leak in snapshots; workload identity tokens expire automatically and are never stored.
3. **Audit ENI limits before choosing EKS instance types.** Check `max-pods` annotation on each instance type against your expected pod density.
4. **Set explicit StorageClass names in your chart values.** Default StorageClasses differ between clusters; relying on "default" causes silent differences between environments.
5. **Use kubeconform in CI** to catch provider-specific annotation typos before they reach a real cluster.
6. **Plan for version support windows.** Align your upgrade schedule with the cloud provider's support timeline; running an unsupported version in production removes your ability to open a support ticket.
7. **Account for cross-AZ traffic in cost estimates.** Pod-to-pod traffic across AZs is often charged; topology constraints reduce it.
8. **Test your Helm chart values on kind before claiming cloud readiness.** Most annotation-driven behaviour (not cloud API calls) can be validated offline.

## 11. Knowledge check

1. You need pods to access AWS S3 without a static access key. What is the recommended approach on EKS? (Create an IAM role with the necessary permissions; create a Pod Identity Association linking the Kubernetes ServiceAccount to that role; annotate the ServiceAccount with the role ARN.)

2. A team is deploying hundreds of small pods on EKS `m5.large` instances. They see `Too many pods`. What is the root cause and one fix? (The EKS VPC CNI assigns real VPC IPs; the number of pods per node is limited by the number of ENIs and secondary IPs. Fix: enable prefix delegation on the VPC CNI to assign a /28 per ENI, increasing pod capacity.)

3. What does GKE Autopilot remove from operator responsibilities that GKE Standard does not? (Node pool management: GKE Autopilot manages node provisioning, OS patching, kubelet upgrades, and system pod placement. You pay per pod resource request, not per node.)

4. An AKS cluster uses Azure CNI Overlay. Are pod IPs routable in the Azure VNet? (No. Pod IPs are from a private overlay CIDR and are not directly routable in the Azure VNet. Traffic from Azure VMs to pods is NAT-ed at the AKS node.)

5. What is the EKS control-plane monthly cost for a single cluster with no free tier? (Approximately $73/month: $0.10/hr × 730 hours.)

6. A chart has `storageClassName: gp2`. It is deployed on GKE. What happens? (The StorageClass `gp2` does not exist on GKE. PVCs using this class will stay `Pending` with `ProvisioningFailed`. Use a provider-specific values file with the correct StorageClass name.)

7. You are evaluating OpenShift ROSA versus EKS for a financial services customer that requires FIPS 140-2 validated cryptographic modules. Which is likely better suited and why? (OpenShift ROSA: Red Hat provides FIPS-validated RHEL cryptography and an enterprise support contract. EKS uses Amazon Linux 2023, which supports FIPS mode, but the enterprise support and compliance tooling are more mature on OpenShift.)

## 12. Practical assignment

Write a comparison document (suitable for a team decision meeting) that evaluates EKS, AKS and GKE for a hypothetical company with these constraints: 50 engineers, existing AWS infrastructure, a PostgreSQL database on RDS, a compliance requirement to keep all data in EU regions, and a team with no existing cloud Kubernetes experience.

The document must cover: control-plane responsibility, node management recommendation, identity mechanism, storage class choice, estimated monthly control-plane cost, and your recommendation with reasoning. Include the three values files from the lab and the kubeconform validation output as appendices.

## 13. Lesson summary

EKS, AKS and GKE each manage the Kubernetes control plane but differ significantly in node management modes, networking models, identity mechanisms, storage integration, support windows, and pricing. The shared responsibility boundary is not the same across platforms; understanding it prevents unexpected toil. Pod Identity (EKS), Workload Identity (AKS) and Workload Identity Federation (GKE) replace static credentials in all three clouds. StorageClass names, load balancer annotations, and Gateway class names are provider-specific and must be parameterised in Helm charts. The lab validates this offline with `helm template` and `kubeconform`, which is achievable without cloud access.

## 14. Further learning

- [EKS Best Practices Guide](https://aws.github.io/aws-eks-best-practices/)
- [AKS Baseline Architecture](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/containers/aks/baseline-aks)
- [GKE Enterprise overview](https://cloud.google.com/kubernetes-engine/docs/concepts/gke-enterprise-overview)
- [kubeconform](https://github.com/yannh/kubeconform): offline Kubernetes manifest validation
- [Kubernetes version skew policy](https://kubernetes.io/releases/version-skew-policy/)
- Next lesson: [C15-L37 – A production-style Kubernetes environment and readiness review](L37_A_Production_Style_Kubernetes_Environment_And_Readiness_Review.md)

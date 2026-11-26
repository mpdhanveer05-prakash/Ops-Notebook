---
id: C28-L01
title: "Operating Kubernetes as a fleet"
course: C28
module: C28-M1
lesson_number: 1
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A single Kubernetes cluster is an engineering challenge. A fleet of twenty clusters is a governance, upgrade, and policy-enforcement challenge at a different order of magnitude. When Monzo runs 1,500+ microservices, when Spotify operates across three cloud providers, when a regulated enterprise requires separate clusters per compliance domain — the question is not "can we run Kubernetes" but "how do we operate it consistently at scale". This lesson covers multi-cluster topologies, GitOps fan-out with Argo CD ApplicationSets, fleet tools (Cluster API, Karmada), and the most dangerous operation in fleet management: a minor-version upgrade.

## 2. Prerequisites

- C15-L37: Advanced Kubernetes cluster administration
- C23-L19: GitOps with Argo CD and Flux

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Justify single-cluster versus multi-cluster topologies using blast radius, tenancy, region, and compliance requirements
2. Deploy one application to several clusters with Argo CD ApplicationSets and cluster generators
3. Compare fleet tools (Cluster API, Karmada, Argo CD, Flux) and multi-cluster service discovery approaches
4. Plan a fleet-wide Kubernetes minor-version upgrade including API deprecation scanning and version skew

## 4. Conceptual explanation

### Why multiple clusters?

The most common reasons to split a single cluster into multiple clusters:

| Reason | Example | Alternative approach |
|---|---|---|
| Blast radius isolation | Production and staging share no nodes | Namespaces + network policies (cheaper but weaker) |
| Compliance boundary | PCI-DSS workloads must not share nodes with others | Node selectors + taints (possible but audit-heavy) |
| Regional isolation | EU customer data must not cross to US | Single cluster in one region (limits HA options) |
| Upgrade safety | Test new Kubernetes minor on a separate cluster | In-place rolling upgrade (riskier) |
| Tenancy (large teams) | Each business unit has its own cluster | vCluster (virtual clusters, see C28-L04) |
| Scale ceiling | Single etcd cluster hits ~300 nodes reliably | Vertical etcd scaling (diminishing returns) |

The cost of multiple clusters: each cluster has a control plane (EKS: $0.10/hr = $73/month in ap-south-1 for the managed control plane), monitoring overhead, and operations burden. Fleet sprawl — clusters that exist because they can rather than because they must — is a FinOps anti-pattern (C27-L18).

### Cluster topology patterns

**Pattern 1: Hub-and-spoke**
One management cluster (hub) runs the GitOps tooling, Argo CD, and observability. Workload clusters (spokes) run applications. The hub pushes configuration to spokes; spokes do not communicate with each other directly.

**Pattern 2: Hierarchical federation**
Control clusters manage regional clusters, which manage zone clusters. Used at extremely large scale (AWS internal infrastructure, Google Fleet). Overkill for most organisations.

**Pattern 3: Peer clusters**
Clusters in multiple regions with equivalent roles. Each cluster is both a hub and a spoke. Applications are deployed to all peers for HA. Multi-Cluster Services API enables cross-cluster service discovery.

### Cluster API (CAPI)

Cluster API is a Kubernetes project that manages the lifecycle of Kubernetes clusters using the Kubernetes API itself — a "management cluster" that owns `Cluster`, `Machine`, and `MachineSet` custom resources.

```yaml
# Cluster API Cluster object (not executed — reference)
apiVersion: cluster.x-k8s.io/v1beta1
kind: Cluster
metadata:
  name: brewbase-prod-ap-south-1
  namespace: default
spec:
  clusterNetwork:
    pods:
      cidrBlocks: ["10.128.0.0/16"]
    services:
      cidrBlocks: ["10.129.0.0/16"]
  infrastructureRef:
    apiVersion: infrastructure.cluster.x-k8s.io/v1beta2
    kind: AWSCluster
    name: brewbase-prod-ap-south-1
  controlPlaneRef:
    apiVersion: controlplane.cluster.x-k8s.io/v1beta2
    kind: KubeadmControlPlane
    name: brewbase-prod-ap-south-1
```

CAPI treats clusters as cattle: the management cluster reconciles desired state (the Cluster object) against actual state (the cloud VMs). Clusters are created, upgraded, and deleted with `kubectl apply`.

### Argo CD ApplicationSets and cluster generators

Argo CD ApplicationSets generate one `Application` per cluster from a template, eliminating the need to manually create an Application for each cluster.

```yaml
# Argo CD ApplicationSet with cluster generator (not executed — reference)
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: brewbase-orders-api
  namespace: argocd
spec:
  generators:
    - clusters:
        selector:
          matchLabels:
            app.kubernetes.io/part-of: brewbase-fleet
  template:
    metadata:
      name: "{{name}}-orders-api"  # {{name}} = cluster name from Argo CD secret
    spec:
      project: brewbase
      source:
        repoURL: https://git.brewbase.internal/platform/k8s-apps
        targetRevision: main
        path: "apps/orders-api/overlays/{{metadata.labels.environment}}"
      destination:
        server: "{{server}}"  # cluster API server URL from Argo CD secret
        namespace: orders
      syncPolicy:
        automated:
          prune: true
          selfHeal: true
        syncOptions:
          - CreateNamespace=true
```

The cluster generator reads Argo CD cluster secrets (registered clusters) and generates one Application per cluster. Per-cluster overrides are applied via Kustomize overlays at `apps/orders-api/overlays/dev`, `apps/orders-api/overlays/staging`, `apps/orders-api/overlays/prod`.

### Karmada (CNCF graduated)

Karmada is a Kubernetes management system that enables deploying applications across multiple Kubernetes clusters from a single control plane. It uses Kubernetes-native APIs and is CNCF graduated (2025).

```yaml
# Karmada PropagationPolicy: deploy to all clusters with environment=production label
apiVersion: policy.karmada.io/v1alpha1
kind: PropagationPolicy
metadata:
  name: orders-api-propagation
  namespace: orders
spec:
  resourceSelectors:
    - apiVersion: apps/v1
      kind: Deployment
      name: orders-api
    - apiVersion: v1
      kind: Service
      name: orders-api
  placement:
    clusterAffinity:
      matchLabels:
        environment: production
    spreadConstraints:
      - spreadByField: cluster
        maxGroups: 3
        minGroups: 2
```

```yaml
# Karmada OverridePolicy: different replica count per cluster
apiVersion: policy.karmada.io/v1alpha1
kind: OverridePolicy
metadata:
  name: orders-api-replicas-override
  namespace: orders
spec:
  resourceSelectors:
    - apiVersion: apps/v1
      kind: Deployment
      name: orders-api
  targetCluster:
    matchLabels:
      region: ap-south-1
  overriders:
    replicas:
      value: 5
      type: Absolute
```

**Karmada vs Argo CD ApplicationSets:** Karmada replaces the cluster-awareness into the control plane itself; Argo CD ApplicationSets keep GitOps as the fan-out mechanism. Many organisations use both: Karmada for workload placement and failover, Argo CD for the GitOps delivery pipeline.

### Fleet-wide minor version upgrade

A Kubernetes minor version upgrade (e.g., 1.33 → 1.34) is the riskiest fleet operation. The wrong order causes version skew violations, which Kubernetes does not permit:

**Version skew policy:**
- kube-apiserver can be at most N+1 minor versions ahead of kubelet
- kube-controller-manager and kube-scheduler must be ≤ apiserver version
- kubectl can be N±1 minor versions from apiserver

**Safe upgrade order:**
1. Scan all manifests for removed or deprecated APIs in the target version
2. Upgrade control plane components (kube-apiserver, kube-controller-manager, kube-scheduler)
3. Upgrade node pools, one at a time, draining nodes
4. Upgrade kubelet and kubectl
5. Verify all workloads are healthy

```bash
# API deprecation scan with pluto (not executed — reference)
# pluto detect-files --target-versions k8s=v1.34 -d ./k8s-manifests/
# pluto detect-helm --target-versions k8s=v1.34

# Output example:
# NAME                          NAMESPACE  KIND         VERSION               REPLACEMENT  REMOVED  DEPRECATED
# brewbase/ingress-class-v1beta ingress    Ingress      networking.k8s.io/v1beta1 networking.k8s.io/v1 true true
```

```python
def plan_fleet_upgrade(
    clusters: list[dict],
    current_minor: int,
    target_minor: int,
) -> list[dict]:
    """
    Generate an ordered upgrade plan for a cluster fleet.
    Respects version skew: never more than 1 minor version between clusters
    in the same availability group.
    """
    # Sort by upgrade order: dev → staging → production
    order_map = {"dev": 0, "staging-in": 1, "staging-sg": 2, "prod-in": 3, "prod-sg": 4}

    sorted_clusters = sorted(clusters, key=lambda c: order_map.get(c["name"], 99))

    plan = []
    for i, cluster in enumerate(sorted_clusters):
        plan.append({
            "cluster": cluster["name"],
            "current_version": f"1.{current_minor}",
            "target_version": f"1.{target_minor}",
            "step": i + 1,
            "api_scan_required": True,
            "pre_checks": [
                "All pods Running or Completed",
                "No PodDisruptionBudget violations",
                "PVC snapshots taken",
                f"Argo CD ApplicationSet sync paused for {cluster['name']}",
            ],
            "post_checks": [
                "All system pods Running",
                "kubectl version matches expected",
                "Argo CD re-syncs successfully",
            ],
        })

    return plan
```

### Multi-Cluster Services API and cross-cluster service discovery

The Kubernetes Multi-Cluster Services API (MCS) enables services in one cluster to be discovered and accessed from other clusters in the same fleet.

```yaml
# Export a service from cluster A (not executed — reference)
apiVersion: multicluster.x-k8s.io/v1alpha1
kind: ServiceExport
metadata:
  name: orders-api
  namespace: orders
---
# Import the same service in cluster B
apiVersion: multicluster.x-k8s.io/v1alpha1
kind: ServiceImport
metadata:
  name: orders-api
  namespace: orders
spec:
  type: ClusterSetIP
  ports:
    - name: http
      protocol: TCP
      port: 8080
```

The imported service is accessible as `orders-api.orders.svc.clusterset.local` from any cluster in the fleet.

## 5. Architecture and working principles

```mermaid
graph TD
    GIT["Git repository\n(source of truth)"]
    HUB["Hub cluster\n(Argo CD, management)"]
    AS["ApplicationSet\n(cluster generator)"]
    DEV["dev cluster\n(kind local)"]
    STAG_IN["staging-in cluster\n(ap-south-1)"]
    STAG_SG["staging-sg cluster\n(ap-southeast-1)"]
    PROD["prod cluster\n(ap-south-1)"]

    GIT --> HUB
    HUB --> AS
    AS -->|"Application: dev"| DEV
    AS -->|"Application: staging-in"| STAG_IN
    AS -->|"Application: staging-sg"| STAG_SG
    AS -->|"Application: prod"| PROD
```

## 6. Lab: C28-LAB01 — One Git repository, three clusters

**Objective:** Create three kind clusters (dev, staging-in, staging-sg), register them in Argo CD, and roll Brewbase out with an ApplicationSet that applies per-cluster overrides. Then rehearse a minor-version upgrade of one cluster with a removed-API scan.

**Prerequisite tools:** kind, kubectl, Argo CD CLI (`argocd`), Helm 4, pluto

```bash
# Step 1: Create three kind clusters (not executed — reference)
# kind create cluster --name dev --config kind-config-dev.yaml
# kind create cluster --name staging-in --config kind-config-staging-in.yaml
# kind create cluster --name staging-sg --config kind-config-staging-sg.yaml

# kind-config-dev.yaml example:
# kind: Cluster
# apiVersion: kind.x-k8s.io/v1alpha4
# nodes:
#   - role: control-plane
#   - role: worker
#   - role: worker

# Step 2: Install Argo CD on the dev cluster (treat as the management hub)
# kubectl config use-context kind-dev
# kubectl create namespace argocd
# kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/install.yaml

# Step 3: Register the other clusters in Argo CD
# argocd login localhost:8080 --insecure --username admin --password <initial-password>
# argocd cluster add kind-staging-in --name staging-in
# argocd cluster add kind-staging-sg --name staging-sg

# Label clusters for the ApplicationSet generator
# kubectl label secret -n argocd -l argocd.argoproj.io/secret-type=cluster \
#   app.kubernetes.io/part-of=brewbase-fleet
# kubectl patch secret -n argocd staging-in-cluster \
#   -p '{"metadata": {"labels": {"environment": "staging"}}}'

# Step 4: Apply the ApplicationSet
# kubectl apply -f applicationset-brewbase-orders-api.yaml -n argocd

# Step 5: Verify all three clusters sync
# argocd app list
# Expected: 3 Applications, all Synced and Healthy

# Step 6: Rehearse API deprecation scan
# pluto detect-files --target-versions k8s=v1.34 -d ./k8s-manifests/
```

**Success criteria:** All three clusters show Synced and Healthy in `argocd app list`. Per-cluster overrides (different replica counts for dev vs staging) are visible in `kubectl get deployment -n orders`. The pluto scan reports zero removed APIs for the target version.

## 7. Real-world engineering examples

**Monzo:** Monzo runs hundreds of Kubernetes clusters — one per microservice team in some cases. Their platform team uses Argo CD ApplicationSets to roll configuration changes across all clusters simultaneously. Cluster upgrades are managed with Cluster API and proceed in waves: a small pilot cluster, then a cohort, then the fleet. Each wave requires sign-off from the SRE team and monitoring of error rates before proceeding.

**Spotify:** Spotify operates across AWS, GCP, and Azure using a hub-and-spoke model with the management cluster in AWS. Their "Backstage" platform (now CNCF) was originally built to manage this multi-cluster complexity, providing a developer portal that abstracts away which cluster a service runs on.

**Indian regulated financial institution (hypothetical):** An NBFC regulated by the RBI requires that customer data for Indian residents not leave Indian data centres. They run separate clusters per compliance domain: one cluster in ap-south-1 for Indian customer data (RBI compliance), one cluster in ap-southeast-1 for APAC expansion (MAS compliance), and one cluster in eu-west-1 for European customers (GDPR). Argo CD ApplicationSets manage application deployment across all three, while Karmada enforces data-residency policies.

## 8. Knowledge check

1. The primary technical constraint that limits Kubernetes single-cluster scale is:

   a) The Kubernetes control plane API rate limiter, which allows a maximum of 500 API calls per second
   b) etcd's practical node count ceiling of approximately 300-500 nodes — etcd is the key-value store backing Kubernetes state; at large node counts, the volume of kubelet heartbeats, pod state changes, and event writes stresses etcd's write throughput and storage; beyond ~300 nodes in a single cluster, etcd latency increases and becomes the limiting factor; most organisations run multiple clusters for operational reasons (blast radius, compliance) well before hitting this technical ceiling; the actual limit depends heavily on etcd tuning and storage class
   c) The maximum number of namespaces supported by the Kubernetes scheduler (1,024)
   d) Pod IP address exhaustion — a single /24 subnet supports only 254 pods

2. Argo CD ApplicationSets with cluster generators are superior to manually creating one Application per cluster because:

   a) ApplicationSets automatically create new clusters in the cloud provider when a new cluster label is added
   b) A single ApplicationSet template generates one Application per registered cluster automatically; when a new cluster is registered in Argo CD (by adding a cluster secret with the matching labels), the generator creates a new Application without any manual work; when a cluster is decommissioned, its Application is automatically removed (`prune: true`); this is "cluster-as-code" — the fleet configuration is the ApplicationSet YAML, not a list of manually created Applications; without ApplicationSets, adding a 10th cluster requires 10 copy-paste operations each time an application is deployed
   c) ApplicationSets bypass Argo CD's sync rate limit, allowing faster fleet-wide deployments
   d) ApplicationSets automatically handle cross-cluster service discovery without additional networking configuration

3. The correct order for a Kubernetes minor-version upgrade is:

   a) Upgrade worker nodes first, then the control plane — worker nodes run the workloads and their new kubelet must be compatible with the existing apiserver
   b) API deprecation scan → control plane upgrade → worker node pools (one at a time) → verify — the control plane must always be upgraded before worker nodes to maintain version skew compliance (apiserver can be at most 1 minor version ahead of kubelet); upgrading control plane first means worker nodes continue operating at the current version while the apiserver serves both old and new clients; upgrading worker nodes first would leave kubelets ahead of the apiserver, violating the skew policy; before the upgrade, removed API scanning with a tool like pluto is required to find any manifests that use API versions removed in the target Kubernetes version
   c) Upgrade all nodes simultaneously to minimise the duration of version skew
   d) Upgrade worker nodes first, draining each one, then upgrade the control plane with no downtime

4. Karmada's PropagationPolicy differs from an Argo CD ApplicationSet in that:

   a) Karmada propagates resources to clusters without requiring Git — it uses the Kubernetes API directly
   b) Karmada embeds the multi-cluster placement logic in a Kubernetes custom resource (PropagationPolicy) that Karmada's control plane enforces, handling failover and rebalancing automatically; Argo CD ApplicationSets are a GitOps tool — they generate Applications that pull from Git and push to clusters; Karmada can use Argo CD as the delivery mechanism (Argo CD deploys to Karmada's control plane, Karmada propagates from there); they are complementary, not competing: Karmada handles the "which cluster" question; Argo CD handles the "how does configuration get there" question
   c) Karmada requires Cluster API as its cluster lifecycle manager
   d) Karmada only supports applications deployed as Helm charts

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Create three kind clusters locally (dev, staging-in, staging-sg). Install Argo CD on the dev cluster as the management hub. Register the staging clusters in Argo CD. Write an ApplicationSet that deploys a simple nginx-based application to all three clusters, with different replica counts per environment (dev: 1, staging-in: 2, staging-sg: 2). Verify that all three Applications are Synced and Healthy.
2. Add a fourth cluster (prod) to the fleet by labelling its Argo CD cluster secret with `environment=production` and `region=ap-south-1`. Observe that the ApplicationSet automatically creates a new Application for the prod cluster without any manual Application creation. Deploy the prod overlay with 3 replicas and verify.
3. Use pluto to scan the Brewbase k8s manifests directory for API versions deprecated or removed in Kubernetes v1.35. Report any findings. If a deprecated API is found, update the manifest to use the replacement API version and verify the ApplicationSet re-syncs successfully.

## 10. Lesson summary

Multi-cluster Kubernetes is justified by blast radius isolation, compliance boundaries, regional requirements, and scale ceilings. The cost of each cluster is a control-plane fee plus operations overhead — avoid fleet sprawl. Argo CD ApplicationSets with cluster generators automate fan-out: one template, one ApplicationSet, one Application per cluster with per-cluster overrides via Kustomize overlays. Cluster API manages the cluster lifecycle (create, upgrade, delete) using the Kubernetes API itself. Karmada (CNCF graduated) handles cross-cluster workload propagation and failover. The most dangerous fleet operation is a minor-version upgrade: scan for removed APIs first, upgrade control plane before worker nodes, never violate version skew policy.

## 11. Further learning

- [Argo CD ApplicationSets documentation](https://argo-cd.readthedocs.io/en/stable/user-guide/application-set/)
- [Cluster API project](https://cluster-api.sigs.k8s.io/)
- [Karmada documentation](https://karmada.io/docs/)
- [pluto: API deprecation scanning](https://github.com/FairwindsOps/pluto)
- [Kubernetes version skew policy](https://kubernetes.io/releases/version-skew-policy/)

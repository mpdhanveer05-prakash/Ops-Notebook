---
id: C20-L14
title: "Multi-cluster management and federation"
course: C20
module: C20-M5
lesson_number: 14
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A fleet of Kubernetes clusters without a control plane is a maintenance burden: each cluster must be updated individually, workloads are scheduled manually, and failover is manual. This lesson installs Karmada — a Kubernetes federation control plane that graduated in the CNCF in 2026 — and uses it to propagate Brewbase across two member clusters, enforce per-cluster overrides, and demonstrate automatic rescheduling when a member cluster fails.

## 2. Prerequisites

- C20-L13: Portability layers and their limits

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare fleet management patterns: GitOps fan-out, federation control planes, Cluster API, and vendor hybrid control planes
2. Install Karmada and propagate Brewbase to member clusters with propagation and override policies
3. Simulate a member cluster failure and verify workload rescheduling
4. Explain multi-cluster service discovery and when a service mesh is needed across clusters

## 4. Conceptual explanation

### Fleet management patterns

| Pattern | How it works | Best for |
|---|---|---|
| **GitOps fan-out** (ArgoCD ApplicationSets) | Each cluster has an Argo CD Agent; the control plane pushes manifests to all clusters via git | Homogeneous clusters, independent failure domains |
| **Federation control plane** (Karmada, Admiral) | A central API server accepts Kubernetes resources and distributes them to member clusters via propagation policies | Heterogeneous clusters, active-active workloads, automatic failover |
| **Cluster API** | Kubernetes-native cluster lifecycle management; treats clusters as CRDs | Cluster provisioning and upgrades, not workload scheduling |
| **Vendor hybrid control planes** | Azure Arc, Google Fleet Management (formerly Anthos Config Management), AWS ECS Anywhere | Integrating on-premises or other-cloud clusters into a provider's managed control plane |

### Karmada architecture

Karmada uses a standard Kubernetes API server as its control plane. Users submit Kubernetes resources to the Karmada control plane (not directly to member clusters). Karmada then:

1. Receives the resource (e.g., a Deployment)
2. Matches it against **PropagationPolicies** that specify which clusters to target
3. Optionally applies **OverridePolicies** that patch the resource per cluster (different replicas, different images, different annotations)
4. Pushes the final manifest to each member cluster's kube-apiserver

**Key resources:**
- `PropagationPolicy`: Defines which namespaced resources go to which clusters
- `ClusterPropagationPolicy`: Same but for cluster-scoped resources
- `OverridePolicy`: Per-cluster patches applied before propagation
- `ResourceBinding` / `ClusterResourceBinding`: Karmada's internal tracking objects (rarely interacted with directly)

### Failover with Karmada

Karmada monitors member cluster health. When a cluster becomes unreachable, workloads with a `Failover` behavior are rescheduled to available clusters:

```yaml
apiVersion: policy.karmada.io/v1alpha1
kind: PropagationPolicy
metadata:
  name: brewbase-web
  namespace: brewbase
spec:
  resourceSelectors:
    - apiVersion: apps/v1
      kind: Deployment
      name: web
  placement:
    clusterAffinity:
      clusterNames: [cluster-aws, cluster-gcp]
    replicaScheduling:
      replicaSchedulingType: Divided
      replicaDivisionPreference: Weighted
      weightPreference:
        staticWeightList:
          - targetCluster:
              clusterNames: [cluster-aws]
            weight: 1
          - targetCluster:
              clusterNames: [cluster-gcp]
            weight: 1
  failover:
    application:
      decisionConditions:
        tolerationSeconds: 60
      purgeMode: Immediately
      gracePeriodSeconds: 10
```

### Multi-cluster service discovery

**Problem:** A pod in `cluster-aws` cannot reach a service in `cluster-gcp` by its Kubernetes DNS name (`orders-api.brewbase.svc.cluster.local`) — DNS names are cluster-local.

**Solutions:**
| Approach | Mechanism | When to use |
|---|---|---|
| **Multi-Cluster Services API** (MCS) | ServiceExport + ServiceImport CRDs; a cluster registers a service as exported and another imports it | Same provider, low latency links, no service mesh |
| **Service mesh** (Istio, Linkerd) | Service mesh spans clusters; mTLS between sidecars handles cross-cluster routing | Zero-trust mTLS, traffic management (canary, retries), observability across clusters |
| **Karmada ServiceExport** | Karmada distributes ServiceExport objects; integrated with the MCS API | When already using Karmada |
| **DNS with external load balancer** | Service fronted by a DNS name pointing to an external load balancer that routes to either cluster | Simpler than MCS but no Kubernetes-native service discovery |

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "Karmada control plane"
        KARMADA[Karmada API Server\n+ etcd]
        PP[PropagationPolicy:\nboth clusters, divided]
        OP_AWS[OverridePolicy:\ncluster-aws: image=ecr.../web:1.0]
        OP_GCP[OverridePolicy:\ncluster-gcp: image=gcr.io/web:1.0]
    end

    subgraph "Member: cluster-aws"
        AWS_WEB[web Deployment\n2 replicas]
        AWS_SVC[web Service]
    end

    subgraph "Member: cluster-gcp"
        GCP_WEB[web Deployment\n2 replicas]
        GCP_SVC[web Service]
    end

    subgraph "Failover"
        FAIL[cluster-aws offline\n> 60 seconds]
        RESCHEDULE[Karmada reschedules\nweb to cluster-gcp\n4 replicas]
    end

    KARMADA --> PP
    PP --> AWS_WEB
    PP --> GCP_WEB
    OP_AWS --> AWS_WEB
    OP_GCP --> GCP_WEB
    FAIL -->|triggers| RESCHEDULE
    RESCHEDULE --> GCP_WEB

    style KARMADA fill:#4285f4,color:#fff
    style FAIL fill:#ea4335,color:#fff
    style RESCHEDULE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The GitOps fleet that couldn't failover:** A startup ran a fleet of 8 clusters across 3 clouds with ArgoCD ApplicationSets. Each cluster was independent. When one cluster failed, the team had to: (1) update the DNS record manually, (2) scale up replicas on a healthy cluster, (3) update the ApplicationSet to skip the failed cluster. This took 20 minutes. After adopting Karmada with failover policies, automatic rescheduling took 90 seconds. The tradeoff: Karmada added operational complexity (the control plane itself must be highly available).

**The override policy that broke production:** A team at a logistics company used Karmada override policies to inject different environment variables per cluster (`AWS_REGION=us-east-1` vs `GCP_REGION=europe-west1`). An engineer edited the override policy directly in Karmada instead of through the gitops repo. The gitops repo sync overwrote the manual change 10 minutes later, reverting the config. Result: the GCP cluster received the AWS region config and started misbehaving. Lesson: Karmada control plane resources should be managed through GitOps, not edited directly.

**The service mesh that wasn't needed:** A platform team considered deploying Istio across two clusters for cross-cluster service discovery. After evaluating their requirements, they found that only 2 of their 15 microservices needed to call services in the other cluster. The other 13 were cluster-local. They deployed the Multi-Cluster Services API (MCS) instead, which handled the 2 cross-cluster services without the full operational overhead of a multi-cluster Istio mesh.

## 7. Technical demonstration

```bash
# Install Karmada on a kind cluster (control plane)
kubectl karmada-operator init \
  --kubeconfig ~/.kube/config \
  --context kind-karmada-host

# Or install with Helm
helm repo add karmada-charts https://raw.githubusercontent.com/karmada-io/karmada/master/charts
helm install karmada karmada-charts/karmada \
  --namespace karmada-system --create-namespace

# Create member clusters
kind create cluster --name cluster-aws
kind create cluster --name cluster-gcp

# Join member clusters to Karmada
kubectl karmada join cluster-aws \
  --kubeconfig=~/.kube/config \
  --karmada-context=karmada \
  --cluster-kubeconfig=~/.kube/config \
  --cluster-context=kind-cluster-aws

kubectl karmada join cluster-gcp \
  --kubeconfig=~/.kube/config \
  --karmada-context=karmada \
  --cluster-kubeconfig=~/.kube/config \
  --cluster-context=kind-cluster-gcp

# Verify cluster registration
kubectl --context karmada get clusters

# --- Deploy Brewbase via Karmada ---
# Submit to Karmada control plane (not directly to member clusters)
kubectl --context karmada apply -f labs/LAB14_fleet/k8s/brewbase/

# Create PropagationPolicy
kubectl --context karmada apply -f - << 'EOF'
apiVersion: policy.karmada.io/v1alpha1
kind: PropagationPolicy
metadata:
  name: brewbase-web
  namespace: brewbase
spec:
  resourceSelectors:
    - apiVersion: apps/v1
      kind: Deployment
      name: web
  placement:
    clusterAffinity:
      clusterNames: [cluster-aws, cluster-gcp]
    replicaScheduling:
      replicaSchedulingType: Divided
      replicaDivisionPreference: Weighted
      weightPreference:
        staticWeightList:
          - targetCluster: {clusterNames: [cluster-aws]}
            weight: 1
          - targetCluster: {clusterNames: [cluster-gcp]}
            weight: 1
  failover:
    application:
      decisionConditions:
        tolerationSeconds: 60
      purgeMode: Immediately
EOF

# Create OverridePolicy for different image registries
kubectl --context karmada apply -f - << 'EOF'
apiVersion: policy.karmada.io/v1alpha1
kind: OverridePolicy
metadata:
  name: brewbase-web-aws
  namespace: brewbase
spec:
  resourceSelectors:
    - apiVersion: apps/v1
      kind: Deployment
      name: web
  targetCluster:
    clusterNames: [cluster-aws]
  overriders:
    imageOverrider:
      - component: Repository
        operator: replace
        value: "123456789.dkr.ecr.us-east-1.amazonaws.com"
EOF

# --- Verify workloads on both clusters ---
kubectl --context kind-cluster-aws get pods -n brewbase
kubectl --context kind-cluster-gcp get pods -n brewbase

# --- Simulate cluster failure ---
echo "Stopping cluster-aws control plane..."
docker stop cluster-aws-control-plane  # kind cluster

# Watch rescheduling (wait ~90 seconds for failover)
watch kubectl --context kind-cluster-gcp get pods -n brewbase
# web replicas should increase from 2 to 4

# --- Measure failover time ---
START=$(date +%s)
# ... wait until all pods are Running on cluster-gcp ...
END=$(date +%s)
echo "Failover time: $((END - START)) seconds"
```

## 8. Hands-on lab

See [labs/LAB14_fleet/README.md](../labs/LAB14_fleet/README.md).

**Goal:** Create a Karmada control plane on kind, join two member clusters, propagate the web and orders-api Deployments with divided replica scheduling, apply per-cluster image registry overrides, stop one member cluster, observe failover, and measure the failover time.

**Success criteria:**
- Both member clusters show `Ready` in `kubectl get clusters`
- Brewbase web Deployment running on both clusters (2 replicas each = 4 total)
- After stopping one cluster, all 4 replicas are scheduled on the surviving cluster within 90 seconds
- Measured failover time documented
- Written comparison of Karmada propagation vs. ApplicationSet fan-out for this workload

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Submitting manifests directly to member clusters | Karmada overwrites with its view on next sync | Always submit through the Karmada API server |
| OverridePolicy not matching | Member cluster gets the unpatched manifest | Check `targetCluster` selector and `resourceSelectors` match the resource |
| Failover toleration too short | Cluster removed from fleet during a network blip | Set `tolerationSeconds` >= 60; short values cause false failovers |
| Karmada control plane on a member cluster | Control plane fails when that cluster fails | Host Karmada on a separate cluster or use a managed HA etcd |

## 10. Best practices

1. **Manage Karmada resources through GitOps** — direct edits to the Karmada API are overwritten by the next sync; all PropagationPolicies and OverridePolicies belong in git.
2. **Host the Karmada control plane separately from member clusters** — a Karmada control plane on a member cluster loses its control plane when that cluster fails, defeating the purpose.
3. **Set `tolerationSeconds` to at least 60** — short failover tolerations trigger rescheduling during transient network blips; 60–120 seconds is a balanced default.
4. **Test failover before you need it** — run a scheduled member cluster shutdown drill; verify workload rescheduling and DNS failover work together.
5. **Use MCS or a service mesh for cross-cluster service discovery** — Kubernetes DNS names are cluster-local; cross-cluster calls need explicit handling.

## 11. Knowledge check

1. The key difference between GitOps fan-out (ApplicationSets) and a federation control plane (Karmada) is:
   a) GitOps fan-out requires a Kubernetes cluster; Karmada does not
   b) Karmada provides automatic workload rescheduling on cluster failure; GitOps fan-out requires manual intervention to reschedule
   c) GitOps fan-out supports more cluster types than Karmada
   d) Karmada only works with clusters from the same provider

2. In Karmada, a user who wants Brewbase to run on both cluster-aws and cluster-gcp should:
   a) Deploy Brewbase directly to each member cluster using `kubectl --context`
   b) Submit Brewbase Deployments to the Karmada API server and create a PropagationPolicy targeting both clusters
   c) Create separate Karmada installations, one per member cluster
   d) Use Cluster API to provision both clusters, then deploy Brewbase with helm

3. A Karmada OverridePolicy is used to:
   a) Prevent certain resources from being propagated to specific clusters
   b) Apply cluster-specific patches (different replicas, images, annotations) to a resource before it is propagated to that cluster
   c) Override the PropagationPolicy's cluster selection
   d) Force all clusters to use the same image, regardless of their registry

4. Cross-cluster service discovery without a service mesh can be achieved with:
   a) Kubernetes DNS — services are automatically discoverable across clusters
   b) The Multi-Cluster Services API (ServiceExport/ServiceImport CRDs)
   c) Adding the other cluster's DNS server as a forwarder
   d) Duplicating the service manifest in every cluster

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the Karmada PropagationPolicy and OverridePolicies for the full Brewbase stack (web, orders-api, inventory-api, postgres StatefulSet). The web tier should be divided equally; orders-api should run on cluster-aws only (compliance requirement); postgres should run on cluster-aws only (data residency).
2. Research Karmada's current release status and CNCF graduation date. What features were added between Karmada 1.8 (pre-graduation) and the current release? Which features are marked as experimental vs. stable?
3. Write a comparison of Karmada vs. ArgoCD ApplicationSets for managing a fleet of 10 clusters across 3 clouds. For each approach, evaluate: failover automation, operational complexity, support for heterogeneous clusters, and community support.

## 13. Lesson summary

Multi-cluster fleet management requires a control plane above the clusters themselves. GitOps fan-out (ApplicationSets) provides independent cluster management with no automatic failover; Karmada provides a central API server with propagation policies, per-cluster override policies, and automatic workload rescheduling on cluster failure. Users submit resources to the Karmada API server; Karmada propagates them to member clusters. Never submit directly to member clusters — Karmada will overwrite the change. Set failover toleration seconds to 60 or more to avoid false failovers during transient network issues. Cross-cluster service discovery requires the Multi-Cluster Services API or a service mesh — Kubernetes DNS names are cluster-local. Host Karmada on a separate cluster, not a member.

## 14. Further learning

- [Karmada documentation](https://karmada.io/docs/) — PropagationPolicy, OverridePolicy, failover
- [Multi-Cluster Services API spec](https://github.com/kubernetes-sigs/mcs-api) — ServiceExport and ServiceImport
- [ArgoCD ApplicationSets](https://argocd-applicationset.readthedocs.io/) — GitOps fan-out pattern
- [Azure Arc documentation](https://docs.microsoft.com/en-us/azure/azure-arc/) — vendor hybrid control plane
- [Google Fleet Management](https://cloud.google.com/anthos/fleet-management/docs) — GCP's fleet management approach
- [Cluster API documentation](https://cluster-api.sigs.k8s.io/) — Kubernetes-native cluster lifecycle management

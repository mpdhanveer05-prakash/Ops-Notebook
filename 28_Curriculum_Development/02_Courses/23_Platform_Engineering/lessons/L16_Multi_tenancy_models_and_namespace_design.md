---
id: C23-L16
title: "Multi-tenancy models and namespace design"
course: C23
module: C23-M5
lesson_number: 16
status: draft
validated_on: null
level: specialist
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

A platform that serves multiple teams on one Kubernetes cluster must answer one question before writing any YAML: how isolated do tenants need to be? This lesson compares namespace-per-team, namespace-per-environment, and namespace-per-service models, and shows how to implement the Brewbase multi-tenant design with RBAC, ResourceQuota, and NetworkPolicy.

## 2. Prerequisites

- C23-L05: The software catalog and ownership model
- C15-L14: Kubernetes RBAC

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare namespace-per-team, namespace-per-environment, and namespace-per-service models
2. Design a namespace hierarchy for the Brewbase platform
3. Implement tenant isolation with RBAC, ResourceQuota, and NetworkPolicy
4. Explain the noisy neighbour problem and how quotas mitigate it

## 4. Conceptual explanation

### Three namespace models

| Model | Structure | Isolation | Operational cost |
|---|---|---|---|
| **Namespace-per-team** | One namespace per engineering team | Low — all team services share one namespace | Low — one set of RBAC/quota per team |
| **Namespace-per-environment** | `brewbase-dev`, `brewbase-staging`, `brewbase-prod` | Medium — teams separated by environment | Medium — one set per environment |
| **Namespace-per-service** | One namespace per microservice | High — full workload isolation | High — N services × quota/RBAC/NetworkPolicy objects |

For Brewbase (small, growing, GCC context): **namespace-per-team + environment suffix**:
```
orders-team-dev
orders-team-prod
inventory-team-dev
inventory-team-prod
platform-system        # platform team internal workloads
brewbase-databases     # Crossplane-provisioned databases
```

This gives per-team RBAC isolation without the operational overhead of namespace-per-service.

### RBAC for namespace-per-team

```yaml
# rbac/orders-team-dev.yaml
apiVersion: v1
kind: Namespace
metadata:
  name: orders-team-dev
  labels:
    team: orders-team
    environment: dev
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: orders-team-developer
  namespace: orders-team-dev
rules:
  - apiGroups: [""]
    resources: [pods, services, configmaps, secrets]
    verbs: [get, list, watch]
  - apiGroups: ["apps"]
    resources: [deployments, replicasets]
    verbs: [get, list, watch, update, patch]
  - apiGroups: ["platform.brewbase.io"]
    resources: [brewbasedatabaseclaims, brewbasecacheclaims]
    verbs: [get, list, watch, create, delete]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: orders-team-developer-binding
  namespace: orders-team-dev
subjects:
  - kind: Group
    name: orders-team
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: Role
  name: orders-team-developer
  apiGroup: rbac.authorization.k8s.io
```

Teams can read their own pods and deployments, and create/delete their own infrastructure claims. They cannot modify production deployments (a separate `orders-team-prod` namespace has a stricter Role).

### ResourceQuota for noisy neighbour prevention

The noisy neighbour problem: one team's workload consumes cluster resources, starving other teams.

```yaml
# quotas/orders-team-dev-quota.yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: orders-team-dev-quota
  namespace: orders-team-dev
spec:
  hard:
    requests.cpu: "4"
    requests.memory: "8Gi"
    limits.cpu: "8"
    limits.memory: "16Gi"
    pods: "20"
    persistentvolumeclaims: "5"
    services: "10"
    platform.brewbase.io/brewbasedatabaseclaims: "3"  # max 3 databases per team
```

The last entry uses a custom resource quota for Crossplane claims — prevents teams from provisioning unlimited databases.

### LimitRange for per-pod defaults

Teams often forget to set resource requests. LimitRange provides defaults:

```yaml
# limits/orders-team-dev-limits.yaml
apiVersion: v1
kind: LimitRange
metadata:
  name: orders-team-dev-limits
  namespace: orders-team-dev
spec:
  limits:
    - type: Container
      default:
        cpu: 200m
        memory: 256Mi
      defaultRequest:
        cpu: 50m
        memory: 128Mi
      max:
        cpu: "2"
        memory: "4Gi"
```

Pods without resource requests get `50m/128Mi` by default. Pods that request more than `2 CPU / 4Gi` are rejected (must come from a ResourceQuota exception).

### NetworkPolicy for inter-team isolation

```yaml
# network/orders-team-dev-netpol.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: orders-team-dev-default-deny
  namespace: orders-team-dev
spec:
  podSelector: {}       # applies to all pods in namespace
  policyTypes: [Ingress, Egress]
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              team: orders-team   # allow ingress from own team namespaces
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: brewbase-ingress  # allow ingress controller
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              team: orders-team   # allow egress to own team namespaces
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: brewbase-databases  # allow DB connections
    - to: []
      ports:
        - port: 53   # allow DNS
          protocol: UDP
```

Teams' pods cannot reach other teams' pods by default. Cross-team communication requires a specific NetworkPolicy exception — which must be reviewed by the platform team.

## 5. Architecture and working principles

```mermaid
graph TD
    CLUSTER["kind cluster\n(brewbase-platform)"]
    ORDERS_DEV["orders-team-dev\n(RBAC: orders-team, Quota: 4CPU/8Gi)"]
    ORDERS_PROD["orders-team-prod\n(RBAC: orders-team strict, Quota: 8CPU/16Gi)"]
    INV_DEV["inventory-team-dev"]
    PLATFORM["platform-system\n(platform team only)"]
    DB["brewbase-databases\n(Crossplane-provisioned DBs)"]

    CLUSTER --> ORDERS_DEV & ORDERS_PROD & INV_DEV & PLATFORM & DB

    style PLATFORM fill:#1565c0,color:#fff
    style DB fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The quota that prevented a runaway job:** A Bengaluru GCC's developer accidentally created a Kubernetes Job with `parallelism: 1000`. Without quotas, 1000 pods would have been scheduled, consuming all cluster nodes. The ResourceQuota (`pods: 20`) caught it at admission time: "exceeded quota: pods." The developer was notified; the quota was correct. This was caught before it reached production.

**The namespace-per-service migration that took 6 months:** A European bank's platform team started with namespace-per-service (600 services = 600 namespaces). After 6 months, they had 600 sets of RBAC, ResourceQuota, NetworkPolicy, and LimitRange objects — 2,400+ objects to maintain. A namespace change required updates to 4 objects. They migrated to namespace-per-team (12 teams = 12 namespaces). The migration took 6 months and reduced object count by 90%.

**The noisy neighbour that caused an incident:** An inventory team's batch job consumed all available CPU on two nodes during a nightly run. The orders service, also scheduled on those nodes, was throttled so severely that its latency increased from 50ms to 2000ms. No requests were dropped (the pods didn't OOM-kill), so the incident was subtle. After the incident: ResourceQuotas added for all teams; CPU limits enforced with LimitRange defaults.

## 7. Technical demonstration

```bash
# Create Brewbase tenant namespaces
for TEAM in orders inventory worker frontend; do
  for ENV in dev prod; do
    kubectl create namespace ${TEAM}-team-${ENV} \
      --dry-run=client -o yaml | \
      kubectl apply -f -
    kubectl label namespace ${TEAM}-team-${ENV} \
      team=${TEAM}-team environment=${ENV}
  done
done

# Apply ResourceQuota to all dev namespaces
for TEAM in orders inventory worker frontend; do
  kubectl apply -f - <<EOF
apiVersion: v1
kind: ResourceQuota
metadata:
  name: ${TEAM}-team-dev-quota
  namespace: ${TEAM}-team-dev
spec:
  hard:
    requests.cpu: "4"
    requests.memory: "8Gi"
    limits.cpu: "8"
    limits.memory: "16Gi"
    pods: "20"
EOF
done

# Check quota usage
kubectl describe resourcequota -n orders-team-dev
```

## 8. Hands-on lab

**Lab C23-LAB16: Multi-tenant namespace design**

Design and implement the Brewbase multi-tenant namespace layout: namespaces for all 4 Brewbase teams, RBAC for developer and read-only roles, ResourceQuotas, LimitRanges, and NetworkPolicies.

**Success criteria:**
- Namespaces created with correct labels for team and environment
- RBAC: orders-team developers can create/delete `BrewbaseDatabaseClaims` in their namespace only
- ResourceQuota: a pod request exceeding the quota is rejected at admission
- LimitRange: a pod without resource requests gets default `50m/128Mi`
- NetworkPolicy: orders-team pod cannot reach inventory-team pod by default

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| No LimitRange in a namespace | Teams create pods without resource requests; unschedulable in tight clusters | Apply LimitRange with defaults to every team namespace |
| NetworkPolicy blocks DNS | Pods cannot resolve service names | Allow UDP/TCP port 53 egress in NetworkPolicy |
| ResourceQuota on custom resources not enforced | Teams provision unlimited Crossplane claims | Custom resource quotas require the custom resource group to be listed in the quota spec |

## 10. Best practices

1. **Labels are the control plane** — consistently label all namespaces (`team`, `environment`); NetworkPolicy, Kyverno policies, and monitoring all use namespace labels for selection.
2. **Apply LimitRange to every namespace** — namespaces without LimitRange allow unbounded pod resource requests; a rogue pod can consume all cluster resources.
3. **Quota custom resources** — add `platform.brewbase.io/brewbasedatabaseclaims: "N"` to ResourceQuotas; without it, teams can provision unlimited databases.
4. **Default-deny NetworkPolicy** — start with deny-all ingress and egress; add exceptions as needed; this is easier to audit than a list of allow rules.
5. **Namespace lifecycle automation** — when a team is offboarded, all their namespaces must be deleted; automate namespace lifecycle through the platform (create on team onboarding, delete on offboarding).

## 11. Knowledge check

1. The key advantage of namespace-per-team over namespace-per-service is:
   a) Namespace-per-team is required by Kubernetes
   b) The operational cost (number of RBAC, ResourceQuota, NetworkPolicy, LimitRange objects to maintain) grows with the number of teams rather than the number of services — with 10 teams and 100 services, namespace-per-team requires 10 quota objects vs 100 for namespace-per-service
   c) Namespace-per-service does not support ResourceQuota
   d) Namespace-per-team is more secure than namespace-per-service

2. A LimitRange with `defaultRequest.cpu: 50m` is valuable because:
   a) It prevents teams from requesting more than 50m CPU
   b) It provides default resource requests for pods that don't specify them — without defaults, unschedulable pods have no resource requests and may be placed on overloaded nodes; with defaults, the Kubernetes scheduler can correctly bin-pack pods
   c) It limits the cluster's total CPU usage to 50m
   d) It is required for ResourceQuota enforcement

3. A ResourceQuota entry `platform.brewbase.io/brewbasedatabaseclaims: "3"` enforces:
   a) A maximum of 3 Crossplane providers per namespace
   b) A limit of 3 BrewbaseDatabaseClaim resources in the namespace — when a team tries to create a 4th claim, Kubernetes rejects it at admission time, requiring the team to delete an existing claim or request a quota increase
   c) A 3-second timeout on database claim creation
   d) That only 3 teams can use the BrewbaseDatabase API

4. The noisy neighbour problem in a multi-tenant Kubernetes cluster refers to:
   a) Teams whose services generate too many log entries
   b) One tenant's workload consuming disproportionate cluster resources (CPU, memory, network), degrading performance for other tenants — mitigated by ResourceQuotas, LimitRanges, and PriorityClasses
   c) Teams that create too many Kubernetes services
   d) Pods that generate excessive Kubernetes API calls

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the full namespace hierarchy for a GCC with 8 engineering teams (each with dev, staging, and production environments), a platform team, a data platform team, and 3 shared infrastructure namespaces (databases, caches, messaging). How many namespaces? Write the naming convention. Write the label schema. Write one example ResourceQuota and one example LimitRange.
2. Write a Crossplane composition that provisions a new team namespace with RBAC, ResourceQuota, LimitRange, and NetworkPolicy in one operation. The team provides `name` (e.g., `orders-team`) and `environment` (e.g., `dev`). The composition creates all 4 Kubernetes objects. Test with `crossplane beta render`.
3. Research Kubernetes HierarchicalNamespaces (HNC, the `hnc-manager` controller). How does HNC extend the namespace model? Can ResourceQuotas, RBAC, and NetworkPolicies cascade from parent to child namespaces? What is the trade-off vs. maintaining individual namespace objects? Under what circumstances would HNC be a better choice than the namespace-per-team model for Brewbase?

## 13. Lesson summary

Multi-tenancy model selection determines operational cost: namespace-per-team (N objects × teams) vs. namespace-per-service (N objects × services). For Brewbase: namespace-per-team with environment suffixes balances isolation with operational simplicity. Each namespace gets RBAC (team-specific Role + RoleBinding), ResourceQuota (CPU, memory, pod count, custom resource count), LimitRange (default requests for teams that forget to set them), and default-deny NetworkPolicy (egress to own namespaces + DNS + databases only). The noisy neighbour problem is mitigated by ResourceQuota and LimitRange — without them, one team's runaway job can degrade the whole cluster.

## 14. Further learning

- [Kubernetes multi-tenancy](https://kubernetes.io/docs/concepts/security/multi-tenancy/) — official guide
- [HierarchicalNamespaces (HNC)](https://github.com/kubernetes-sigs/hierarchical-namespaces) — cascading namespace policies
- [Kyverno for multi-tenancy](https://kyverno.io/policies/multi-tenancy/) — policy examples

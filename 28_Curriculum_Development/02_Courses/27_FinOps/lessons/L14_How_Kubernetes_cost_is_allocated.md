---
id: C27-L14
title: "How Kubernetes cost is allocated"
course: C27
module: C27-M6
lesson_number: 14
status: draft
validated_on: null
level: intermediate
type: lab
estimated_minutes: 110
---

## 1. Lesson introduction

A Kubernetes cluster pools compute from multiple nodes. When ten services run on those nodes, the cluster cost cannot be split by IP address — the pods are fluid, moving between nodes. How do you tell the orders team that they spent $4,200 this month when their pods ran on shared nodes alongside five other teams' workloads? This lesson explains how OpenCost (not Kubecost — see DEP-37) allocates node cost to pods based on resource requests, actual usage, and idle cost, and how to integrate this with the FOCUS billing pipeline for a complete cloud cost picture.

> **DEP-37:** Kubecost was acquired by IBM and its open-source model changed. Use OpenCost, the CNCF-incubated project originally developed by Kubecost, instead. The Helm chart, API, and UI differ from Kubecost Enterprise.

## 2. Prerequisites

- C27-L13: Spot and preemptible capacity
- Familiarity with Kubernetes resource requests and limits (C18-L09)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how OpenCost allocates EC2 node cost to pods using CPU and memory requests
2. Distinguish request-based, usage-based, and weighted allocation and choose the right model
3. Install OpenCost and query the cost allocation API
4. Handle idle cost (node capacity not requested by any pod)

## 4. Conceptual explanation

### The Kubernetes cost allocation problem

When a Kubernetes cluster has 3 nodes (3 × m7g.xlarge at $139.50/month each = $418.50/month) and 5 teams' pods run on those nodes, how do you allocate the $418.50?

**The challenge:**
- Pods move between nodes (scheduling, eviction, rolling updates)
- Nodes run multiple pods simultaneously
- Node cost is fixed regardless of how many pods are on it
- Some node capacity is unallocated (idle)

**The allocation principle:** Allocate node cost to pods in proportion to the resources they request. A pod that requests 2 vCPU on a 4 vCPU node "owns" 50% of that node's cost for the time it runs there.

### Cost allocation formula

For a node with:
- Hourly cost: $C_{node}$
- Total allocatable CPU: $CPU_{total}$
- Total allocatable memory: $MEM_{total}$

For a pod with:
- CPU request: $cpu_{pod}$
- Memory request: $mem_{pod}$

**Pod's hourly cost from that node:**

```
cpu_weight = 0.5  # weight given to CPU (vs. memory)
mem_weight = 0.5

pod_cpu_cost_ratio  = cpu_pod  / cpu_total
pod_mem_cost_ratio  = mem_pod  / mem_total

pod_cost_per_hour = node_cost × (
    cpu_weight × pod_cpu_cost_ratio +
    mem_weight × pod_mem_cost_ratio
)
```

```python
def allocate_pod_cost(
    node_hourly_cost: float,
    node_cpu_cores: float,
    node_memory_gb: float,
    pod_cpu_request_cores: float,
    pod_memory_request_gb: float,
    cpu_weight: float = 0.5,
    mem_weight: float = 0.5,
) -> float:
    """Calculate hourly cost allocated to a pod based on resource requests."""
    cpu_ratio = pod_cpu_request_cores / node_cpu_cores
    mem_ratio = pod_memory_request_gb / node_memory_gb

    return node_hourly_cost * (cpu_weight * cpu_ratio + mem_weight * mem_ratio)

# Example: orders-api pod on m7g.xlarge (4 vCPU, 16 GB, $0.1528/hr)
orders_api_cost = allocate_pod_cost(
    node_hourly_cost=0.1528,
    node_cpu_cores=4,
    node_memory_gb=16,
    pod_cpu_request_cores=0.25,  # 250m
    pod_memory_request_gb=0.5,   # 512Mi
)
print(f"orders-api hourly cost: ${orders_api_cost:.6f}")
print(f"orders-api monthly cost: ${orders_api_cost * 730:.2f}")
```

### Request-based vs. usage-based allocation

**Request-based allocation (OpenCost default):** Allocate based on what pods request, not what they actually use.
- Pro: stable, predictable; teams know what they'll pay if they set requests correctly
- Pro: creates incentive to rightsize requests (over-requesting costs the team money)
- Con: a pod that requests 4 vCPU but uses 0.5 vCPU pays for 4 vCPU

**Usage-based allocation:** Allocate based on actual CPU/memory used.
- Pro: accurately reflects actual resource consumption
- Con: variable; a pod that gets throttled (CPU limit hit) pays less even though it's slow; creates incentive to NOT set limits (use as much as possible, since you pay for usage)
- Con: harder to implement (requires Prometheus metrics, not just API server data)

**OpenCost uses request-based allocation by default.** This is the FinOps recommendation because:
1. It creates the right incentive (rightsize requests → pay less)
2. It is deterministic and auditable
3. It works without Prometheus (uses only Kubernetes API server data)

### Idle cost

A node with 4 vCPU where the sum of all pod CPU requests is 1 vCPU has 75% idle CPU capacity. This idle capacity still costs money (the node is running). Who pays for it?

**Three approaches:**

1. **Allocate idle to namespace/team proportionally:** Teams that use more also pay more of the idle cost. Pro: team total = node cost exactly (no unallocated residual). Con: teams pay for capacity they didn't request.

2. **Assign idle to a "platform" cost centre:** The platform team owns idle cost and is responsible for bin-packing. Pro: clear accountability for idle; engineering teams pay only what they requested. Con: platform team's cost grows if other teams are inefficient requesters.

3. **Exclude idle from allocation:** Only pod costs are allocated; idle is a separate "unallocated" line. Pro: teams see only their own cost. Con: team totals don't sum to node total; unallocated cost grows with cluster inefficiency.

**OpenCost default:** Idle cost is broken into three parts:
- **Idle CPU cost** = (allocatable CPU - sum of pod CPU requests) × CPU cost rate
- **Idle memory cost** = (allocatable memory - sum of pod memory requests) × memory cost rate
- Assigned to a synthetic `__idle__` namespace

### OpenCost installation

```bash
# Install OpenCost (not executed — reference)
# OpenCost requires Prometheus for metrics storage

# Step 1: Install Prometheus (if not already running)
# helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
# helm install prometheus prometheus-community/prometheus \
#   --namespace monitoring --create-namespace

# Step 2: Install OpenCost
# helm repo add opencost https://opencost.github.io/opencost-helm-chart
# helm install opencost opencost/opencost \
#   --namespace opencost --create-namespace \
#   --set opencost.prometheus.external.url=http://prometheus-server.monitoring.svc.cluster.local

# Step 3: Access the OpenCost UI
# kubectl port-forward svc/opencost -n opencost 9090:9090
# Open http://localhost:9090
```

**OpenCost configuration for AWS pricing:**
```yaml
# values.yaml for OpenCost Helm chart
opencost:
  cloudProviderApiKey: ""  # Not required for AWS (uses public pricing API)
  customPricing:
    enabled: false  # Use cloud provider pricing API

  # AWS-specific configuration
  aws:
    region: "ap-south-1"

  # Prometheus configuration
  prometheus:
    external:
      enabled: true
      url: "http://prometheus-server.monitoring.svc.cluster.local"

  # Cost allocation window
  defaultCostWindow: "7d"  # Default time window for cost allocation views
```

### OpenCost API: programmatic cost allocation

```python
import requests
from datetime import datetime, timedelta

OPENCOST_URL = "http://opencost.opencost.svc.cluster.local:9090"  # internal

def get_namespace_costs(
    window: str = "7d",
    aggregate: str = "namespace",
) -> list[dict]:
    """
    Query OpenCost API for cost allocation by namespace.

    aggregate options: namespace, pod, label, deployment, service
    """
    response = requests.get(
        f"{OPENCOST_URL}/model/allocation",
        params={
            "window": window,
            "aggregate": aggregate,
            "step": "1d",  # daily aggregation
            "accumulate": True,
        },
        timeout=30,
    )
    response.raise_for_status()
    data = response.json()

    # Parse allocation results
    allocations = []
    for allocation_data in data.get("data", [{}]):
        for namespace, allocation in allocation_data.items():
            if namespace.startswith("__"):  # Skip __idle__, __unallocated__
                continue
            allocations.append({
                "namespace": namespace,
                "cpu_cost": allocation.get("cpuCost", 0),
                "memory_cost": allocation.get("ramCost", 0),
                "network_cost": allocation.get("networkCost", 0),
                "storage_cost": allocation.get("pvCost", 0),
                "total_cost": allocation.get("totalCost", 0),
                "cpu_requests": allocation.get("cpuCoreRequestAverage", 0),
                "memory_requests_gb": allocation.get("ramByteRequestAverage", 0) / 1e9,
                "efficiency": allocation.get("cpuEfficiency", 0),
            })

    return sorted(allocations, key=lambda x: x["total_cost"], reverse=True)

costs = get_namespace_costs(window="30d", aggregate="namespace")
for c in costs:
    print(f"{c['namespace']:20s}: ${c['total_cost']:,.2f}  "
          f"CPU eff: {c['efficiency']*100:.0f}%")
```

### Integrating OpenCost with FOCUS billing

OpenCost provides Kubernetes-level allocation (which team's pods cost what), but the cloud provider bill (FOCUS) provides the total node cost. These two must reconcile.

```python
def reconcile_opencost_with_focus(
    opencost_namespace_costs: list[dict],
    focus_cluster_cost: float,
) -> dict:
    """
    Reconcile OpenCost namespace allocations with FOCUS cluster cost.
    OpenCost may undercount due to system pods, ephemeral storage, etc.
    """
    opencost_total = sum(c['total_cost'] for c in opencost_namespace_costs)
    unreconciled = focus_cluster_cost - opencost_total

    if unreconciled < 0:
        raise ValueError(
            f"OpenCost total (${opencost_total:,.2f}) exceeds FOCUS cost "
            f"(${focus_cluster_cost:,.2f}) — check for double counting"
        )

    reconciliation_pct = opencost_total / focus_cluster_cost * 100

    return {
        "focus_cluster_cost": focus_cluster_cost,
        "opencost_allocated": opencost_total,
        "unreconciled": unreconciled,
        "reconciliation_pct": reconciliation_pct,
        "namespace_costs": opencost_namespace_costs,
        "note": (
            "Unreconciled cost includes: system namespace pods, "
            "cloud provider taxes, EBS volumes, data transfer"
        ),
    }
```

## 5. Architecture and working principles

```mermaid
graph TD
    NODES["EKS nodes\n(EC2 cost from FOCUS)"]
    API_SERVER["Kubernetes API server\n(pod resource requests)"]
    PROM["Prometheus\n(actual CPU/mem usage)"]
    OPENCOST["OpenCost\n(request-based allocation)"]
    API["OpenCost API\n(namespace/pod/label costs)"]
    FOCUS["FOCUS billing\n(node total cost)"]
    RECONCILE["Reconciliation\n(OpenCost + FOCUS)"]
    REPORT["Team cost report\n(Kubernetes + other cloud)"]

    NODES --> FOCUS
    API_SERVER --> OPENCOST
    PROM --> OPENCOST
    OPENCOST --> API
    FOCUS --> RECONCILE
    API --> RECONCILE
    RECONCILE --> REPORT

    style OPENCOST fill:#e65100,color:#fff
    style RECONCILE fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Shopify's Kubernetes cost allocation:** Shopify uses a request-based allocation model across their production Kubernetes clusters. Each team sees their allocated cost daily in an internal dashboard. Teams with low CPU efficiency (high requests, low actual usage) are flagged with a "rightsize opportunity" label. The key incentive: over-requesting costs your team proportionally. A team that requests 4× more CPU than they use pays 4× more in Kubernetes cluster cost — this motivates accurate resource requests.

**Brewbase's OpenCost implementation:** When Brewbase first installed OpenCost, they discovered that the `analytics` namespace had 65% idle efficiency — pods were requesting 4 vCPU but using 0.4 vCPU average. The OpenCost data justified a VPA rightsizing campaign (from L09). After rightsizing, analytics namespace efficiency rose to 78% and their allocated cluster cost dropped from $3,200/month to $1,100/month — without any workload reduction. The freed capacity was used by the growing orders service without adding nodes.

## 7. Knowledge check

1. OpenCost uses request-based allocation (not usage-based) because:

   a) Kubernetes metrics API does not expose actual CPU usage, only requests
   b) Request-based allocation creates the correct engineering incentive: teams pay for the resources they claim, not just what they use; a pod with `cpu: "4"` request on a 4-core node occupies that node's full CPU capacity regardless of actual usage — no other pods can schedule there efficiently; charging for requests means teams are economically motivated to set accurate requests matching their actual p99 CPU needs; usage-based allocation would create the inverse incentive: request huge limits, use as much as you want, pay only for what you consume — this causes cluster overcommit, scheduling failures, and OOM kills when actual usage exceeds node capacity
   c) AWS charges EKS customers based on EC2 instance resource requests, not actual usage
   d) Usage-based allocation is not supported in CNCF projects for licensing reasons

2. Idle cost is assigned to `__idle__` in OpenCost because:

   a) Kubernetes reserves all idle capacity for the kube-system namespace
   b) Idle node capacity (allocatable CPU/memory not requested by any pod) has real cost — the node is running and being charged — but no pod requested it; assigning it to a `__idle__` namespace makes it visible and actionable: if `__idle__` is 40% of cluster cost, the cluster is severely under-utilised and node count should be reduced; the platform team is typically responsible for reducing idle cost through bin-packing recommendations, cluster scale-down during off-hours, and communicating rightsizing recommendations to teams; hiding idle cost in team allocations (proportional distribution) obscures the platform efficiency signal
   c) CNCF requires idle cost to be isolated to meet OpenCost's CNCF certification requirements
   d) Idle cost cannot be allocated to teams because it has no associated Kubernetes labels

3. The reconciliation between OpenCost and FOCUS billing is needed because:

   a) OpenCost charges different rates than AWS for EC2 nodes
   b) OpenCost allocates costs based on its model of pod resource requests and cloud pricing API data — this may differ from the actual FOCUS billing data because: OpenCost may not include all charge types (data transfer, EBS volumes, cluster management fee); the cloud pricing API OpenCost queries may not reflect negotiated rates (EDP, Savings Plans amortisation); FOCUS billing is the authoritative source of actual charges; reconciliation ensures that the team-level allocation adds up to the actual invoice, and surfaces any gap (which becomes "unallocated cluster overhead"); without reconciliation, team cost reports may show $80,000 of Kubernetes costs while the actual invoice shows $95,000
   c) OpenCost uses list pricing while FOCUS uses discounted pricing; they differ by definition
   d) AWS requires reconciliation reports for all EKS clusters under Enterprise Support

4. When a team's CPU efficiency in OpenCost is 15%, the correct action is:

   a) Reduce the team's CPU limit to 15% of their current limit
   b) Apply VPA recommendations to reduce CPU requests to match actual p99 usage — 15% efficiency means the team's pods are requesting approximately 6-7× more CPU than they actually use; at the allocation model of paying-for-requests, this team is paying 6-7× what they would pay with right-sized requests; VPA will recommend requests near the p99 usage level (e.g., from `cpu: "2"` to `cpu: "250m"`) with an appropriate buffer; applying these recommendations reduces the team's allocated cluster cost and frees the over-requested capacity for other teams or allows node count reduction; never reduce limits aggressively — only requests
   c) Purchase a Reserved Instance for the team's portion of the cluster
   d) Move the team's workloads to a dedicated node group to prevent interference with other teams

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Install OpenCost in a local Kubernetes cluster (kind). Deploy three sample workloads in separate namespaces with different resource requests (deliberately oversized). Query the OpenCost API to get cost allocation by namespace. Calculate the CPU efficiency for each namespace and identify which has the most rightsizing opportunity.
2. Implement the `reconcile_opencost_with_focus` function with a full pipeline: (a) query OpenCost API for 30-day namespace costs; (b) query FOCUS Parquet for 30-day EKS node cost (filter by `Tags_service = "eks-cluster-brewbase"`); (c) calculate reconciliation percentage; (d) distribute the unreconciled cost proportionally to namespaces; (e) output a final per-namespace cost table that sums to the FOCUS invoice total.
3. Research OpenCost's label-based allocation feature. How do you configure OpenCost to allocate costs by a custom Kubernetes label (e.g., `team`, `cost-centre`)? Write the OpenCost Helm values configuration to aggregate costs by the `team` label. What happens to cost from pods that do not have the `team` label?

## 9. Lesson summary

Kubernetes cost allocation uses resource requests as the allocation unit: a pod's share of a node's cost is proportional to its CPU and memory requests as a fraction of the node's allocatable capacity. OpenCost (CNCF-incubated, not Kubecost — DEP-37) implements request-based allocation, which creates the correct incentive for teams to rightsize their requests. Idle cost (capacity not requested by any pod) is tracked separately as `__idle__` and owned by the platform team as a bin-packing efficiency metric. OpenCost allocation must be reconciled with FOCUS billing to ensure team cost reports sum to the actual invoice. CPU efficiency below 30% is a strong rightsizing signal — investigate with VPA and Goldilocks.

## 10. Further learning

- [OpenCost documentation](https://www.opencost.io/docs/)
- [OpenCost GitHub (CNCF)](https://github.com/opencost/opencost)
- [OpenCost Helm chart](https://opencost.github.io/opencost-helm-chart/)
- [FinOps Foundation: Kubernetes Optimization](https://www.finops.org/projects/focus-kubernetes/)

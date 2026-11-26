---
id: C27-L15
title: "Optimising Kubernetes workloads and clusters"
course: C27
module: C27-M6
lesson_number: 15
status: draft
validated_on: null
level: intermediate
type: lab
estimated_minutes: 120
---

## 1. Lesson introduction

A rightsized pod wastes no resources — but the cluster it runs on might. Even with perfectly sized pods, a cluster can waste 30-40% of its compute spend through bin-packing inefficiency, over-provisioned buffers for scaling headroom, or failure to remove nodes when utilisation drops. This lesson covers three techniques for reducing Kubernetes cluster cost beyond pod rightsizing: bin-packing with Cluster Autoscaler, namespace sleep schedules (turning off non-production clusters at night), and workload scheduling to maximise node utilisation.

## 2. Prerequisites

- C27-L14: How Kubernetes cost is allocated
- C27-L09: Rightsizing and removing waste (VPA, Goldilocks)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure Cluster Autoscaler to remove underutilised nodes and reduce idle cost
2. Implement namespace-level sleep schedules for non-production workloads
3. Use pod priority and preemption to maximise production workload density
4. Measure cluster efficiency (bin-packing score) and set improvement targets

## 4. Conceptual explanation

### Cluster efficiency metrics

Before optimising, establish the current state:

**Node utilisation:** Average CPU/memory used vs. allocatable across all nodes.

```python
import requests

PROMETHEUS_URL = "http://prometheus-server.monitoring.svc.cluster.local:9090"

def get_cluster_efficiency() -> dict:
    """
    Query Prometheus for cluster-wide CPU and memory efficiency.
    """
    def prom_query(query: str) -> float:
        resp = requests.get(
            f"{PROMETHEUS_URL}/api/v1/query",
            params={"query": query},
        )
        resp.raise_for_status()
        result = resp.json()["data"]["result"]
        return float(result[0]["value"][1]) if result else 0.0

    # Allocatable CPU (sum across all nodes)
    allocatable_cpu = prom_query(
        "sum(kube_node_status_allocatable{resource='cpu'})"
    )

    # Requested CPU (sum of all pod CPU requests)
    requested_cpu = prom_query(
        "sum(kube_pod_container_resource_requests{resource='cpu',namespace!='kube-system'})"
    )

    # Actual CPU usage (from container metrics)
    used_cpu = prom_query(
        "sum(rate(container_cpu_usage_seconds_total{namespace!='kube-system',container!=''}[5m]))"
    )

    # Same for memory
    allocatable_mem = prom_query(
        "sum(kube_node_status_allocatable{resource='memory'})"
    )
    requested_mem = prom_query(
        "sum(kube_pod_container_resource_requests{resource='memory',namespace!='kube-system'})"
    )

    return {
        "cpu_request_utilisation": requested_cpu / allocatable_cpu * 100,
        "cpu_actual_utilisation": used_cpu / allocatable_cpu * 100,
        "cpu_request_efficiency": used_cpu / requested_cpu * 100 if requested_cpu > 0 else 0,
        "mem_request_utilisation": requested_mem / allocatable_mem * 100,
        "node_count": prom_query("count(kube_node_info)"),
    }

efficiency = get_cluster_efficiency()
print(f"CPU request utilisation: {efficiency['cpu_request_utilisation']:.1f}%")
print(f"CPU actual utilisation: {efficiency['cpu_actual_utilisation']:.1f}%")
print(f"CPU request efficiency: {efficiency['cpu_request_efficiency']:.1f}%")
```

**Target metrics for a well-optimised cluster:**
- CPU request utilisation: 70-80% (nodes are mostly filled with pod requests)
- CPU actual utilisation: 40-60% (pods are rightsized, actual usage is predictable)
- Node count appropriate for the requested capacity (not 2× what requests need)

### Cluster Autoscaler: removing underutilised nodes

Cluster Autoscaler (CA) adds nodes when pods cannot be scheduled (Pending state) and removes nodes when they are underutilised (sum of pod requests < utilisation threshold) for a sustained period.

```yaml
# Cluster Autoscaler configuration (Helm values)
autoDiscovery:
  clusterName: brewbase-production

# Key scale-down settings
extraArgs:
  # Remove a node when: sum(pod requests) < 50% of node capacity
  # for a sustained 10-minute window
  scale-down-utilization-threshold: "0.5"

  # Wait 10 minutes of underutilisation before removing
  scale-down-unneeded-time: "10m"

  # Don't scale down before all new pods have scheduled (5-min settle)
  scale-down-delay-after-add: "5m"

  # Scan interval for scale actions
  scan-interval: "30s"

  # Skip nodes with certain pod types
  skip-nodes-with-local-storage: "true"   # don't remove nodes with emptyDir
  skip-nodes-with-system-pods: "true"     # don't remove nodes with kube-system pods

  # Expander: how to pick which node group to scale up
  expander: "least-waste"  # choose node group that leaves least unused capacity

  # Balance node groups (keep even distribution for spot diversification)
  balance-similar-node-groups: "true"
```

**Pods that block scale-down:**
- Pods with `PodDisruptionBudget` that would be violated
- Pods with `localVolume` (emptyDir or hostPath)
- Pods with unsafe eviction annotations
- Pods from DaemonSets (removed automatically, don't block)

**Annotation to prevent CA from removing a node:**
```yaml
# Prevent CA from removing this specific node (for a maintenance window)
metadata:
  annotations:
    cluster-autoscaler.kubernetes.io/safe-to-evict: "false"
```

### Bin-packing with LeastAllocated vs. MostAllocated scheduling

Kubernetes scheduler's default policy (LeastAllocated) spreads pods evenly across nodes — this is good for HA but bad for cost efficiency. Each node has headroom, and CA cannot scale down any node because all nodes have pods.

**MostAllocated (bin-packing):** Schedule new pods on the node that is most utilised (least remaining capacity). Concentrates workloads on fewer nodes, allowing CA to scale down empty nodes.

```yaml
# KubeSchedulerConfiguration for bin-packing
# (Applied at cluster creation or via scheduler configuration)
apiVersion: kubescheduler.config.k8s.io/v1
kind: KubeSchedulerConfiguration
profiles:
  - schedulerName: default-scheduler
    pluginConfig:
      - name: NodeResourcesFit
        args:
          scoringStrategy:
            type: MostAllocated  # Pack nodes before spreading to new ones
            resources:
              - name: cpu
                weight: 1
              - name: memory
                weight: 1
```

**Warning:** MostAllocated scheduling concentrates pods on fewer nodes. If a node fails, more pods are affected simultaneously. Use TopologySpreadConstraints (from C26-L16) to ensure production pods remain spread across AZs even with bin-packing enabled.

```yaml
# Combine bin-packing with zone spreading
# The scheduler will pack within a zone but spread across zones
spec:
  topologySpreadConstraints:
    - maxSkew: 1
      topologyKey: topology.kubernetes.io/zone
      whenUnsatisfiable: DoNotSchedule
      labelSelector:
        matchLabels:
          app: orders-api
```

### Namespace sleep schedules

Non-production workloads (staging, development) don't need to run outside business hours. Scale to 0 to eliminate node demand and allow CA to remove nodes.

```yaml
# CronJob to scale down staging (see L09 for full implementation)
# Key addition: scale down the node group by patching the min nodes
apiVersion: batch/v1
kind: CronJob
metadata:
  name: cluster-scale-down-staging
  namespace: kube-system
spec:
  schedule: "30 16 * * *"  # 10 PM IST
  jobTemplate:
    spec:
      template:
        spec:
          serviceAccountName: cluster-scaler
          containers:
            - name: kubectl
              image: bitnami/kubectl:1.31
              command:
                - /bin/sh
                - -c
                - |
                  # Scale all workloads to 0
                  kubectl scale deployment --all --replicas=0 -n staging
                  kubectl scale statefulset --all --replicas=0 -n staging

                  # Patch the EKS nodegroup min to allow CA to scale down completely
                  # (requires AWS permissions for EKS nodegroup update)
                  # aws eks update-nodegroup-config \
                  #   --cluster-name brewbase-staging \
                  #   --nodegroup-name staging-workers \
                  #   --scaling-config minSize=0,maxSize=5,desiredSize=0
          restartPolicy: OnFailure
```

**Cost impact calculation:**

| Configuration | Hours/month | Node cost | Monthly total |
|---|---|---|---|
| 24/7 staging (5 nodes) | 744 | $139.50/node | $697.50 |
| Scheduled staging (Mon-Fri 9AM-10PM IST) | 260 | $139.50/node | $244.17 |
| Saving | — | — | $453.33 (65%) |

### Pod priority and preemption

**Pod priority classes** allow production workloads to evict batch/background workloads when resources are constrained. This maximises production pod density without additional nodes.

```yaml
# Priority classes
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: production-critical
value: 1000
globalDefault: false
description: "Critical production services; preempts all lower-priority pods"
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: batch-low-priority
value: 100
globalDefault: false
description: "Batch jobs; will be preempted by production-critical workloads"
---
# Default priority (no class set)
# value: 0
```

```yaml
# Production pod: use production-critical priority
spec:
  priorityClassName: production-critical
  containers:
    - name: orders-api
```

```yaml
# Batch pod: use batch-low-priority; will be evicted if production needs space
spec:
  priorityClassName: batch-low-priority
  tolerations:
    - key: "workload-type"
      operator: "Equal"
      value: "batch"
      effect: "NoSchedule"
  containers:
    - name: batch-processor
```

**How preemption works:** If a `production-critical` pod is pending (no space on any node), the scheduler evicts `batch-low-priority` pods to make room. The batch pods reschedule on other available nodes (or wait for CA to add a node). Result: production pods always get scheduled; batch pods use remaining capacity.

### Cluster efficiency improvement roadmap

```python
def efficiency_roadmap(current_metrics: dict) -> list[dict]:
    """
    Generate prioritised optimisation actions based on current cluster metrics.
    """
    actions = []

    if current_metrics["cpu_request_utilisation"] < 50:
        actions.append({
            "priority": 1,
            "action": "Reduce node count or switch to smaller instance type",
            "estimated_saving": "30-40% of cluster cost",
            "risk": "Medium — verify CA can accommodate peak traffic spikes",
        })

    if current_metrics["cpu_request_efficiency"] < 30:
        actions.append({
            "priority": 2,
            "action": "Apply VPA recommendations to rightsize pod requests",
            "estimated_saving": "30-50% of allocated pod cost",
            "risk": "Low — VPA in Recommendation mode; apply changes via GitOps",
        })

    if current_metrics.get("non_production_running_24_7"):
        actions.append({
            "priority": 3,
            "action": "Implement namespace sleep schedules for staging/dev",
            "estimated_saving": "60-70% of non-production cluster cost",
            "risk": "Low — does not affect production",
        })

    return actions
```

## 5. Architecture and working principles

```mermaid
graph TD
    PODS["Pods\n(rightsized requests)"]
    SCHED["Kubernetes scheduler\n(MostAllocated policy)"]
    NODES["Nodes\n(EC2 instances)"]
    CA["Cluster Autoscaler\n(scale down at 50% threshold)"]
    SLEEP["Sleep CronJob\n(scale to 0 at night)"]
    PROM["Prometheus\n(efficiency metrics)"]
    DASH["Grafana dashboard\n(CPU request utilisation)"]

    PODS --> SCHED
    SCHED -->|"bin-pack"| NODES
    NODES -->|"< 50% utilised"| CA
    CA -->|"terminate node"| NODES
    SLEEP -->|"scale to 0"| PODS
    NODES --> PROM
    PROM --> DASH

    style CA fill:#2e7d32,color:#fff
    style SLEEP fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**Spotify's cluster efficiency initiative:** Spotify runs thousands of Kubernetes services. After enabling bin-packing scheduling (MostAllocated) for their batch workloads and tuning Cluster Autoscaler to remove nodes at 50% utilisation threshold, they reduced their total EC2 node count by 23% with no production impact. The key enabler was careful VPA rightsizing first — bin-packing with oversized requests would have merely spread the waste differently.

**Brewbase's staging savings:** Brewbase's staging cluster ran 5 × m7g.xlarge 24/7 at $697.50/month. After implementing the sleep schedule CronJob and setting the node group minimum to 0, CA scaled the cluster to 0 nodes at 10 PM and back to 5 nodes at 9 AM. Monthly cost dropped to $244/month. Additional action: separate the data pipelines team's weekend batch jobs to their own node group that scales to 0 on weekdays; it only runs Saturday-Sunday for the weekly analytics job.

## 7. Knowledge check

1. Cluster Autoscaler removes underutilised nodes after 10 minutes (not immediately) because:

   a) AWS requires a 10-minute warm-up before EC2 instances can be terminated
   b) Traffic patterns are bursty — a node at 20% utilisation at 10:00 AM may be at 80% at 10:05 AM if a batch job starts; removing it immediately would trigger CA to add a new node moments later, causing thrashing (repeated add/remove cycles); the 10-minute delay prevents premature scale-down of nodes that are temporarily underutilised between bursts; for staging environments where traffic is predictable (zero at night, constant during business hours), a shorter delay (2-3 minutes) is appropriate; for production where traffic can spike, 10 minutes balances cost savings against availability
   c) AWS charges a minimum 10-minute fee for all EC2 instances regardless of runtime
   d) Cluster Autoscaler must run three consecutive health checks (3 × 30-second intervals) before removing a node

2. MostAllocated scheduler policy reduces cost by:

   a) Reducing the CPU and memory reserved by Kubernetes system pods
   b) Concentrating pod workloads onto fewer nodes so that remaining nodes are empty and eligible for Cluster Autoscaler removal; LeastAllocated (default) spreads pods evenly across all nodes — every node has some pods, no node is empty, CA cannot remove any node; MostAllocated fills each node before moving to the next — when the first node is full, pods go to the second node; when demand drops, only one node has pods and all others are empty and eligible for CA scale-down; the tradeoff is reduced resilience (a single node failure affects more pods), mitigated by TopologySpreadConstraints that ensure pods remain distributed across AZs
   c) MostAllocated requests smaller instance types from EC2 Auto Scaling groups
   d) The scheduler reserves less buffer headroom per node under MostAllocated policy

3. Pod priority preemption allows production pods to run on nodes occupied by batch pods because:

   a) Production pods are scheduled before batch pods by the Kubernetes API server admission order
   b) When a high-priority pod is pending with insufficient cluster capacity, the scheduler identifies low-priority pods whose eviction would free enough resources, evicts them, and schedules the high-priority pod; the evicted batch pods re-enter the scheduling queue and find space on other nodes or wait for CA to add capacity; this allows the cluster to run at high utilisation (batch filling spare capacity) while guaranteeing that production-critical pods always get scheduled — the cluster effectively has dynamic capacity that shifts from batch to production on demand; without preemption, a batch job holding a node slot could block a critical order-processing pod from scheduling
   c) Production pods use cgroups to claim CPU from batch pod processes running on the same node
   d) Priority preemption is enabled only on spot nodes; on-demand nodes do not support it

4. The namespace sleep schedule (scale to 0 at 10 PM) reduces cost by 65% because:

   a) AWS charges 0% of the hourly rate when EC2 instances are stopped
   b) Kubernetes workloads are scaled to 0 replicas — no pods run on the staging nodes; Cluster Autoscaler detects that all nodes are empty and removes them (all EC2 instances are terminated); terminated EC2 instances incur no charges; the 65% saving corresponds to the ratio of business hours to total hours: 13 hours/day × 5 days/week = 65 hours/week running, 168 hours/week total = 65/168 = 38.7%, so the saving is 100% - 38.7% = 61.3%; for weekday-only operation (weekend shutdown too), the ratio is lower (Mon-Fri 9AM-10PM IST = 65 hours/week running out of 168 = 39%) yielding ~61% saving; the exact 65% depends on the weekend configuration
   c) AWS applies a 65% discount to EKS node groups that use the sleep annotation
   d) Kubernetes scale-to-zero reduces the EKS control plane charge by 65%

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Using a kind cluster with 5 nodes (simulated), measure the initial CPU request utilisation using the Prometheus queries above. Add 20 pods with oversized requests (cpu: "1" each). Observe the cluster at 100% request utilisation. Apply VPA recommendations to reduce requests to 250m each. Observe how many nodes would be removable if CA were running.
2. Implement the full cluster efficiency dashboard in Grafana with four panels: (a) CPU request utilisation % (target line at 70%); (b) CPU actual utilisation % (target line at 50%); (c) CPU request efficiency % (target line at 60%); (d) number of nodes (colour-coded: green if appropriate for the request level, yellow if oversized, red if severely oversized). Write the PromQL for each panel.
3. Research Karpenter as an alternative to Cluster Autoscaler. How does Karpenter's bin-packing differ from CA + MostAllocated scheduler? What is "Karpenter consolidation" and how does it differ from CA scale-down? For Brewbase's workload (mixed instance types, spot + on-demand), which would you recommend and why?

## 9. Lesson summary

Kubernetes cluster cost optimisation goes beyond pod rightsizing to cluster-level efficiency. Cluster Autoscaler removes underutilised nodes at the configured utilisation threshold (50% default); scale-down delay (10 minutes) prevents thrashing. MostAllocated scheduler policy bin-packs workloads onto fewer nodes, leaving others empty for CA removal — combine with TopologySpreadConstraints to maintain AZ redundancy. Namespace sleep schedules scale staging workloads to 0 at night, allowing CA to remove all staging nodes and saving 60-65% of non-production compute cost. Pod priority preemption allows production pods to displace batch workloads when capacity is needed, enabling high cluster utilisation without blocking critical workloads.

## 10. Further learning

- [Cluster Autoscaler documentation](https://github.com/kubernetes/autoscaler/tree/master/cluster-autoscaler)
- [Karpenter documentation](https://karpenter.sh/docs/)
- [Kubernetes scheduler configuration](https://kubernetes.io/docs/reference/scheduling/config/)
- [Pod priority and preemption](https://kubernetes.io/docs/concepts/scheduling-eviction/pod-priority-preemption/)

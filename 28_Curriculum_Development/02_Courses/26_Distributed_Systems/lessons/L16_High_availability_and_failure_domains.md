---
id: C26-L16
title: "High availability and failure domains"
course: C26
module: C26-M4
lesson_number: 16
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 120
---

## 1. Lesson introduction

A service is highly available when it continues to serve requests despite the failure of individual components. High availability is not achieved by making individual components more reliable — it is achieved by making the system tolerant of failures through redundancy, geographic distribution, and controlled blast radius. This lesson teaches the vocabulary (failure domains, blast radius, active-active vs. active-passive), the Kubernetes mechanisms for distributing workloads (topology spread constraints, PodDisruptionBudgets), and the cell-based architecture pattern for large-scale HA.

## 2. Prerequisites

- C26-L04: Consensus, quorums and coordination
- C15-L14: Kubernetes Deployments and resource management
- C26-L03: Replication and consistency models

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define failure domain, blast radius, and explain how to reduce both
2. Configure TopologySpreadConstraints and PodAntiAffinity for zone-aware scheduling
3. Apply PodDisruptionBudgets to protect service availability during cluster maintenance
4. Describe cell-based architecture and when it is appropriate

## 4. Conceptual explanation

### Failure domains

A **failure domain** is a set of components that share a common failure mode — they all fail together if that common component fails. Examples:

| Failure domain | What fails together |
|---|---|
| Node failure | All pods scheduled on that node |
| Availability zone (AZ) failure | All nodes in that AZ; all AZ-scoped load balancers |
| Region failure | All AZs in that region; all regional services |
| Power zone failure | All racks sharing a power feed |
| Kubernetes control plane failure | API server unavailable; new pods cannot be scheduled |

The goal of HA design: ensure that no single failure domain failure causes complete service outage. If your 3 replicas all run on the same node, a node failure takes down all 3 — they are in the same failure domain.

**Blast radius** is the fraction of traffic or users affected when a component fails. Smaller blast radius = less impact per failure. Cell architecture (below) is specifically designed to minimise blast radius.

### Active-active vs. active-passive

**Active-active:** Multiple instances all serve traffic simultaneously. A failure reduces total capacity but does not cause an outage.

```
Active-active (3 instances, each handles 33%):
Normal: instance A (33%) + instance B (33%) + instance C (33%) = 100%
Failure: instance A fails → instance B (50%) + instance C (50%) = 100%
(assuming capacity headroom)
```

**Active-passive (hot standby):** One instance serves traffic; one or more standby instances are ready to take over but idle. On failure, the standby is promoted.

```
Active-passive:
Normal: instance A (100%) | instance B (standby, 0%)
Failure: instance A fails → instance B promoted → instance B (100%)
Outage duration: time for detection + promotion + health check
```

Active-active is preferred for stateless services (zero downtime on failure). Active-passive is used for stateful services where concurrent writes would cause conflicts (e.g., a primary database — see C26-L03 for Raft-based leader election).

### Kubernetes topology spread constraints

TopologySpreadConstraints ensure that pod replicas are distributed across failure domains (nodes, zones):

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders-api
  namespace: brewbase
spec:
  replicas: 6
  template:
    spec:
      topologySpreadConstraints:
        # Spread across availability zones (at most 2 replicas per zone)
        - maxSkew: 1
          topologyKey: topology.kubernetes.io/zone
          whenUnsatisfiable: DoNotSchedule
          labelSelector:
            matchLabels:
              app: orders-api

        # Spread across nodes (at most 2 replicas per node)
        - maxSkew: 1
          topologyKey: kubernetes.io/hostname
          whenUnsatisfiable: DoNotSchedule
          labelSelector:
            matchLabels:
              app: orders-api
```

`maxSkew: 1` means: the difference in pod count between the zone with the most pods and the zone with the fewest must be at most 1. For 6 replicas across 3 zones: 2 per zone (skew = 0).

`whenUnsatisfiable: DoNotSchedule` means: if the constraint cannot be satisfied (not enough nodes in the target zone), do not schedule the pod. Use `ScheduleAnyway` to relax this for development environments.

### PodAntiAffinity

Prevents multiple replicas from scheduling on the same node (required anti-affinity) or prefers different nodes (preferred):

```yaml
affinity:
  podAntiAffinity:
    # Hard: never schedule two orders-api pods on the same node
    requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchExpressions:
            - key: app
              operator: In
              values: [orders-api]
        topologyKey: kubernetes.io/hostname

    # Soft: prefer different zones
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 100
        podAffinityTerm:
          labelSelector:
            matchExpressions:
              - key: app
                operator: In
                values: [orders-api]
          topologyKey: topology.kubernetes.io/zone
```

**TopologySpreadConstraints vs. PodAntiAffinity:**
- TopologySpreadConstraints are more flexible (allow controlled imbalance via `maxSkew`)
- PodAntiAffinity is simpler but all-or-nothing (required: pod can't schedule at all; preferred: best-effort)
- Prefer TopologySpreadConstraints for zone/node spreading in production

### PodDisruptionBudgets

A PodDisruptionBudget (PDB) prevents cluster operations (node drains, rolling updates) from taking down too many pods simultaneously:

```yaml
# Ensure at least 2 out of 6 orders-api pods are always available
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: orders-api-pdb
  namespace: brewbase
spec:
  minAvailable: 2            # at least 2 pods must be running
  selector:
    matchLabels:
      app: orders-api
```

Or equivalently, using `maxUnavailable`:

```yaml
spec:
  maxUnavailable: 1          # at most 1 pod may be disrupted at a time
```

A PDB protects against **voluntary disruptions** (node drain for maintenance, cluster upgrade, Kubernetes version upgrade). It does not protect against **involuntary disruptions** (node hardware failure, OOM kill, kernel panic).

**PDB for a 3-replica service:**

| Configuration | Meaning | Node drain kills 2 pods? |
|---|---|---|
| `minAvailable: 2` | At least 2 pods must be running | Drain blocked (would leave 1 pod) |
| `maxUnavailable: 1` | At most 1 pod may be down | Drain blocked (would take down 2) |
| No PDB | No protection | Drain takes down all 3 immediately |

**PDB for quorum-based systems (etcd, PostgreSQL):**

For a 3-node etcd cluster: `minAvailable: 2` (quorum requires 2 of 3). Never let more than 1 etcd pod be down during maintenance.

### Cell-based architecture

A cell is an independent, complete deployment unit — a copy of all services, with its own database, cache, and message broker, handling a subset of users or stores.

```
Cell A: stores 1-10,000 (orders-api, inventory-api, payments-api, PostgreSQL, Valkey, Kafka)
Cell B: stores 10,001-20,000 (same services)
Cell C: stores 20,001-30,000 (same services)
```

A failure in cell A (database corruption, bad deployment, network partition) affects only stores 1-10,000. Stores 10,001-30,000 are unaffected.

**Blast radius:** 1/N of users per cell. With N=10 cells: a catastrophic cell failure affects 10% of users.

**Benefits:**
- Fault isolation: cell failures don't cascade
- Deployment safety: deploy to one cell first (canary cell), validate, then roll out
- Compliance: data residency per cell (EU users in EU cells)

**Cost:** N times the infrastructure; cross-cell queries are complex; routing layer needed.

Cell architecture is appropriate at scale where the cost of a large-scale incident exceeds the cost of running N cells.

## 5. Architecture and working principles

```mermaid
graph TD
    LB["Load Balancer\n(routes by store_id → cell)"]
    CA["Cell A\n(stores 1-10k)"]
    CB["Cell B\n(stores 10k-20k)"]
    CC["Cell C\n(stores 20k-30k)"]

    LB --> CA
    LB --> CB
    LB --> CC

    CA --> |"isolated failure"| CA
    CB --> |"isolated failure"| CB

    style LB fill:#e65100,color:#fff
    style CA fill:#1565c0,color:#fff
    style CB fill:#2e7d32,color:#fff
    style CC fill:#6a1b9a,color:#fff
```

## 6. Real-world engineering examples

**AWS Availability Zones and the Netflix HA model:** Netflix runs in multiple AWS regions, and within each region, in multiple AZs. Their services use active-active across all AZs. Each region is sized to handle 100% of that region's traffic (N+1 capacity), so a full AZ failure causes no user-visible impact — traffic shifts to the remaining AZs. Netflix's Chaos Monkey and Chaos Kong tools regularly kill instances and even entire AZs in production to verify HA works. The discipline: if you don't test your failure handling, it doesn't work when you need it.

**Discord's cell architecture:** Discord shards its infrastructure by guild (server) ID. Each shard handles a subset of guilds. When a shard has a problem (memory leak, database issue), only the guilds on that shard are affected. The other shards continue normally. When Discord deploys a new version, they roll it out one shard at a time, verifying each shard is healthy before proceeding. This limits the blast radius of a bad deployment to 1/shard_count of Discord's users.

## 7. Technical demonstration

```bash
# Verify zone spreading (not executed — lab reference)
# kubectl get pods -n brewbase -o wide | awk '{print $1, $7}'
# Should show orders-api pods spread across different nodes/zones

# Check PDB status
# kubectl get pdb -n brewbase
# Output:
# NAME              MIN AVAILABLE   MAX UNAVAILABLE   ALLOWED DISRUPTIONS   AGE
# orders-api-pdb    2               N/A               4                     2d

# ALLOWED DISRUPTIONS = current_replicas - minAvailable
# If ALLOWED DISRUPTIONS is 0: cannot drain any node with an orders-api pod

# Simulate a drain (dry run)
# kubectl drain <node-name> --dry-run=true --ignore-daemonsets
# Output shows which pods would be evicted and which are blocked by PDB

# Check topology spread constraint
# kubectl get pods -n brewbase -o custom-columns='NAME:.metadata.name,NODE:.spec.nodeName,ZONE:.metadata.labels.topology\.kubernetes\.io/zone'
```

## 8. Hands-on lab

**Lab C26-LAB16: Zone spreading and PDB**

Setup: kind cluster with 6 nodes labelled across 3 simulated zones (2 nodes per zone), Brewbase deployed.

1. Deploy orders-api with 1 replica and no topology constraints. Check which node it runs on with `kubectl get pods -o wide`.
2. Scale to 6 replicas. Observe: by default, Kubernetes schedules pods without zone awareness — multiple pods may land on the same node.
3. Add TopologySpreadConstraints (zone-level, maxSkew=1). Delete and redeploy. Verify: 2 pods per zone (even spread).
4. Create a PDB with `maxUnavailable: 1`. Attempt `kubectl drain <node>`. Observe: drain waits (blocked by PDB) while only 1 pod is unavailable. Resume the drain after the pod reschedules.
5. Remove the PDB and drain again. Observe: drain proceeds immediately, potentially taking down 2+ pods from the same zone.
6. Simulate a zone failure: `kubectl taint nodes <zone-b-nodes> zone=unavailable:NoSchedule`. Observe: pods from zone B are not rescheduled because the constraint `whenUnsatisfiable: DoNotSchedule` cannot be satisfied (no nodes in zone B). Change to `ScheduleAnyway` and observe pods redistributing to available zones.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| No PDB on critical services | Node drain takes down all pods of a service simultaneously | Add PDB for all production services with `minAvailable >= 1` (or `> quorum` for consensus services) |
| TopologySpreadConstraints with `whenUnsatisfiable: DoNotSchedule` in single-zone clusters | Pods cannot be scheduled (no second zone) | Use `ScheduleAnyway` for dev environments; `DoNotSchedule` only in multi-zone production |
| PDB minAvailable > total replicas | Zero pods can be disrupted; node drains block indefinitely | Set `minAvailable ≤ replicas - 1` |
| Active-passive for stateless services | Idle standby wastes resources; failover has downtime | Use active-active for all stateless services |
| Assuming PDB protects against involuntary failures | PDB only prevents voluntary disruptions; node hardware failure evicts pods anyway | Use replica spread (topology constraints) for involuntary failure protection |

## 10. Best practices

1. **Run ≥ 3 replicas in ≥ 3 zones** — 3 replicas across 3 zones tolerates 1 zone failure (67% capacity remains); 2 replicas across 2 zones leaves zero capacity on 1-zone failure.
2. **Always create PDBs for production services** — a PDB with `maxUnavailable: 1` prevents cluster maintenance from causing an outage; without it, a node drain during a Kubernetes upgrade can take down all pods of a service.
3. **Use TopologySpreadConstraints, not just PodAntiAffinity** — TopologySpreadConstraints allow controlled imbalance (`maxSkew`) and work well with cluster autoscaler; PodAntiAffinity blocks scheduling if the constraint is violated.
4. **Test failure scenarios regularly** — zone-aware HA is only validated when you test it; simulate a zone failure in staging annually; use Chaos Engineering tooling (LitmusChaos, Chaos Monkey) to build confidence.
5. **Size each zone for N+1 capacity** — if one zone goes down, the remaining zones must handle 100% of traffic; if normal load is 60% of capacity per zone, a 3-zone cluster (60% × 3 = 180% total capacity) survives a 1-zone loss with 90% of capacity (60% × 2 = 120%, divided equally = 60% load per zone).

## 11. Knowledge check

1. A PodDisruptionBudget with `minAvailable: 2` on a 3-replica Deployment protects against:

   a) Node hardware failures that kill pods involuntarily
   b) Voluntary disruptions (node drains for maintenance or cluster upgrades) taking down more than 1 pod simultaneously — `minAvailable: 2` means at least 2 pods must be running; with 3 replicas, only 1 can be voluntarily disrupted at a time; `kubectl drain` respects PDB by waiting for a pod to be rescheduled and running before evicting the next pod; PDB does NOT protect against involuntary disruptions (kernel panics, OOM kills, hardware failures), which evict pods regardless of PDB configuration; involuntary failures are mitigated by running ≥ 3 replicas spread across ≥ 3 failure domains
   c) Memory leaks causing pod OOM kills
   d) CPU throttling reducing pod performance below SLA thresholds

2. TopologySpreadConstraints with `topologyKey: topology.kubernetes.io/zone` ensures:

   a) That all pods run in the same availability zone for lowest latency
   b) That pod replicas are distributed across availability zones with at most `maxSkew` difference in pod count between zones — with 6 replicas, `maxSkew: 1`, and 3 zones, the scheduler places 2 pods per zone (skew = 0); if one zone fails and those 2 pods are terminated, the remaining 4 pods are still spread and each zone serves 25% more traffic; the key benefit: a single-zone failure does not take down more than `(1 zone's pods)/(total pods)` of the service's capacity; without zone spreading, all 6 pods might land on the same zone — a zone failure causes 100% outage
   c) That pods are co-located with the database pods in their zone for lower network latency
   d) That the cluster autoscaler adds nodes to zones that have fewer pods

3. Active-active is preferred over active-passive for stateless services because:

   a) Active-active uses less memory per instance since state is shared between instances
   b) In active-active, all instances handle traffic simultaneously — a failure reduces capacity (from N to N-1 instances) but does not require a failover operation or cause any downtime; active-passive requires detecting the failure (seconds), promoting the standby (seconds), and validating the new primary (seconds); for stateless services where any instance can handle any request, this downtime is unnecessary; active-passive is used for stateful primary/secondary databases where concurrent writes to both instances would cause data conflicts requiring Raft or Paxos consensus to resolve
   c) Active-active requires less total CPU capacity than active-passive for the same workload
   d) Kubernetes cannot implement active-passive for stateless services

4. Cell-based architecture reduces blast radius by:

   a) Encrypting each cell's data independently to prevent cross-cell data access
   b) Partitioning users or tenants across independent, isolated deployment units (cells), each with its own database, cache, and services; a failure in one cell (database crash, bad deployment, memory leak) affects only that cell's users (1/N of total users, where N is the number of cells); other cells continue serving normally; this contrasts with a shared-infrastructure architecture where a single database or service failure affects all users simultaneously; the tradeoff is N× infrastructure cost and the need for a routing layer that maps users/tenants to cells
   c) Running each cell in a separate AWS account with separate IAM permissions
   d) Distributing cells across multiple cloud providers for multi-cloud resilience

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the HA architecture for Brewbase production with the following requirements: (a) tolerate a full AZ failure with no outage; (b) tolerate a node drain during Kubernetes upgrade with no outage; (c) tolerate a database replica failure without data loss; (d) maximum blast radius of 20% of stores per failure. Specify: number of replicas, topology constraints, PDB configuration, number of cells, and cell sizing.
2. Implement a chaos engineering test for Brewbase's zone spreading: write a script that (a) labels 6 kind nodes across 3 simulated zones, (b) deploys orders-api with 6 replicas + TopologySpreadConstraints, (c) deletes all pods in one zone (simulating zone failure), (d) measures time to recovery (all requests succeed), (e) verifies load spread across remaining zones. Record results.
3. Research LitmusChaos. How does it define and run chaos experiments? What is a ChaosEngine resource? Write a LitmusChaos experiment YAML that kills one `orders-api` pod randomly every 60 seconds for 5 minutes and measures success rate using Prometheus metrics. What steady-state hypothesis would you define?

## 13. Lesson summary

High availability is achieved through redundancy across failure domains, not by making individual components more reliable. Failure domains: node, AZ, region. Active-active (all instances serve traffic) is preferred for stateless services — no failover downtime. TopologySpreadConstraints distribute pods across zones and nodes with controlled `maxSkew`; `whenUnsatisfiable: DoNotSchedule` enforces hard spreading. PodDisruptionBudgets prevent voluntary disruptions (node drains, cluster upgrades) from taking down too many pods simultaneously — they do not protect against involuntary failures (node crashes, OOM). Cell architecture partitions users across isolated deployment units; a cell failure's blast radius is 1/N of users, not all users.

## 14. Further learning

- [Kubernetes TopologySpreadConstraints](https://kubernetes.io/docs/concepts/scheduling-eviction/topology-spread-constraints/)
- [PodDisruptionBudget](https://kubernetes.io/docs/tasks/run-application/configure-pdb/)
- [Cell-based Architecture — AWS Whitepaper](https://docs.aws.amazon.com/whitepapers/latest/aws-fault-isolation-boundaries/cell-based-architecture.html)
- [The Site Reliability Workbook — Chapter 24: Cascading Failures](https://sre.google/workbook/cascading-failures/)

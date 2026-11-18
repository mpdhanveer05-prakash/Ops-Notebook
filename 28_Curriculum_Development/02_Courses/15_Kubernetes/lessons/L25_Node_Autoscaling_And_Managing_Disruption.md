---
id: C15-L25
course: C15
module: C15-M7
title: Node autoscaling and managing disruption
level: advanced
type: mixed
estimated_minutes: 120
prerequisites: [C15-L24]
environment: local-k8s
cost: "Free. kind on Docker Engine; KWOK simulates nodes; public images only."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "kubectl v1.37.x", "KWOK v0.8.0", "Bash on Ubuntu 24.04"]
diagrams: []
labs: [C15-LAB25]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Node autoscaling and managing disruption

## 1. Lesson introduction

The HPA just added six `orders-api` Pods and four of them are `Pending`: every node is full. Pod autoscaling (C15-L24) only works if there is room, so something must add machines. A few hours later the rush is over and half the nodes sit idle, costing money. Meanwhile the platform team wants to upgrade the nodes, and the first `kubectl drain` hangs forever on a single-replica database that has a PodDisruptionBudget.

This lesson covers both directions of the same problem. **Node autoscaling** adds and removes machines to match Pod demand: the **Cluster Autoscaler** (node groups) and **Karpenter** (direct provisioning with consolidation) are the two models. **Disruption management** keeps services up while nodes are removed on purpose, for an upgrade, a scale-down or a spot reclaim: **PodDisruptionBudgets**, sensible replica counts and spread, and the careful use of `cordon` and `drain`.

You cannot rent cloud nodes in this course's free labs, so you will simulate node scaling with **KWOK** (Kubernetes WithOut Kubelet), which creates fake nodes that the scheduler treats as real, and you will practise real drains on a kind cluster while a load loop watches for failed requests.

**The problem this lesson solves:** capacity that does not follow demand wastes money or causes Pending Pods, and node maintenance without disruption controls causes outages. Both are routine events in a healthy cluster, so both must be designed for.

## 2. Prerequisites

- C15-L24: HPA, VPA and KEDA create or resize Pods; node autoscalers react to the Pods that do not fit.
- C15-L23: scheduling, requests, taints, topology spread and PriorityClasses.
- C15-L05: rolling updates, because evictions and rollouts interact with availability.

**Self-check:**

1. What does the scheduler compare a node's free space against? (Pod resource **requests**, not usage.)
2. What does a Deployment do when a Pod is deleted? (Its ReplicaSet creates a replacement, which the scheduler places on another node.)
3. What is a voluntary disruption? (An action by an operator or controller, such as a drain or an upgrade, as opposed to hardware failure.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare Cluster Autoscaler and Karpenter models for adding and removing nodes, including consolidation.
2. Protect availability during voluntary disruptions with PodDisruptionBudgets, replicas and spread constraints.
3. Cordon and drain nodes safely and explain why a drain can hang.
4. Simulate node autoscaling locally with KWOK and evaluate its scaling decisions.

## 4. Conceptual explanation

### 4.1 Why nodes need their own autoscaler

Kubernetes itself does not create machines. Its scheduler only chooses among existing nodes. A **node autoscaler** is a controller with credentials for your infrastructure (cloud API, virtualisation API) that watches for Pods the scheduler cannot place, adds nodes that would fit them, and later removes nodes that are idle or wasteful. It triggers on **Pending Pods**, not on CPU use: that is why accurate requests matter (C15-L24).

### 4.2 Cluster Autoscaler: node groups

The **Cluster Autoscaler (CA)** is the older, widely deployed model. It works with **node groups** that you define in advance (AWS Auto Scaling groups, Azure scale sets, GCP managed instance groups); each group has a fixed instance type and a minimum and maximum size.

- **Scale up.** For each unschedulable Pod, CA simulates the scheduler against a *template node* of each group. If adding a node to a group would let the Pod fit, it increases that group's desired size. It picks among groups with an *expander* strategy (random, least-waste, priority).
- **Scale down.** CA looks for nodes whose requested resources are below a threshold (by default 50 percent of allocatable) and whose Pods can all move elsewhere. If a node stays "unneeded" for a delay (10 minutes by default), CA drains it and deletes it.
- **Blockers.** A node is **not** removed if it holds Pods that cannot be rescheduled safely: Pods not managed by a controller, Pods with local storage (unless allowed), Pods that would violate a PodDisruptionBudget, Pods with the annotation `cluster-autoscaler.kubernetes.io/safe-to-evict: "false"`, or system Pods without a PDB. These are the usual reasons a CA cluster "never scales down".

Strength: mature, many providers, predictable. Limits: instance types are fixed per group, so capacity can be wasted or mismatched, and each new shape needs another group.

### 4.3 Karpenter: provisioning without groups

**Karpenter** (a Kubernetes SIG Autoscaling project) takes a different approach. There are no node groups. You define **NodePools** (constraints: allowed instance families or sizes, zones, architectures, spot or on-demand, taints, limits on total CPU or memory) and a provider-specific **node class** (such as `EC2NodeClass` on AWS or `AKSNodeClass` on Azure: image, subnets, security settings). When Pods are Pending, Karpenter batches them, works out the cheapest set of instance types that satisfies their combined requests, affinities and topology constraints, and **creates machines directly** through the provider API.

- **Consolidation.** Karpenter continuously looks for ways to run the same Pods on fewer or cheaper nodes: delete an empty node, or replace several partly used nodes with one smaller node. This is what saves money in practice.
- **Disruption controls.** A NodePool's `disruption` block sets when consolidation may happen (for example only when a node is empty, or when empty or underutilised) and **disruption budgets** limiting how many nodes may be disrupted at once (even by schedule). `expireAfter` recycles nodes periodically so they pick up new images.
- **Spot instances.** Karpenter understands interruption notices and can replace a node before it is reclaimed.
- **Providers.** The core project is cloud neutral; providers exist for AWS and Azure, among others. Check the Karpenter documentation for the current list and versions before planning around a provider.

Managed services package this idea: **EKS Auto Mode**, **AKS node auto-provisioning** (which is Karpenter-based) and **GKE node auto-provisioning** (and Autopilot) create nodes on demand without you running the autoscaler. Their details are in C17 to C19; here you need the vocabulary.

### 4.4 Simulating node scaling with KWOK

**KWOK** (Kubernetes WithOut Kubelet, a SIG Scheduling subproject) is a controller that pretends to be a fleet of nodes: you create `Node` objects carrying a KWOK annotation and KWOK reports them Ready and moves the Pods bound to them through `Pending`, `Running` and deletion, **without running any containers**. From the scheduler's and an autoscaler's point of view the nodes are real. This lets you test scheduling and node-scaling logic with hundreds of nodes on a laptop.

```yaml
apiVersion: v1
kind: Node
metadata:
  name: kwok-node-0
  annotations:
    kwok.x-k8s.io/node: fake
  labels:
    type: kwok
    kubernetes.io/hostname: kwok-node-0
spec:
  taints:
    - {key: kwok.x-k8s.io/node, value: fake, effect: NoSchedule}
status:
  allocatable: {cpu: "32", memory: 256Gi, pods: "110"}
  capacity: {cpu: "32", memory: 256Gi, pods: "110"}
```

The taint keeps real workloads off fake nodes unless they tolerate it. Both Karpenter (a KWOK cloud provider exists in its repository) and the Cluster Autoscaler (a `kwok` provider) can be wired to KWOK so that "adding a node" creates a fake Node; follow the current project documentation to build and run them, since these are development-oriented providers. The lab uses KWOK directly so you can watch the scheduler's decisions without that setup, and offers the autoscaler wiring as a stretch.

### 4.5 Voluntary and involuntary disruption

Pods go away for two kinds of reasons. **Involuntary** disruptions are failures you did not choose (node crash, kernel panic, network partition, cloud host loss); replicas and spread protect you. **Voluntary** disruptions are actions someone or something chooses: a `drain` before an upgrade, the autoscaler removing an idle node, Karpenter consolidating, a spot reclaim handled gracefully, `kubectl delete pod`. Kubernetes can only constrain the voluntary kind, and only when they go through the **Eviction API**.

### 4.6 PodDisruptionBudgets

A **PodDisruptionBudget (PDB)** limits how many Pods of a set may be unavailable because of voluntary disruption at once:

```yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: orders-api
  namespace: brewbase
spec:
  maxUnavailable: 1            # or minAvailable: 2, or percentages such as "25%"
  selector:
    matchLabels: {app: orders-api}
  unhealthyPodEvictionPolicy: AlwaysAllow
```

Rules of thumb and traps:

- Set **either** `minAvailable` or `maxUnavailable`, not both. `maxUnavailable` scales naturally with replicas.
- The budget is checked when a Pod is **evicted** through the Eviction API (which `kubectl drain` and autoscalers use). If evicting would exceed it, the API answers `429 Too Many Requests` and the caller retries. Deleting a Pod directly, a Deployment rolling update or a node crash is **not** governed by the PDB (rolling updates have their own `maxUnavailable`).
- **A PDB can make draining impossible.** With a single replica and `minAvailable: 1` (or `maxUnavailable: 0`), `ALLOWED DISRUPTIONS` is 0 forever, so the drain waits for ever. Either run at least two replicas, or accept that this workload needs a manual process (for example a database with its own failover, C15-L14).
- **`unhealthyPodEvictionPolicy`** decides what happens to Pods that are not Ready: `IfHealthyBudget` (default) only evicts them if the budget is healthy, which can block a drain because of a crash-looping Pod; **`AlwaysAllow`** lets unhealthy Pods be evicted regardless, usually what you want.
- Check with `kubectl get pdb`: the `ALLOWED DISRUPTIONS` column is the number of Pods that may be evicted right now.

A PDB protects only against voluntary actions that honour it. For real resilience combine **at least two replicas**, **topology spread** (C15-L23) so they sit on different nodes and zones, **readiness probes** so traffic only reaches ready Pods, and **graceful termination** (`preStop`, `terminationGracePeriodSeconds`) so in-flight requests finish.

### 4.7 Cordon, drain, uncordon

```bash
kubectl cordon NODE                 # mark unschedulable (new Pods avoid it); running Pods stay
kubectl drain NODE --ignore-daemonsets --delete-emptydir-data --timeout=300s
kubectl uncordon NODE               # schedulable again
```

`drain` first cordons, then **evicts** every Pod on the node (honouring PDBs and termination grace periods) so their controllers recreate them elsewhere. Flags:

| Flag | Why you need it |
|---|---|
| `--ignore-daemonsets` | DaemonSet Pods are tied to the node and would be recreated at once; skip them |
| `--delete-emptydir-data` | Pods using `emptyDir` lose that data on eviction; drain refuses unless you accept |
| `--force` | Also delete Pods **not** managed by a controller (they will not come back; use deliberately) |
| `--timeout` | Give up after this long instead of waiting forever |
| `--grace-period`, `--disable-eviction` | Override termination grace, or delete instead of evict (bypasses PDBs; dangerous) |

**Why a drain hangs.** In order of frequency: a PDB with no allowed disruptions (the message repeats `Cannot evict pod as it would violate the pod's disruption budget`); a Pod stuck `Terminating` (a finalizer, a very long grace period, an unmounting volume); a Pod that cannot be rescheduled elsewhere (so the replacement is Pending and the budget is consumed); an unmanaged Pod without `--force`. The diagnosis is the same method as always: read the drain output, `kubectl get pdb`, `kubectl get pods -o wide`, and the events.

**Graceful node shutdown.** When a node itself shuts down (a reboot, a spot reclaim), the kubelet can be configured with `shutdownGracePeriod` so that it delays the shutdown, terminates Pods in priority order and lets them finish. It needs systemd inhibitor support on the node.

### 4.8 Over-provisioning with placeholder Pods

New nodes take minutes to appear. To give bursts instant room, run a few **placeholder Pods** with a very low priority (a negative-value PriorityClass) that request the headroom you want, for example 2 CPUs, and do nothing (the `pause` image). Real workloads have higher priority, so when they arrive the scheduler **preempts** the placeholders immediately; the placeholders then become Pending, which makes the node autoscaler add a node in the background, restoring the headroom. You pay for spare capacity continuously, in exchange for fast scale-out.

### 4.9 Putting the layers together

A resilient service needs: an HPA or KEDA for Pod count (C15-L24); a node autoscaler for machines; at least two replicas spread across nodes and zones; a PDB; readiness and graceful shutdown; and priority classes for what to sacrifice first. Test it by draining nodes and by scaling load while a request loop measures failures; that is the lab.

## 5. Architecture and working principles

### 5.1 How a drain works

`kubectl drain` is a client-side loop, not a server feature:

1. It sets `spec.unschedulable: true` on the node (the cordon), which adds the taint `node.kubernetes.io/unschedulable:NoSchedule`.
2. It lists the Pods on the node, filters out DaemonSet Pods (with `--ignore-daemonsets`) and Pods it must not touch, and refuses if any Pod is unmanaged or uses `emptyDir` without the right flags.
3. For each Pod it calls the **Eviction API** (`POST .../pods/NAME/eviction`). The API server checks the PDBs that select the Pod; if the budget allows, the eviction proceeds as a graceful delete, otherwise it returns 429 and `drain` retries every few seconds.
4. It waits until each Pod is gone, up to `--timeout`.

The Pod's controller sees the deletion, creates a replacement, and the scheduler places it on another node (the cordoned node is excluded). Availability depends on the replacement becoming Ready **before** the budget allows the next eviction, which is exactly what a PDB with `maxUnavailable: 1` enforces.

### 5.2 How the Cluster Autoscaler and Karpenter decide

| Step | Cluster Autoscaler | Karpenter |
|---|---|---|
| Trigger | Unschedulable Pods | Unschedulable Pods (batched in a short window) |
| Scale-up choice | Simulate each node group's template; expand the best group by 1 or more | Compute the cheapest instance types satisfying all pending Pods' requests and constraints; launch directly |
| Node shape | Fixed per group | Chosen per decision from NodePool constraints |
| Scale-down | Nodes under 50 percent requested for 10 minutes whose Pods can move | Consolidation: delete empty nodes, replace under-used nodes; disruption budgets |
| Safety | PDBs, `safe-to-evict` annotation, node group minimum | PDBs, `karpenter.sh/do-not-disrupt` annotation, NodePool budgets |
| Config surface | Flags and node group settings | NodePool and node class objects in the cluster |

Both rely on **honest requests, PDBs and spread**; both can be blocked by the same things (unmanaged Pods, local storage, strict PDBs).

### 5.3 What KWOK does and does not simulate

KWOK reproduces the **API-level** life of nodes and Pods: Ready conditions, Pod phase transitions, deletion, taints, capacity. It does **not** run containers, pull images, enforce resource usage, or create network paths. Use it to evaluate scheduling decisions, autoscaler behaviour (how many nodes would be requested for a given set of Pods) and control-plane scale, never application behaviour.

## 6. Real-world engineering examples

1. **The upgrade that never finished.** A node upgrade script drains nodes one by one. On the third node `drain` waits for an hour: a single-replica cache has `minAvailable: 1`. The team adds a second replica with a PDB of `maxUnavailable: 1` and the upgrade completes in minutes.
2. **A bill that did not shrink.** A cluster has a CA with a 10 minute scale-down delay, but nodes never leave: one monitoring Pod with local storage and no controller sits on each node. Marking it safe to evict (or controlling it with a DaemonSet or StatefulSet) lets the idle nodes go.
3. **Consolidation with a budget.** A team enables Karpenter consolidation. Overnight it replaces many partially used nodes, which restarts Pods during a batch window. A disruption budget that allows at most 10 percent of nodes to be disrupted, and none during business hours, makes the savings predictable.
4. **Placeholder headroom.** A flash-sale service needs capacity in seconds, not the several minutes a new node takes. Two low-priority placeholder Pods hold 4 CPUs of space; the surge preempts them instantly and the autoscaler restores the spare room in the background.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

Linux (Ubuntu 24.04), four-node kind cluster from C15-L23's config with names like `sched-worker`. Output is typical.

### 7.1 A PDB, and what `ALLOWED DISRUPTIONS` tells you

```bash
kubectl create namespace demo
kubectl -n demo create deployment web --image=docker.io/library/busybox:1.36 --replicas=3 -- sleep 3600
kubectl -n demo create pdb web --selector=app=web --max-unavailable=1
kubectl -n demo get pdb
```

```text
NAME   MIN AVAILABLE   MAX UNAVAILABLE   ALLOWED DISRUPTIONS   AGE
web    N/A             1                 1                     5s
```

With 3 ready replicas and `maxUnavailable: 1`, one Pod may be evicted now. Change it to `--min-available=3` and `ALLOWED DISRUPTIONS` becomes 0: no voluntary eviction is allowed.

### 7.2 A drain that hangs, and why

```bash
kubectl -n demo scale deployment web --replicas=1
kubectl -n demo delete pdb web
kubectl -n demo create pdb web --selector=app=web --min-available=1
NODE=$(kubectl -n demo get pod -l app=web -o jsonpath='{.items[0].spec.nodeName}')
kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data --timeout=30s
```

```text
node/sched-worker2 cordoned
evicting pod demo/web-5b7c8d9f6-x2k4q
error when evicting pods/"web-5b7c8d9f6-x2k4q" -n "demo" (will retry after 5s): Cannot evict pod as it would violate the pod's disruption budget.
...
error: unable to drain node "sched-worker2" due to error: ... global timeout reached: 30s
```

One replica plus `minAvailable: 1` means zero allowed disruptions. Fix the design (two replicas, `maxUnavailable: 1`), not the symptom. The node is left cordoned; remember `kubectl uncordon "$NODE"`.

### 7.3 A clean drain under load

```bash
kubectl -n demo scale deployment web --replicas=3
kubectl -n demo delete pdb web
kubectl -n demo create pdb web --selector=app=web --max-unavailable=1
kubectl uncordon "$NODE"
kubectl drain "$NODE" --ignore-daemonsets --delete-emptydir-data --timeout=120s
kubectl -n demo get pods -o wide
kubectl uncordon "$NODE"
```

The Pods that were on the node are evicted one at a time and recreated elsewhere; the budget keeps at least two Ready. For a real zero-failure test, run a request loop against a Service at the same time (the lab does this).

### 7.4 Fake nodes with KWOK

```bash
KWOK_VERSION=v0.8.0
kubectl apply -f "https://github.com/kubernetes-sigs/kwok/releases/download/${KWOK_VERSION}/kwok.yaml"
kubectl apply -f "https://github.com/kubernetes-sigs/kwok/releases/download/${KWOK_VERSION}/stage-fast.yaml"
# create a Node like the one in section 4.4, named kwok-node-0, then:
kubectl get nodes -l type=kwok
```

```text
NAME          STATUS   ROLES   AGE   VERSION
kwok-node-0   Ready    agent   10s   kwok-v0.8.0
```

(The version string shown depends on the KWOK release.) Create a Deployment of 20 Pods with `nodeSelector: {type: kwok}` and a toleration for `kwok.x-k8s.io/node=fake`; all 20 become `Running` on the fake node with no container ever started. Add more fake nodes, or reduce `allocatable.cpu`, and watch the scheduler's choices and `Pending` Pods: that is the signal a node autoscaler acts on.

## 8. Hands-on lab

**Lab C15-LAB25, Drain without downtime and simulate node scaling** (tier `local-k8s`, free, about 90 minutes). Folder: `labs/LAB25_Drain_Without_Downtime_And_Simulate_Node_Scaling/`. Automation level `partial`: the scripted part is the drain exercise and the KWOK simulation; running Karpenter or the Cluster Autoscaler against KWOK is a documented stretch because those providers must be built from source.

You will start a four-node kind cluster with stand-in Brewbase services and a request loop that counts failures, add PDBs and spread constraints, drain each worker in turn, find the single-replica PDB that blocks a drain and fix its design, then install KWOK, create fake nodes and watch the scheduler place and fail to place Pods as capacity changes. `check.sh` verifies the PDBs, the spread, a failure ratio under 1 percent during the drains, and the KWOK demo. Record a short written comparison of the scaling decisions you saw (how many fake nodes would a node autoscaler need for the pending Pods, and why).

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `drain` repeats `Cannot evict pod as it would violate the pod's disruption budget` | `ALLOWED DISRUPTIONS` is 0 | Add replicas, relax the PDB, or schedule the work differently |
| `drain` refuses: `cannot delete Pods with local storage` | `emptyDir` Pods | Add `--delete-emptydir-data` after confirming data is disposable |
| `drain` refuses: `cannot delete Pods not managed by ReplicationController, ReplicaSet, Job, DaemonSet or StatefulSet` | Bare Pod | Move it under a controller, or `--force` knowingly |
| Node stays `SchedulingDisabled` | Forgot `uncordon` | `kubectl uncordon NODE` |
| Drain succeeds but requests fail | Single replica, no readiness, no `preStop`, endpoints lag | Two or more replicas, readiness probes, `preStop` sleep and graceful shutdown |
| PDB selects nothing | Label mismatch | `kubectl get pdb -o yaml`, compare selector and Pod labels |
| Crash-looping Pod blocks drain | `unhealthyPodEvictionPolicy: IfHealthyBudget` | Set `AlwaysAllow` |
| Autoscaler never removes a node | Unmanaged or local-storage Pods, strict PDBs, annotations | Check autoscaler logs for the blocking reason |
| KWOK Pods stay Pending | No toleration for the fake-node taint or no `nodeSelector` match | Add both |

## 10. Best practices

- **Run at least two replicas of anything that must stay up**, spread over nodes and zones.
- **Give every critical service a PDB** (`maxUnavailable: 1` is a good default) and set `unhealthyPodEvictionPolicy: AlwaysAllow`.
- **Never create a PDB that allows zero disruptions** for a workload you intend to drain, unless you have a different maintenance procedure.
- **Make shutdown graceful**: readiness probes, a short `preStop` sleep, `terminationGracePeriodSeconds` longer than your slowest request.
- **Drain with `--timeout` and watch it**; do not script an unbounded drain.
- **Choose the node autoscaler to match the platform**: Cluster Autoscaler for fixed groups, Karpenter (or the managed equivalent) for flexible shapes and consolidation; set disruption budgets for consolidation.
- **Keep requests accurate** and add placeholder headroom only where scale-out speed justifies the cost.
- **Test maintenance as a drill**: drain every node while a load loop measures failures.

## 11. Knowledge check

1. A PDB has `minAvailable: 2` and the Deployment has 2 replicas, both Ready. How many Pods may be voluntarily evicted, and what happens to `kubectl drain` on one of their nodes?
2. List three reasons a `kubectl drain` can hang and the command you would run for each.
3. Which disruptions does a PDB constrain, and which does it not? Give two examples of each.
4. Compare Cluster Autoscaler and Karpenter in one paragraph: how each adds nodes, how each removes nodes, and one weakness of each.
5. What does `unhealthyPodEvictionPolicy: AlwaysAllow` change and why might `IfHealthyBudget` block a drain?
6. Explain how low-priority placeholder Pods give a cluster instant headroom, and what happens to the placeholders when a burst arrives.
7. Why can KWOK test an autoscaler's scaling decisions but not application behaviour?
8. A cluster never scales down although many nodes are 15 percent utilised. List four things you would check.
9. Scenario: you must upgrade eight nodes with zero failed requests to `orders-api` (3 replicas, readiness probe). Write the PDB, the Deployment settings and the drain procedure you would use.

Answers are in `exercises/L25_answers.md`.

## 12. Practical assignment

1. For the lab's `orders-api` (3 replicas) and `inventory-api`, write PDBs and spread constraints, show `kubectl get pdb` and the Pod-to-node mapping, and explain your choices.
2. Drain all three workers in turn with the load loop running. Submit the drain output, the loop's failure count and total, and the `uncordon` steps.
3. Reproduce a blocked drain with a single-replica PDB, show the error, and fix it two ways (more replicas; a different maintenance approach), saying when each is appropriate.
4. In KWOK, create three fake nodes with 8 CPUs each, deploy 30 Pods requesting 1 CPU, and report how many become Running, how many are Pending, and how many extra fake nodes of the same size a node autoscaler would have to add for them to fit. Write a half-page comparison of how Cluster Autoscaler and Karpenter would make that decision.

Acceptance criteria: failure ratio under 1 percent with evidence; correct arithmetic for item 4 (three nodes hold 24 Pods; 6 are Pending; one more 8-CPU node fits all 6, subject to the 110 Pods per node limit and system overhead); the comparison names node groups versus NodePools, scale-down thresholds versus consolidation, and PDB and annotation blockers. Hints: `exercises/L25_hints.md`; reference solution: `exercises/L25_solution.md`.

## 13. Lesson summary

- Node autoscalers add nodes for Pending Pods and remove idle or wasteful ones; they need accurate requests and are blocked by unmanageable Pods and strict PDBs.
- Cluster Autoscaler scales fixed node groups; Karpenter provisions best-fit nodes from NodePool constraints and consolidates; managed services package the Karpenter-style idea.
- KWOK simulates nodes and Pod lifecycles at API level to test scheduling and scaling decisions cheaply.
- Voluntary disruption goes through the Eviction API, which PodDisruptionBudgets constrain; crashes and rolling updates are outside them.
- A drain cordons, evicts with PDB checks and waits; it hangs on zero allowed disruptions, stuck Pods, unplaceable replacements or unmanaged Pods.
- Zero-downtime maintenance needs two or more spread replicas, a PDB with `maxUnavailable: 1`, readiness and graceful shutdown.
- Placeholder Pods trade money for instant headroom. C15-L26 starts the observability work that shows all of this happening.

## 14. Further learning

- Kubernetes documentation (`k8s_docs`): "Safely Drain a Node", "Specifying a Disruption Budget" and "Node Autoscaling", https://kubernetes.io/docs/home/ (Kubernetes project).
- kind (`kind`): multi-node clusters used in the lab, https://kind.sigs.k8s.io/ (Kubernetes SIG Testing).
- Optional: the Karpenter, Cluster Autoscaler and KWOK project documentation, and C17 to C19 for the managed-cloud equivalents.

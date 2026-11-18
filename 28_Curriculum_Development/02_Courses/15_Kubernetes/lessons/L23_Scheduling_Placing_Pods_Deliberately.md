---
id: C15-L23
course: C15
module: C15-M7
title: Scheduling - placing pods deliberately
level: advanced
type: hands-on
estimated_minutes: 135
prerequisites: [C15-L07]
environment: local-k8s
cost: "Free. A four-node kind cluster on Docker Engine; public busybox image only."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "kubectl v1.37.x", "Bash on Ubuntu 24.04"]
diagrams: [C15-D17]
labs: [C15-LAB23]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Scheduling - placing pods deliberately

## 1. Lesson introduction

Monday morning, 09:10. The on-call engineer deploys the new Brewbase release and `kubectl get pods` shows a column of `Pending`. No crash, no error log, no container yet. Somebody says "the cluster is full". Another says "restart it". Nobody reads the one line that explains everything: `0/4 nodes are available: 1 node(s) had untolerated taint ..., 2 node(s) didn't match Pod's node affinity/selector, 1 Insufficient cpu.`

A Pod that is `Pending` has not failed; it has not been **placed**. The **scheduler** is the control-plane component that chooses a node for every new Pod, and it follows a strict, explainable procedure. Once you know the procedure, a `Pending` Pod is no longer a mystery but a message you can read, and you can also use the same procedure to put Pods where you *want* them: spread across zones for availability, apart from each other, onto dedicated nodes, or ahead of less important workloads.

In this lesson you will learn the scheduler's **filter and score** phases, how to decode `FailedScheduling` events, how to constrain placement with **nodeSelector, node affinity, pod affinity and anti-affinity and topology spread constraints**, how **taints and tolerations** reserve nodes, how **PriorityClasses and preemption** rank workloads, and how to diagnose Pending Pods caused by resources, taints, affinity, volume topology and quotas.

**The problem this lesson solves:** default scheduling optimises for packing and speed, not for your availability or isolation goals, and its failure messages are cryptic until decoded. Deliberate placement and fluent diagnosis keep both services available and engineers calm.

## 2. Prerequisites

- C15-L07: resource requests and limits and quality of service. The scheduler uses **requests**, never limits or live usage, when it decides whether a Pod fits.
- C15-L02 (architecture): the scheduler watches for Pods with no `spec.nodeName` and writes the binding.
- C15-L05: Deployments create Pods through ReplicaSets.

**Self-check:**

1. A container has `requests.cpu: 500m` and `limits.cpu: 2`. Which number does the scheduler compare against a node's free CPU? (The request, 500m.)
2. Which component starts the containers once a Pod is bound to a node? (The kubelet.)
3. What labels does every node already have? (For example `kubernetes.io/hostname`, `kubernetes.io/os`, `kubernetes.io/arch`; cloud providers add zone and instance-type labels.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the scheduler's filter and score phases and read the reasons a pod is unschedulable.
2. Constrain placement with nodeSelector, node affinity, pod affinity and anti-affinity, and topologySpreadConstraints.
3. Reserve and protect nodes with taints and tolerations and rank workloads with PriorityClasses and preemption.
4. Diagnose Pending pods caused by resources, taints, affinity, volume topology and quotas.

## 4. Conceptual explanation

### 4.1 What the scheduler does

The kube-scheduler runs a loop. It takes an unscheduled Pod from its queue and runs a **scheduling cycle** in two steps, then a **binding cycle**:

1. **Filtering** (called *predicates* in old documents). For each node, a series of plugins answer a yes/no question: does this Pod fit here? Any "no" removes the node. If no node is left, the Pod is unschedulable and goes back to the queue to be retried when the cluster changes.
2. **Scoring**. Each surviving node gets a score from several plugins (for example, preferring nodes with more free resources or that already hold the image, or satisfying a *preferred* affinity). The scores are added with weights and the highest wins; ties are broken at random.
3. **Binding**. The scheduler writes the chosen node into the Pod (`spec.nodeName`) through the API; the kubelet on that node then notices and starts the containers.

The important built-in filter plugins, and the human meaning of each:

| Plugin | Rejects a node when... |
|---|---|
| `NodeUnschedulable` | The node is cordoned (`spec.unschedulable`) |
| `NodeResourcesFit` | The sum of **requests** of Pods already there plus this Pod exceeds the node's *allocatable* CPU, memory, ephemeral storage or extended resources |
| `NodeName`, `NodePorts` | The Pod names another node, or needs a `hostPort` that is taken |
| `NodeAffinity` | The node does not match the Pod's `nodeSelector` or required node affinity |
| `TaintToleration` | The node has a `NoSchedule` or `NoExecute` taint the Pod does not tolerate |
| `InterPodAffinity` | A required pod affinity or anti-affinity rule would be violated |
| `PodTopologySpread` | Placing here would break a `DoNotSchedule` spread constraint |
| `VolumeBinding`, `VolumeZone`, `VolumeRestrictions` | The Pod's volumes cannot be bound or attached on this node, or their topology (for example a zone-bound disk) does not match |

Scoring plugins include `NodeResourcesFit` (by default the *least allocated* strategy, which spreads load; a *most allocated* strategy packs), `ImageLocality`, `NodeAffinity` and `InterPodAffinity` (preferred rules), `PodTopologySpread` (soft constraints) and `TaintToleration` (prefers nodes with fewer untolerated `PreferNoSchedule` taints).

Two things the scheduler does **not** do: it never moves a running Pod (placement is decided once; the descheduler, section 4.8, is a separate tool for that), and it does not look at real CPU or memory use, only at the requests recorded in Pod specs. A node with idle CPU can still be "full" if requests add up.

### 4.2 Decoding a `FailedScheduling` event

A Pod the scheduler cannot place stays `Pending` and gets an event:

```text
Warning  FailedScheduling  scheduler  0/4 nodes are available: 1 node(s) had untolerated taint {node-role.kubernetes.io/control-plane: }, 1 node(s) had untolerated taint {maintenance: true}, 2 Insufficient cpu. preemption: 0/4 nodes are available: 4 Preemption is not helpful for scheduling.
```

Read it as accounting: **the numbers add up to the total** (1 + 1 + 2 = 4 here). Each clause names the filter that rejected that many nodes. A node is counted under the **first** filter that rejected it, so a node that fails twice is shown once. Common phrases:

| Message fragment | Meaning |
|---|---|
| `Insufficient cpu` / `Insufficient memory` | Requests do not fit in the node's remaining allocatable. Check `kubectl describe node` "Allocated resources" |
| `node(s) had untolerated taint {key: value}` | Taint without a matching toleration |
| `node(s) didn't match Pod's node affinity/selector` | `nodeSelector` or required node affinity |
| `node(s) didn't match pod anti-affinity rules` / `... pod affinity rules` | Required inter-pod rules cannot be satisfied |
| `node(s) didn't match pod topology spread constraints` | A `DoNotSchedule` constraint would be exceeded |
| `node(s) had volume node affinity conflict` / `didn't match PersistentVolume's node affinity` | The Pod's bound volume exists only in other zones or nodes |
| `pod has unbound immediate PersistentVolumeClaims` | A PVC is not bound yet (StorageClass or provisioner problem; C15-L13) |
| `node(s) were unschedulable` | Cordoned nodes |
| `Too many pods` | The node's `pods` allocatable (default 110) is used up |

The text after `preemption:` tells you whether evicting lower-priority Pods would help.

**Pods that never appear.** One cause of "Pending" is not Pending at all: if a **ResourceQuota** is exhausted, the API server rejects the Pod's *creation*, so the ReplicaSet has no Pod to show and its events read `exceeded quota`. If a Deployment shows `0/3` with no Pods, read the ReplicaSet events (the same reflex as C15-L21).

### 4.3 nodeSelector and node affinity

The simplest constraint is **`nodeSelector`**: a map of labels the node must have.

```yaml
spec:
  nodeSelector:
    topology.kubernetes.io/zone: zone-a
```

**Node affinity** is the expressive version. It comes in two strengths:

- `requiredDuringSchedulingIgnoredDuringExecution`: a hard filter. Failing nodes are rejected.
- `preferredDuringSchedulingIgnoredDuringExecution`: a soft score with a `weight` from 1 to 100. Nodes that match score higher, but non-matching nodes remain possible.

```yaml
affinity:
  nodeAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      nodeSelectorTerms:
        - matchExpressions:
            - {key: kubernetes.io/arch, operator: In, values: [amd64, arm64]}
    preferredDuringSchedulingIgnoredDuringExecution:
      - weight: 80
        preference:
          matchExpressions:
            - {key: disktype, operator: In, values: [ssd]}
```

Operators are `In`, `NotIn`, `Exists`, `DoesNotExist`, `Gt` and `Lt`. Multiple `nodeSelectorTerms` are ORed; multiple expressions inside one term are ANDed. The long suffix `IgnoredDuringExecution` is literal: the rule is checked only when the Pod is scheduled. If a node's labels change later, running Pods are **not** evicted.

Zone labels illustrate a common production use. Cloud providers label nodes with `topology.kubernetes.io/zone` and `topology.kubernetes.io/region`. On kind there are no zones, so the lab **simulates** them by labelling nodes yourself (`kubectl label node ... topology.kubernetes.io/zone=zone-a`). The scheduler treats them exactly like real ones.

### 4.4 Pod affinity and anti-affinity

Sometimes the right place for a Pod depends on **other Pods**: keep `orders-api` near its cache, or keep replicas of the same service apart so one node failure cannot take them all. **Pod affinity** attracts, **pod anti-affinity** repels. A rule names a label selector for the *other* Pods and a **`topologyKey`**: a node label that defines what "together" means.

```yaml
affinity:
  podAntiAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchLabels: {app: orders-api}
        topologyKey: kubernetes.io/hostname      # at most one orders-api Pod per node
```

- With `topologyKey: kubernetes.io/hostname`, each node is its own domain: "not on a node that already has a matching Pod".
- With `topologyKey: topology.kubernetes.io/zone`, each zone is a domain: "not in a zone that already has a matching Pod". Zone anti-affinity with `required` limits you to **one replica per zone**.

The `required` form is a hard filter, and it hides a trap: **with four replicas and three nodes, the fourth Pod can never be scheduled**. The rule is satisfiable only while there are free domains. The `preferred` form (with a weight) turns the same idea into a score, so Pods spread when they can and still schedule when they cannot. Inter-pod rules are also more expensive for the scheduler on large clusters, which is one more reason to prefer topology spread constraints for the common "spread my replicas" goal.

### 4.5 Topology spread constraints

**`topologySpreadConstraints`** state the goal directly: keep the number of matching Pods in each domain within `maxSkew` of the emptiest domain.

```yaml
topologySpreadConstraints:
  - maxSkew: 1
    topologyKey: topology.kubernetes.io/zone
    whenUnsatisfiable: DoNotSchedule      # or ScheduleAnyway
    labelSelector:
      matchLabels: {app: orders-api}
```

**Skew** of a domain is its Pod count minus the smallest count among eligible domains. With zones `a`, `b` holding 3 and 2 matching Pods, the skew of `a` is 1 and of `b` is 0. The scheduler may place a new Pod in a domain only if the resulting skew stays at most `maxSkew`. Worked example for four replicas, two zones, `maxSkew: 1`: the first lands anywhere (counts 1,0, skew 1); the second cannot go to the same zone (it would make 2,0, skew 2) so it goes to the other (1,1); the third is again free (2,1); the fourth must go to the lighter zone (2,2). The result is an even split.

`whenUnsatisfiable: DoNotSchedule` is a hard filter; `ScheduleAnyway` only makes the scheduler *prefer* balanced placement. Use two constraints for the usual case: **DoNotSchedule across zones** (survive a zone loss) and **ScheduleAnyway across hostnames** (nice-to-have). Other useful fields: `minDomains` (require at least that many domains before the constraint counts as satisfied), `matchLabelKeys: ["pod-template-hash"]` (so a rolling update balances new Pods independently of the old ReplicaSet), and `nodeAffinityPolicy` and `nodeTaintsPolicy` (whether to count nodes the Pod could not run on anyway).

Two limits matter. Constraints apply **at scheduling time only**: scale-downs, evictions and node changes can unbalance the spread, and nothing rebalances automatically. And a constraint counts **only nodes that have the topology label**; a node without the label is not a domain at all.

### 4.6 Taints and tolerations: nodes that repel

Affinity is a property of the **Pod** attracted to nodes; a **taint** is a property of the **node** that repels Pods. A node taint has a key, optional value and an **effect**:

| Effect | Behaviour |
|---|---|
| `NoSchedule` | New Pods without a matching toleration are not scheduled here; running Pods stay |
| `PreferNoSchedule` | The scheduler tries to avoid the node; a soft version |
| `NoExecute` | New Pods are refused **and** running Pods without a toleration are evicted (optionally after `tolerationSeconds`) |

```bash
kubectl taint nodes c15-lab23-worker3 maintenance=true:NoSchedule      # add
kubectl taint nodes c15-lab23-worker3 maintenance=true:NoSchedule-     # remove (trailing minus)
```

A Pod **tolerates** a taint with a matching entry:

```yaml
tolerations:
  - key: maintenance
    operator: Equal          # or Exists (ignore the value)
    value: "true"
    effect: NoSchedule
```

A toleration only *permits*; it does not *attract*. To dedicate nodes to a workload you combine the two: taint the nodes (`dedicated=payments:NoSchedule`) so others stay out, and give the workload both a toleration and a node affinity or `nodeSelector` so it goes there.

You have already met taints without knowing: control-plane nodes carry `node-role.kubernetes.io/control-plane:NoSchedule`, which is why ordinary workloads do not run there on kubeadm clusters (single-node kind clusters remove it). The node lifecycle controller adds `node.kubernetes.io/not-ready` and `node.kubernetes.io/unreachable` with the `NoExecute` effect when a node is unhealthy, and the API server automatically adds a toleration for both with `tolerationSeconds: 300` to every Pod, so a Pod is evicted from a failed node after five minutes unless you change it. Cordoning (`kubectl cordon`) adds `node.kubernetes.io/unschedulable:NoSchedule`.

### 4.7 Priority and preemption

When the cluster is full, which Pods win? A **PriorityClass** gives a Pod an integer priority:

```yaml
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: brewbase-critical
value: 100000
globalDefault: false
description: "Customer-facing Brewbase services"
preemptionPolicy: PreemptLowerPriority     # or Never
```

Pods opt in with `spec.priorityClassName: brewbase-critical`. Priority has two effects: higher-priority Pods are **ahead in the scheduling queue**, and if an unschedulable high-priority Pod could fit after removing lower-priority Pods from a node, the scheduler **preempts** (evicts, with their grace period) those victims to make room. Preemption never runs on equal or higher priority, and `preemptionPolicy: Never` gives a queue advantage without eviction. Two built-in classes, `system-cluster-critical` (value 2000000000) and `system-node-critical` (2000001000), are for core components such as CoreDNS and the kube-proxy DaemonSet; do not use them for applications. Keep your own priority bands few and documented (for example critical, default, batch), because every extra level is another way to surprise someone.

### 4.8 Descheduler and scheduler profiles (overview)

The **descheduler** is a separate project that periodically evicts Pods that no longer satisfy the placement you want (for example unbalanced topology spread after nodes joined, or Pods violating affinity after label changes), so the scheduler places them again. It is optional and works with PodDisruptionBudgets (C15-L25). **Scheduler profiles** (a `KubeSchedulerConfiguration` passed to the scheduler) let you enable, disable and re-weight plugins and even run several named schedulers; a Pod picks one with `spec.schedulerName`. On managed services you usually cannot change the control-plane scheduler, so reach for Pod-level constraints first.

### 4.9 Two Pending causes that are not about nodes: volumes and quotas

**Volume topology.** A zone-bound disk (an EBS volume, a Persistent Disk, a local PV) can only be used from nodes in its zone. For dynamically provisioned storage the StorageClass should use `volumeBindingMode: WaitForFirstConsumer` so the volume is created **after** the scheduler picks a node (C15-L13). For an *already bound* volume, the PV's `nodeAffinity` becomes a filter, and a Pod that also has a `nodeSelector` for another zone can never schedule: `node(s) didn't match PersistentVolume's node affinity`.

**ResourceQuota.** A namespace quota can cap total requests, limits, or object counts. When the cap is reached the API server **refuses to create** more Pods (`forbidden: exceeded quota`); the ReplicaSet records `FailedCreate` and shows no Pod. A **LimitRange** may also set default requests, which matters because Pods in a namespace with a compute quota *must* specify requests.

## 5. Architecture and working principles

### 5.1 The scheduling pipeline

```mermaid
%% C15-D17 Scheduler filter and score pipeline
%% Used in: C15-L23. Alt text: A flow diagram of the kube-scheduler. A new pod with no node enters the scheduling queue. The filter phase removes nodes that fail resource, taint, affinity, topology spread or volume checks. If no node remains the scheduler tries preemption of lower-priority pods and otherwise records a FailedScheduling event and retries. If nodes remain, scoring ranks them, the highest score wins, and the binding step writes the node name so the kubelet starts the pod.
flowchart TD
    A["New Pod without spec.nodeName"] --> B["Scheduling queue (ordered by priority)"]
    B --> C["Filter: run each plugin on each node"]
    C --> C1["NodeResourcesFit: requests fit?"]
    C --> C2["TaintToleration: untolerated NoSchedule taint?"]
    C --> C3["NodeAffinity and InterPodAffinity"]
    C --> C4["PodTopologySpread: maxSkew kept?"]
    C --> C5["VolumeBinding and VolumeZone"]
    C1 & C2 & C3 & C4 & C5 --> D{"Any node left?"}
    D -->|"no"| E{"Would evicting lower-priority pods help?"}
    E -->|"yes"| F["Preempt victims, retry"]
    E -->|"no"| G["Event FailedScheduling: 0/N nodes are available ... Pod stays Pending and is retried"]
    D -->|"yes"| H["Score: spread or pack, image locality, preferred rules, soft spread"]
    H --> I["Pick the highest score (ties random)"]
    I --> J["Bind: write spec.nodeName"]
    J --> K["kubelet on that node starts the containers"]
    F --> C
    G --> B
```

*Figure 1. The filter and score pipeline of the kube-scheduler.*

How to read it:

1. The scheduler watches for Pods without a node and orders them by priority.
2. For each node, every filter plugin must say yes. The first plugin to say no is the one whose reason appears in the event message.
3. If no node remains, the scheduler asks whether evicting lower-priority Pods would make one fit (preemption); if not, it records `FailedScheduling` and tries again when the cluster changes.
4. Otherwise it scores the remaining nodes, picks the best and writes the node name; the kubelet takes over.

**Alt text:** a flow from a new Pod through the queue, filters, preemption or FailedScheduling, scoring and binding to the kubelet.

### 5.2 Requests, allocatable and why "free CPU" is a bookkeeping number

Every node reports **capacity** (the machine) and **allocatable** (what Pods may use after reserving for the OS, kubelet and eviction thresholds). The scheduler keeps a running total of the **requests** of all Pods bound to the node, and a new Pod fits if `sum(requests) + new request <= allocatable` for each resource. `kubectl describe node NAME` ends with "Allocated resources" showing these totals as requests and limits. This is why an idle cluster can refuse Pods (overstated requests) and why a busy node can accept more (understated requests): right-sizing requests (C15-L24, VPA) makes scheduling honest.

### 5.3 Queues and retries

An unschedulable Pod is parked in an "unschedulable" pool and is moved back to the active queue when an event that could help it happens: a node is added or its labels or taints change, a Pod terminates and frees resources, or a PVC binds. After a long delay it is retried anyway. This is why a Pod becomes Running seconds after you remove a taint, with no action on the Pod.

## 6. Real-world engineering examples

1. **The fourth replica.** A team adds `requiredDuringScheduling` hostname anti-affinity to `orders-api` "for availability" and scales to 6 replicas on a 5-node cluster. The sixth Pod is `Pending` forever; during a node drain the situation gets worse because fewer nodes are available. They replace it with a zone `topologySpreadConstraints` (hard) and a hostname constraint (soft).
2. **Dedicated batch nodes.** A platform team taints GPU nodes `gpu=true:NoSchedule`. A data-science Deployment forgets the toleration and sits Pending, while a different team's Pod, which has a toleration but no node affinity, lands on the expensive GPU node and wastes it. The fix is both halves: toleration **and** affinity for the intended workload.
3. **The zone-bound database.** A StatefulSet's volumes were created in zone `b`; an engineer adds `nodeSelector: zone-a` copied from another manifest. The Pod is Pending with a volume node affinity conflict. The disk cannot move; the selector must be removed.
4. **Priority saves the checkout.** During a traffic spike, batch reports and `orders-api` compete for the last capacity. With `brewbase-critical` on `orders-api` and a low priority class on reports, the scheduler preempts report Pods and the API scales out; without it, the API would have waited behind them.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

The commands are for Linux (Ubuntu 24.04) on a four-node kind cluster (one control plane, three workers) created from this config. Output shown is typical.

```yaml
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: sched
nodes:
  - role: control-plane
  - role: worker
  - role: worker
  - role: worker
```

```bash
kind create cluster --config sched.yaml
kubectl label node sched-worker  topology.kubernetes.io/zone=zone-a
kubectl label node sched-worker2 topology.kubernetes.io/zone=zone-a
kubectl label node sched-worker3 topology.kubernetes.io/zone=zone-b
kubectl get nodes -L topology.kubernetes.io/zone
```

```text
NAME                  STATUS   ROLES           AGE   VERSION   ZONE
sched-control-plane   Ready    control-plane   2m    v1.37.0
sched-worker          Ready    <none>          2m    v1.37.0   zone-a
sched-worker2         Ready    <none>          2m    v1.37.0   zone-a
sched-worker3         Ready    <none>          2m    v1.37.0   zone-b
```

### 7.1 An impossible anti-affinity

```bash
kubectl create namespace demo
cat <<'EOF' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata: {name: api, namespace: demo}
spec:
  replicas: 4
  selector: {matchLabels: {app: api}}
  template:
    metadata: {labels: {app: api}}
    spec:
      affinity:
        podAntiAffinity:
          requiredDuringSchedulingIgnoredDuringExecution:
            - labelSelector: {matchLabels: {app: api}}
              topologyKey: kubernetes.io/hostname
      containers:
        - name: api
          image: docker.io/library/busybox:1.36
          command: ["sleep", "3600"]
          resources: {requests: {cpu: 10m, memory: 8Mi}}
EOF
kubectl -n demo get pods -o wide
kubectl -n demo describe pod -l app=api | grep -A2 FailedScheduling | head -4
```

```text
NAME                   READY   STATUS    RESTARTS   AGE   NODE
api-6d9c8f7b5d-4kq2m   1/1     Running   0          30s   sched-worker
api-6d9c8f7b5d-8hx7t   1/1     Running   0          30s   sched-worker3
api-6d9c8f7b5d-pl6wd   1/1     Running   0          30s   sched-worker2
api-6d9c8f7b5d-zr9vn   0/1     Pending   0          30s   <none>

Warning  FailedScheduling  ...  0/4 nodes are available: 1 node(s) had untolerated taint {node-role.kubernetes.io/control-plane: }, 3 node(s) didn't match pod anti-affinity rules.
```

Three nodes hold one Pod each, the control plane is tainted, so the fourth Pod has nowhere to go. The numbers add up: 1 + 3 = 4.

### 7.2 Replace it with spread constraints

```bash
kubectl -n demo patch deployment api --type=json -p='[
 {"op":"remove","path":"/spec/template/spec/affinity"},
 {"op":"add","path":"/spec/template/spec/topologySpreadConstraints","value":[
  {"maxSkew":1,"topologyKey":"topology.kubernetes.io/zone","whenUnsatisfiable":"DoNotSchedule","labelSelector":{"matchLabels":{"app":"api"}}},
  {"maxSkew":1,"topologyKey":"kubernetes.io/hostname","whenUnsatisfiable":"ScheduleAnyway","labelSelector":{"matchLabels":{"app":"api"}}}]}]'
kubectl -n demo rollout status deploy/api
kubectl -n demo get pods -o custom-columns=NAME:.metadata.name,NODE:.spec.nodeName
```

All four Pods run, two in zone `a` (one on each zone-a node, because of the soft hostname constraint) and two in zone `b` (both on the single zone-b node). Verify the zone split by comparing node names with the zone labels.

### 7.3 Taint a node, then tolerate it

```bash
kubectl taint node sched-worker3 dedicated=batch:NoSchedule
cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata: {name: batchjob, namespace: demo}
spec:
  nodeSelector: {kubernetes.io/hostname: sched-worker3}
  containers:
    - name: batch
      image: docker.io/library/busybox:1.36
      command: ["sleep", "3600"]
EOF
kubectl -n demo describe pod batchjob | grep -A1 FailedScheduling
```

```text
Warning  FailedScheduling  ...  0/4 nodes are available: 1 node(s) had untolerated taint {node-role.kubernetes.io/control-plane: }, 1 node(s) had untolerated taint {dedicated: batch}, 2 node(s) didn't match Pod's node affinity/selector.
```

The Pod is Pending: the selector allows only `sched-worker3`, and that node repels it. Existing Pods on `sched-worker3` were not evicted because `NoSchedule` affects only new placement. Add this block under `spec` (delete and recreate the Pod, because most Pod fields cannot be edited) and it schedules at once:

```yaml
  tolerations:
    - {key: dedicated, operator: Equal, value: batch, effect: NoSchedule}
```

Remove the taint with the trailing minus when done: `kubectl taint node sched-worker3 dedicated=batch:NoSchedule-`. A `NoExecute` taint would also evict running Pods without a toleration, so try that only on a scratch cluster.

### 7.4 Resources: a Pod that asks for too much

```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata: {name: big, namespace: demo}
spec:
  containers:
    - name: big
      image: docker.io/library/busybox:1.36
      command: ["sleep", "1"]
      resources: {requests: {cpu: "64"}}
EOF
kubectl -n demo describe pod big | grep -A1 FailedScheduling
```

```text
Warning  FailedScheduling  ...  0/4 nodes are available: 1 node(s) had untolerated taint {...}, 3 Insufficient cpu. preemption: 0/4 nodes are available: 1 Preemption is not helpful for scheduling, 3 No preemption victims found for incoming pod.
```

`Insufficient cpu` means requests, not usage. Compare with `kubectl describe node sched-worker | grep -A8 "Allocated resources"`.

### 7.5 Priority and preemption in one minute

Create a `PriorityClass` with a high value, then a Deployment that requests more CPU than is left on a node but uses that class: the scheduler evicts a lower-priority Pod (you will see `Preempted` events) and schedules the new one. Use small clusters and small requests so the effect is easy to see; on a shared cluster, do not experiment with priorities.

## 8. Hands-on lab

**Lab C15-LAB23, Break the cluster: everything is Pending** (tier `local-k8s`, free, about 90 minutes, **broken start**). Folder: `labs/LAB23_Break_The_Cluster_Everything_Is_Pending/`.

`setup.sh` creates a **four-node kind cluster** (one control plane, three workers), labels the workers with simulated zones (`zone-a`, `zone-a`, `zone-b`) and deploys stand-in Brewbase workloads in which **five different problems** keep Pods from running: an untolerated taint, an impossible required anti-affinity, an oversized CPU request, a zone-bound volume combined with a conflicting `nodeSelector`, and an exhausted ResourceQuota (the Pods are never even created). You will:

1. List what is wrong: `kubectl get pods -A`, then `describe` and read each `FailedScheduling` message, and the ReplicaSet events for the quota case.
2. Fix each cause with the smallest change that preserves intent.
3. Spread `orders-api` and `inventory-api` across zones with `topologySpreadConstraints`.
4. Run `check.sh`: all Deployments available and the APIs running in at least two zones.

`solution.sh` applies the reference fixes. The **SIM-K8S** scheduler simulation (coming on the website) will let you place Pods with affinity, taints and priorities and see each filter's verdict.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Pod `Pending`, message `untolerated taint` | Node taint without toleration | Add the toleration, or remove the taint if it is stale |
| Pod `Pending`, `Insufficient cpu/memory` | Requests too large for any node's remaining allocatable | Lower requests (right-size), add nodes, or free resources; check "Allocated resources" |
| `didn't match Pod's node affinity/selector` | Label typo, or label not on any node | `kubectl get nodes --show-labels`; fix the selector or label the node |
| Some replicas Pending with required anti-affinity | More replicas than free topology domains | Use `preferred` or topology spread |
| `didn't match pod topology spread constraints` | `DoNotSchedule` with too few domains or labels missing on nodes | Check the topology label exists on nodes; relax `maxSkew` or use `ScheduleAnyway` |
| `volume node affinity conflict` | Bound PV lives in another zone than the Pod's allowed nodes | Remove conflicting selectors; use `WaitForFirstConsumer` StorageClasses |
| Deployment `0/N`, no Pods, ReplicaSet `exceeded quota` | ResourceQuota exhausted | `kubectl describe quota`; lower requests or raise the quota deliberately |
| Pod keeps getting evicted and recreated | Preemption by higher-priority Pods, or a `NoExecute` taint | Check events for `Preempted`; review PriorityClasses and taints |
| Pod unschedulable after cordoning | `node.kubernetes.io/unschedulable` | `kubectl uncordon` |
| Pods bunch on one node after a rollout | No spread constraints, or stale `labelSelector` | Add `topologySpreadConstraints` with `matchLabelKeys: [pod-template-hash]` |

## 10. Best practices

- **Always set resource requests** from measurement; they are the scheduler's only input about size (C15-L07, C15-L24).
- **Spread replicas with `topologySpreadConstraints`**: hard across zones, soft across nodes. Prefer them to `required` anti-affinity for the common case.
- **Use taints for dedicated nodes and tolerations plus affinity on the workloads that belong there.**
- **Keep a small set of PriorityClasses** (for example critical, default, batch), and never put application Pods in `system-*` classes.
- **Use `WaitForFirstConsumer` for zonal storage** so volumes are created where Pods land.
- **Read the whole `FailedScheduling` message and add up the numbers**; fix the largest group first.
- **Record placement intent in Git** (Helm values, Kustomize patches) so nobody copy-pastes a stale `nodeSelector`.
- **Remember that scheduling is a one-time decision**; use the descheduler, PDBs and autoscaling (C15-L24, C15-L25) to keep the cluster balanced over time.

## 11. Knowledge check

1. Which value does the scheduler use to decide whether a Pod fits on a node? (a) live CPU usage (b) limits (c) requests (d) the node's capacity.
2. A `FailedScheduling` event says `0/5 nodes are available: 2 Insufficient memory, 3 node(s) had untolerated taint {dedicated: gpu}`. List the checks you perform and the two possible fixes for the second clause.
3. Why can a Deployment with `requiredDuringSchedulingIgnoredDuringExecution` hostname anti-affinity and 5 replicas never be fully running on a cluster with 4 schedulable nodes, and what would you use instead?
4. Compute: four zones hold 3, 3, 1 and 2 matching Pods. What is the skew of each zone, and in which zones may a new Pod go with `maxSkew: 1` and `DoNotSchedule`?
5. Explain the difference between a taint with effect `NoSchedule` and `NoExecute`, and say what you must add to a Pod so it can run on a node tainted `dedicated=batch:NoSchedule` *and* is guaranteed to land only there.
6. What does `IgnoredDuringExecution` mean in `requiredDuringSchedulingIgnoredDuringExecution`?
7. A Deployment shows `0/3` ready and `kubectl get pods` returns nothing. Which two causes from this lesson fit, and which command distinguishes them from a scheduling problem?
8. When does a high-priority Pod preempt others, and when does it not?
9. Scenario: a StatefulSet Pod is Pending with `node(s) didn't match PersistentVolume's node affinity`. Describe how you find the PV's zone and what you change.

Answers are in `exercises/L23_answers.md`.

## 12. Practical assignment

On a four-node kind cluster with simulated zones `zone-a` (two nodes) and `zone-b` (one node) plus one control-plane node:

1. Deploy `checkout` (5 replicas) so that no zone holds more than 3 and no node more than 2, and show the placement.
2. Reserve the `zone-b` node for a `batch` workload using a taint, a toleration and a node affinity. Show that `checkout` avoids it and `batch` runs only there.
3. Create two PriorityClasses (`brewbase-critical`, 100000, and `brewbase-batch`, 1000, with `preemptionPolicy: Never`), fill the cluster with batch Pods that have requests, then show a critical Pod preempting a batch Pod. Describe the events.
4. Produce a one-page "Pending triage" table: for each of five messages from this lesson, the cause, the command to confirm it and the fix.

Acceptance criteria: output of `kubectl get pods -o wide` plus zone labels proves the spread limits; taint, toleration and affinity are all present; the preemption events are quoted; the table covers resources, taint, affinity, volume topology and quota. Hints: `exercises/L23_hints.md`; reference solution: `exercises/L23_solution.md`.

## 13. Lesson summary

- The scheduler filters nodes (resources via requests, taints, affinity, topology spread, volumes), scores the rest and binds the Pod; the kubelet then starts it.
- `FailedScheduling` messages are accounting: the numbers add up to the node count and each clause names a filter.
- Constrain placement with `nodeSelector`, node affinity (required or preferred), pod affinity and anti-affinity with a `topologyKey`, and topology spread constraints (`maxSkew`, `whenUnsatisfiable`).
- Taints repel and tolerations permit; combine with affinity to dedicate nodes. `NoExecute` also evicts.
- PriorityClasses order the queue and enable preemption; keep them few.
- Pending can also come from zone-bound volumes and from quotas (where Pods are never created at all).
- Placement is decided once; keep it balanced with the descheduler, PDBs and autoscaling. C15-L24 covers pod autoscaling and C15-L25 node autoscaling and disruption.

## 14. Further learning

- Kubernetes documentation (`k8s_docs`): the "Scheduling, Preemption and Eviction" section, https://kubernetes.io/docs/home/ (Kubernetes project).
- A visual guide on troubleshooting Kubernetes deployments (`learnk8s_troubleshooting`), https://learnkube.com/troubleshooting-deployments (LearnKube).
- kind (`kind`): multi-node cluster configuration used for the lab, https://kind.sigs.k8s.io/ (Kubernetes SIG Testing).
- Optional: C15-L13 for StorageClasses and volume binding modes, and C15-L27 for the general workload troubleshooting method.

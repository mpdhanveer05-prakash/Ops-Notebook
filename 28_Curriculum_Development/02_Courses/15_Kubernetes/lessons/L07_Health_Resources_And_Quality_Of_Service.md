---
id: C15-L07
course: C15
module: C15-M2
title: Health, resources and quality of service
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L06]
environment: local-k8s
cost: "Free. kind and kubectl on a laptop or VM; public images only."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "kind v0.33.0", "kubectl v1.37.0", "python3 (check script only)"]
diagrams: [C15-D06]
labs: [C15-LAB07]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Health, resources and quality of service

## 1. Lesson introduction

Brewbase `orders-api` has been in production for a week. Monday morning the on-call phone rings: "orders fail intermittently". Looking at the cluster, the pods show `RESTARTS 14`, then `RESTARTS 15`. Nothing in the application logs explains it. The cause turns out to be a liveness probe that sometimes takes longer than its one-second timeout when the database is busy; Kubernetes kills healthy containers, which makes the database busier, which makes more probes time out. A different team has the opposite problem: their `.NET` API needs 30 seconds to start, and every deployment fails with `CrashLoopBackOff` because the liveness probe starts checking after 10 seconds. A third team's pods are evicted every night when a batch job runs on the same nodes, and nobody knows why theirs are chosen first.

All three are about **health signals** and **resources**: how Kubernetes decides that a container is alive, that it is ready to receive traffic, and how much CPU and memory it may use and is guaranteed. These settings are the difference between a cluster that heals real failures and one that creates failures of its own. They also determine which pods are scheduled, throttled, killed or evicted when the cluster is under pressure.

You will learn the three probes and what each does to traffic and restarts, requests and limits and how CPU and memory behave differently when a limit is hit, the three Quality of Service classes and the eviction order they produce, LimitRange and ResourceQuota for a namespace, and how to diagnose restart loops and unready pods. The lab is a **broken-cluster lab**: Brewbase is deployed with several faults and you find them starting from the symptom.

**The problem this lesson solves:** wrong probe and resource settings cause restart storms, dropped traffic, throttled or killed containers and unpredictable evictions, and the symptoms ("orders fail intermittently") do not name the cause.

## 2. Prerequisites

- [C15-L06](L06_Configuration_And_Secrets.md): ConfigMaps (the lab's failure switches arrive as config).
- [C15-L04](L04_Pods_The_Unit_Of_Scheduling.md) and [C15-L05](L05_Deployments_ReplicaSets_And_Rolling_Updates.md): pod states, restart back-off, rollouts and readiness.
- [C12-L06](../../12_Docker/lessons/L06_Diagnosing_Containers_That_Crash_Exit_Or_Hang.md): exit codes (137) and out-of-memory kills; [C12-L02](../../12_Docker/lessons/L02_Building_A_Container_By_Hand_With_Namespaces_Cgroups_And_Overlayfs.md): cgroups.

**Self-check:**

1. What does exit code 137 mean? (128 + 9: SIGKILL, commonly the kernel's OOM killer or a stop timeout.)
2. Which Linux feature limits a container's memory? (The cgroup memory controller: `memory.max` in cgroup v2.)
3. What is a health check endpoint for? (To let a caller or orchestrator ask the application whether it is working.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure startup, readiness and liveness probes and explain how each affects traffic and restarts.
2. Set CPU and memory requests and limits and explain scheduling, CPU throttling and OOM kill behaviour.
3. Classify pods into QoS classes and predict eviction order under node pressure.
4. Apply LimitRange and ResourceQuota to a namespace.
5. Diagnose restart loops and unready pods caused by probe and resource misconfiguration.

## 4. Conceptual explanation

### 4.1 Three probes, three questions

A **probe** is a check the kubelet runs against a container. Each of the three kinds answers a different question and triggers a different action.

| Probe | Question | If it fails | Typical use |
|---|---|---|---|
| **Startup** | Has the application finished starting? | the container is **killed and restarted** after `failureThreshold` failures | slow-starting applications; replaces long `initialDelaySeconds` |
| **Readiness** | Can it serve traffic **right now**? | the pod is marked **not Ready** and **removed from Service endpoints**; no restart | warm-up, temporary overload, dependency outage |
| **Liveness** | Is it stuck beyond recovery? | the container is **killed and restarted** | deadlocks that the process cannot fix itself |

The order is fixed: while a **startup probe** is defined and has not yet succeeded, the kubelet runs *only* it; liveness and readiness are disabled. Once startup succeeds, liveness and readiness run for the rest of the container's life.

```mermaid
%% C15-D06 Probes and their effect on traffic and restarts
%% Used in: C15-L07. Alt text: A flowchart of the three probes. A container starts; while the startup probe is running, liveness and readiness are disabled. If the startup probe fails past its failure threshold the container is killed and restarted. Once it succeeds, the liveness probe runs: a failure restarts the container. The readiness probe runs in parallel: a failure removes the pod from Service endpoints without restarting it, and a success adds it back.
flowchart TD
    S["Container starts"] --> SP{"Startup probe<br/>(if defined) succeeds?"}
    SP -- "not yet, within<br/>failureThreshold x period" --> SP
    SP -- "fails past threshold" --> K["kubelet kills the container<br/>restartPolicy applies"]
    SP -- "succeeds" --> RUN["Liveness and readiness probes start"]
    RUN --> L{"Liveness probe<br/>succeeds?"}
    L -- "fails failureThreshold times" --> K
    L -- "succeeds" --> L
    RUN --> R{"Readiness probe<br/>succeeds?"}
    R -- "succeeds" --> IN["Pod is Ready:<br/>in Service endpoints,<br/>receives traffic"]
    R -- "fails" --> OUT["Pod is NotReady:<br/>removed from endpoints,<br/>NOT restarted"]
    OUT --> R
    IN --> R
    K --> S
```

*Figure C15-D06. What each probe does to restarts and to traffic.*

1. After a container starts, an optional startup probe runs alone until it succeeds.
2. If it fails more than `failureThreshold` times, the container is killed and restarted according to `restartPolicy`.
3. When it succeeds, the liveness and readiness probes start in parallel and keep running.
4. A failing liveness probe (after its own threshold) kills the container.
5. A failing readiness probe only removes the pod from Service endpoints; the container keeps running and is added back when the probe succeeds again.

*Alt text: a flowchart in which a startup probe gates liveness and readiness, liveness failures restart the container, and readiness failures only remove the pod from traffic.*

**Probe mechanisms.** Each probe uses one handler:

- `httpGet`: an HTTP request to a path and port; any status from 200 to 399 is success.
- `tcpSocket`: success if the TCP connection opens.
- `exec`: runs a command in the container; exit code 0 is success.
- `grpc`: calls the standard gRPC health-check service on a port.

**Timing fields** (the defaults are in brackets): `initialDelaySeconds` (0), `periodSeconds` (10), `timeoutSeconds` (1), `successThreshold` (1; only readiness may be higher), `failureThreshold` (3). The time a probe waits before declaring failure is roughly `failureThreshold × periodSeconds` (plus timeouts). A startup probe with `periodSeconds: 5` and `failureThreshold: 12` gives the application **60 seconds** to start; one with `failureThreshold: 3` gives only 15.

```yaml
startupProbe:
  httpGet: {path: /healthz, port: 5000}
  periodSeconds: 5
  failureThreshold: 12        # 12 x 5 s = up to 60 s to start
readinessProbe:
  httpGet: {path: /readyz, port: 5000}
  periodSeconds: 5
  timeoutSeconds: 2
livenessProbe:
  httpGet: {path: /healthz, port: 5000}
  periodSeconds: 10
  timeoutSeconds: 2
  failureThreshold: 3
```

### 4.2 Designing health endpoints: what each should check

Brewbase services expose `/healthz` (liveness) and `/readyz` (readiness), a convention this lesson follows.

- **Liveness** should answer "is this process able to make progress?" It should check **only the process itself**, cheaply (it can respond). It should **not** check dependencies such as the database or another service.
- **Readiness** should answer "can I usefully handle a request now?" It may check **critical, local readiness**: caches warmed, migrations done, a connection pool established. Checking a shared dependency is debatable: if the database is down, taking every pod out of rotation makes the outage total and visible; keeping them in rotation returns errors. Choose deliberately and document it.
- **Startup** should check the same thing as liveness; it just gives slow starters more time.

Common anti-patterns:

| Anti-pattern | What happens | Better |
|---|---|---|
| Liveness probe checks the database | the database slows down and **all** pods are restarted at once, which adds load: a cascading failure | liveness checks only the process; let readiness or alerts show dependency trouble |
| Liveness and readiness are the same endpoint with the same thresholds | a transient overload both removes the pod and kills it | distinct endpoints and looser liveness thresholds |
| A long `initialDelaySeconds` instead of a startup probe | slow starts are tolerated but real crashes are also detected late | use `startupProbe` |
| `timeoutSeconds: 1` on a busy service | probes fail under load, then restart storms | measure typical latency; allow margin |
| A heavy probe (full request path, large query) | the probe itself loads the service | a cheap endpoint |
| Probe port different from the application's port | the kubelet kills a healthy container forever | test the probe by hand: `kubectl exec ... -- wget -qO- localhost:PORT/healthz` |
| No readiness probe | traffic arrives before the app is ready; rollouts "succeed" with bad pods | always define readiness |

Rollouts depend on readiness (C15-L05): a bad version that fails readiness stalls the rollout and leaves the old pods serving. Brewbase has a switch `DROP_READINESS` that makes `/readyz` fail on purpose, and you will see its effect: pods `Running` but `READY 0/1`, no endpoints, and users get 503s.

### 4.3 Requests and limits

Each container may declare, for CPU and memory (and `ephemeral-storage`):

- **`requests`**: the amount the scheduler **reserves** for the container. A pod is placed on a node only if the sum of requests of all its pods fits within the node's **allocatable** resources. Requests also set the container's CPU share when the node is busy.
- **`limits`**: the **ceiling the kernel enforces**.

```yaml
resources:
  requests: {cpu: 100m, memory: 128Mi}
  limits:   {cpu: 500m, memory: 256Mi}
```

**Units.** CPU is measured in cores: `1` is one vCPU/core, `500m` is half a core (`m` = millicores; `100m` = 0.1 core). Memory is in bytes with suffixes: `Mi` and `Gi` are binary (1 Mi = 1,048,576 bytes), `M` and `G` are decimal. So `128Mi` = 134,217,728 bytes while `128M` = 128,000,000 bytes: close, but not the same, and mixing them up is a classic error. A bare `128` means 128 *bytes*.

**Scheduling arithmetic.** If a node has 3,800m of allocatable CPU and each pod requests 250m, at most `floor(3800 / 250) = 15` pods fit, no matter how little CPU they actually use. If a pod requests more than any node can provide it stays `Pending` with `Insufficient cpu` (C15-L23). Requests too high waste money; too low overload nodes.

**What happens at the limit differs for the two resources:**

- **CPU is compressible.** Exceeding the limit **throttles** the container: the kernel's CFS bandwidth control gives it a quota of CPU time per 100 ms period (a limit of `200m` means 20 ms per 100 ms). The process slows down but is not killed. Throttling shows up as latency, not as errors, which makes it hard to spot; look at the cgroup's `cpu.stat` (`nr_throttled`) or the metric `container_cpu_cfs_throttled_periods_total`.
- **Memory is not compressible.** If a container exceeds its **memory limit**, the kernel's OOM killer kills it (SIGKILL), the kubelet records `Reason: OOMKilled` and exit code **137**, and the restart policy brings it back. With cgroup v2 Kubernetes asks the kernel to kill the whole container together. Memory *requests* matter for scheduling and eviction, but only the *limit* causes the OOM kill (or the node running out of memory altogether).

Practical sizing (a method, not a law): measure the real usage under realistic load (C15-L24, C25), set the **request near typical usage** (p50 to p90 for steady services), set the **memory limit with headroom over the observed peak** (often with request equal to limit for memory so the container is not surprised), and decide about a CPU limit deliberately: many teams set CPU requests but **no CPU limit**, to avoid throttling bursts, while multi-tenant clusters may still require limits for fairness. Whatever you choose, record the reason.

### 4.4 Quality of Service classes and eviction

Kubernetes derives a **QoS class** for each pod from its requests and limits; you do not set it directly (`kubectl get pod -o jsonpath='{.status.qosClass}'`):

| Class | Rule | Meaning |
|---|---|---|
| **Guaranteed** | every container (including init) has CPU and memory requests **and** limits, and requests equal limits | most protected |
| **Burstable** | at least one request or limit is set, but not Guaranteed | in between |
| **BestEffort** | no requests or limits at all | first to go |

When a node runs low on a resource, two different mechanisms free it, and both consult QoS:

1. **Kernel OOM killer** (immediate, per container): when memory is exhausted it picks processes by an *OOM score* that Kubernetes adjusts by class: Guaranteed containers get a strongly negative adjustment (very unlikely victims), BestEffort a strongly positive one, and Burstable containers a value that grows as their memory use exceeds their request.
2. **Node-pressure eviction** (kubelet, graceful): when a signal crosses a threshold (for example `memory.available` below its hard threshold, or `nodefs.available`, `pid.available`), the kubelet **evicts whole pods** to reclaim resources. It ranks candidates by *whether their usage exceeds their requests*, then by pod priority (C15-L23), then by how far above request they are. In practice: pods using more than they requested go first (BestEffort and over-request Burstable), Guaranteed pods last. An evicted pod is marked `Failed` with reason `Evicted`; a Deployment replaces it elsewhere.

The consequence: **BestEffort pods are the first to be sacrificed**, and "nightly evictions" usually mean pods with no or low requests sharing a node with a hungry batch job.

### 4.5 Resizing a running pod

Changing a container's resources used to require recreating the pod. **In-place Pod resize** (stable since Kubernetes 1.35) lets you change CPU and memory requests and limits of running containers through the pod's `resize` subresource, often without a restart:

```bash
kubectl patch pod orders-api-xyz --subresource resize --patch \
  '{"spec":{"containers":[{"name":"orders-api","resources":{"requests":{"cpu":"250m"},"limits":{"cpu":"500m"}}}]}}'
```

Each container can set a `resizePolicy` per resource: `NotRequired` (apply without restarting, the default) or `RestartContainer` (restart to apply, appropriate for runtimes that cannot change memory on the fly, such as many JVM and Node.js applications). Limits: the node must have room (the resize can be `Deferred` or `Infeasible`; read the pod conditions such as `PodResizePending` and `PodResizeInProgress`), the QoS class cannot change, and a Deployment's template is *not* changed, so a new pod comes back with the old values unless you also update the template. Vertical autoscaling (C15-L24) builds on this.

### 4.6 LimitRange and ResourceQuota

Two namespace-level objects keep resource use sane.

**LimitRange** sets **defaults and bounds per container or pod** in its namespace, applied when a pod is created:

```yaml
apiVersion: v1
kind: LimitRange
metadata: {name: defaults, namespace: brewbase}
spec:
  limits:
    - type: Container
      defaultRequest: {cpu: 50m, memory: 64Mi}
      default:        {cpu: 250m, memory: 128Mi}
      min:            {cpu: 10m,  memory: 16Mi}
      max:            {cpu: "2",  memory: 1Gi}
```

A container that declares nothing receives the defaults (so it is no longer BestEffort); a container outside `min`/`max` is rejected at admission.

**ResourceQuota** caps the **total** a namespace may use or the **number** of objects:

```yaml
apiVersion: v1
kind: ResourceQuota
metadata: {name: team-quota, namespace: brewbase}
spec:
  hard:
    requests.cpu: "4"
    requests.memory: 8Gi
    limits.memory: 16Gi
    pods: "40"
    count/deployments.apps: "10"
```

Rules that surprise people: if a quota covers a compute resource (for example `requests.cpu`), **every new pod must specify it** or be rejected (`must specify requests.cpu`), so pair quotas with a LimitRange that supplies defaults. A quota blocks **creation**, not existing pods. When a Deployment cannot create a pod because of a quota, the *ReplicaSet* records a `FailedCreate` event (`exceeded quota: ...`) and the Deployment shows fewer ready replicas, with no pod object to inspect. Look with `kubectl describe rs` and `kubectl describe resourcequota`. The error is also easy to miss because the pod never exists to show `Pending`.

### 4.7 Diagnosing restart loops and unready pods

| Observation | Meaning | Command | Typical fix |
|---|---|---|---|
| `Last State: Terminated, Reason: OOMKilled, Exit Code 137` | exceeded memory limit | `kubectl describe pod` | fix leak or raise limit with evidence |
| Events: `Liveness probe failed: ... connection refused` then `Killing` | liveness probe wrong (port, path, too strict) or app really dead | `kubectl describe pod`; run the probe by hand | correct the probe; loosen thresholds |
| Events: `Startup probe failed` repeatedly | start-up window too short | measure start-up time | raise `failureThreshold` x `periodSeconds` |
| `READY 0/1`, `Running`, events `Readiness probe failed` | app not ready, or probe wrong | `describe`; check the path and port | fix the app or probe |
| `Running` but no endpoints | readiness failing for every pod | `kubectl get endpointslices -l kubernetes.io/service-name=...` | as above |
| Exit code 1/2 shortly after start | crash on start (config, missing dependency) | `logs --previous` | fix config |
| Deployment shows fewer pods than `replicas` and no Pending pods | quota or admission rejection | `describe rs` events, `describe resourcequota` | raise quota, fix request |
| Pods `Evicted` | node pressure | `describe pod` message, `kubectl describe node` conditions | requests, QoS, node capacity |
| Latency high, no restarts | CPU throttling | `cpu.stat` or throttling metric | raise or remove CPU limit |

Work from **evidence to cause**: read the last state and events first, then check the specific setting; change one thing and observe.

## 5. Architecture and working principles

### 5.1 Where each setting is enforced

| Setting | Who acts | Mechanism |
|---|---|---|
| Probes | **kubelet** on the node | runs the check on a timer (HTTP request from the node to the pod IP, TCP connect, `exec` through the runtime, gRPC); updates the pod's container status and `Ready` condition |
| Readiness result | **EndpointSlice controller** and kube-proxy | a pod that is not Ready is marked not-ready in its EndpointSlice; kube-proxy stops routing to it (C15-L09) |
| Liveness / startup failure | **kubelet** | kills the container through the runtime; `restartPolicy` and back-off apply (C15-L04) |
| CPU request | **kernel scheduler** (cgroup `cpu.weight`) | proportional share when CPUs are contended |
| CPU limit | **kernel CFS bandwidth** (cgroup `cpu.max`) | a `200m` limit becomes `20000 100000`: 20,000 microseconds of CPU per 100,000 microsecond period; beyond it the container's threads wait for the next period |
| Memory limit | **kernel cgroup** (`memory.max`) | allocations beyond it trigger an OOM kill of the container |
| Memory/CPU requests (placement) | **kube-scheduler** | filters nodes whose free allocatable is below the pod's requests |
| Quota and LimitRange | **API server admission** | rejects or defaults at creation time |
| Eviction | **kubelet** | monitors node signals and evicts pods by QoS and usage |

Because the probe request comes **from the kubelet on the node**, an `httpGet` probe does not go through a Service or a network policy hop; it reaches the pod IP directly. That is why network policies that default-deny must still allow the node to reach probe ports in some CNI configurations (C15-L22).

### 5.2 Request, limit and usage on one node

Imagine a node with 4 CPU cores and 8 GiB. System daemons and the kubelet reserve part of it, leaving, say, 3,800m CPU and 7.2 GiB **allocatable** (the exact numbers appear in `kubectl describe node`). The scheduler places pods until their **requests** add up to those totals; real **usage** may be lower, which is why a busy cluster can look idle and still refuse pods (`Insufficient cpu`), and why a node full of pods with small requests but large real usage runs into memory pressure and eviction. Limits are independent of placement: a pod may have limits far above its requests (Burstable), which is exactly the case that gets evicted or OOM-killed first when many pods burst together.

## 6. Real-world engineering examples

Illustrative scenarios.

**Example 1: the cascading liveness probe.** `orders-api` had a liveness probe that ran a database query. During a database failover all pods failed liveness at once, were restarted together, and then hammered the recovering database with reconnections. The fix: liveness checks only the process; readiness reflects database connectivity; the application retries with back-off. The next failover caused errors for 20 seconds instead of ten minutes.

**Example 2: the slow starter.** The `.NET` inventory service needs 25 to 30 seconds on a cold node. With `initialDelaySeconds: 10` and `failureThreshold: 3` at `periodSeconds: 5`, liveness killed it at second 25 every time, producing a permanent `CrashLoopBackOff`. A startup probe with a 60-second window (`failureThreshold: 12`, `periodSeconds: 5`) fixed it without loosening liveness.

**Example 3: the leak under a limit.** A memory leak that the team saw as a slowly rising line on a dashboard became a repeating `OOMKilled` once a 256Mi limit was added. Raising the limit would only delay the kills; the team kept the limit, alerted on restarts, and fixed the leak. The limit turned a slow, invisible degradation into a visible, bounded failure.

**Example 4: the missing worker.** A new `worker` Deployment showed `0/1` ready and no pods at all. `kubectl describe rs` revealed `exceeded quota: lab-quota, requested: pods=1, used: pods=5, limited: pods=5`. Nobody had been told that the namespace quota was full: capacity planning is part of operating shared clusters, and the quota event should have been an alert.

**Example 5: nightly evictions.** `inventory-api` pods without requests (BestEffort) were evicted when a batch job ran on the same node. After setting requests and limits (Burstable, then Guaranteed for the critical services) the evictions moved to the batch pods.

## 7. Technical demonstration

For **Ubuntu 24.04**, kind cluster `c15-lab07-demo` (or the lab cluster after you finish it). Outputs are typical, not captured.

### 7.1 A pod that kubelet kills for the wrong port

```yaml
apiVersion: v1
kind: Pod
metadata: {name: badprobe}
spec:
  containers:
    - name: web
      image: nginx:1.30.6-alpine
      livenessProbe:
        httpGet: {path: /, port: 8080}       # nginx listens on 80
        initialDelaySeconds: 3
        periodSeconds: 3
        failureThreshold: 2
```

```bash
kubectl apply -f badprobe.yaml
kubectl get pod badprobe -w
kubectl describe pod badprobe | sed -n '/Events:/,$p'
```

```text
badprobe   1/1   Running   0   10s
badprobe   1/1   Running   1 (2s ago)   16s
Warning  Unhealthy  Liveness probe failed: Get "http://10.244.1.5:8080/": dial tcp 10.244.1.5:8080: connect: connection refused
Normal   Killing    Container web failed liveness probe, will be restarted
```

The container is healthy; the probe is wrong. Always try the probe command yourself (`kubectl exec badprobe -- wget -qO- http://localhost:80/`).

### 7.2 Readiness removes endpoints; liveness restarts

Create a Deployment with two replicas and a readiness probe on a file that you can create and remove (`exec: cat /tmp/ready`), plus a Service:

```bash
kubectl exec <pod-a> -- rm /tmp/ready
kubectl get pods
kubectl get endpointslices -l kubernetes.io/service-name=demo -o jsonpath='{range .items[*].endpoints[*]}{.addresses[0]}{" ready="}{.conditions.ready}{"\n"}{end}'
```

```text
demo-7d9f-aaaaa   0/1   Running   0   2m        # not Ready, same container, RESTARTS 0
10.244.1.7 ready=false
10.244.2.4 ready=true
```

The pod stays running and is just taken out of rotation. Put the file back (`touch /tmp/ready`) and it rejoins.

### 7.3 A startup window that is too short

Run a container that sleeps 25 seconds before listening, with a startup probe of `periodSeconds: 5`, `failureThreshold: 3` (15 s window): `kubectl describe pod` shows `Startup probe failed` and the container restarts forever. Raise `failureThreshold` to 12 (60 s) and it starts, then liveness and readiness take over. This is exactly the second fault of the lab.

### 7.4 Memory limit and OOMKilled

```bash
kubectl run hog --image=busybox:1.37.0 --restart=Never \
  --overrides='{"spec":{"containers":[{"name":"hog","image":"busybox:1.37.0","command":["sh","-c","tail /dev/zero"],"resources":{"limits":{"memory":"32Mi"}}}]}}'
kubectl get pod hog -w
kubectl get pod hog -o jsonpath='{.status.containerStatuses[0].state.terminated.reason}{" "}{.status.containerStatuses[0].state.terminated.exitCode}{"\n"}'
kubectl delete pod hog
```

```text
hog   0/1   OOMKilled   0   5s
OOMKilled 137
```

`tail /dev/zero` reads a stream with no newlines and keeps buffering it, growing without bound until the limit is reached; the container is killed with exit code 137 (128 + 9).

### 7.5 QoS classes

Save three pods in one file, `qos.yaml`:

```yaml
apiVersion: v1
kind: Pod
metadata: {name: q-best}
spec:
  containers:
    - {name: c, image: "nginx:1.30.6-alpine"}
---
apiVersion: v1
kind: Pod
metadata: {name: q-burst}
spec:
  containers:
    - name: c
      image: "nginx:1.30.6-alpine"
      resources:
        requests: {cpu: 50m}
        limits: {cpu: 100m}
---
apiVersion: v1
kind: Pod
metadata: {name: q-guar}
spec:
  containers:
    - name: c
      image: "nginx:1.30.6-alpine"
      resources:
        requests: {cpu: 100m, memory: 64Mi}
        limits: {cpu: 100m, memory: 64Mi}
```

```bash
kubectl apply -f qos.yaml
kubectl get pods -o custom-columns=NAME:.metadata.name,QOS:.status.qosClass
```

```text
NAME      QOS
q-best    BestEffort
q-burst   Burstable
q-guar    Guaranteed
```

Notice that `q-burst` is Burstable even though it has a CPU request and limit, because it has no memory settings at all. Delete the pods afterwards (`kubectl delete -f qos.yaml`).

### 7.6 Quota rejection and LimitRange defaults

```bash
kubectl create namespace quota-demo
kubectl -n quota-demo create quota q --hard=pods=2,requests.cpu=200m
kubectl -n quota-demo run a --image=nginx:1.30.6-alpine --overrides='{"spec":{"containers":[{"name":"a","image":"nginx:1.30.6-alpine","resources":{"requests":{"cpu":"100m"}}}]}}'
kubectl -n quota-demo run b --image=nginx:1.30.6-alpine           # rejected: must specify requests.cpu
```

```text
Error from server (Forbidden): pods "b" is forbidden: failed quota: q: must specify requests.cpu
```

Add a LimitRange with `defaultRequest.cpu: 50m` and the same command succeeds; the third pod then fails with `exceeded quota` once `pods=2` or `requests.cpu=200m` is reached. Clean up with `kubectl delete namespace quota-demo`.

### 7.7 Look at the cgroup values

On the node (kind: `docker exec c15-lab07-worker sh`), find a container's cgroup and read `cpu.max` and `memory.max`:

```bash
docker exec c15-lab07-worker sh -c 'cat /sys/fs/cgroup/kubepods.slice/kubepods-burstable.slice/*/cpu.max 2>/dev/null | sort | uniq -c'
```

For a `200m` limit expect `20000 100000`; `max 100000` means "no limit". The exact path depends on the QoS class and pod UID, so use `find /sys/fs/cgroup -name cpu.max` if the glob matches nothing.

## 8. Hands-on lab

**C15-LAB07: Break the cluster: the API keeps restarting** (tier: local-k8s, free, about 90 to 120 minutes, **broken start**). Full instructions: `labs/LAB07_Break_The_Cluster_The_API_Keeps_Restarting/README.md`.

`setup.sh` deploys Brewbase stand-ins with several faults that you are not told about: a probe problem, a start-up window problem, a memory problem and a quota problem, hidden behind the symptom "orders fail intermittently". Starting from that symptom, you diagnose and fix all of them, set sensible requests and limits, and write an incident note. Success: zero restarts under load for the observation window and all pods Ready.

```bash
cd labs/LAB07_Break_The_Cluster_The_API_Keeps_Restarting
bash setup.sh      # injects the faults and prints the symptom report
bash check.sh      # FAILS until everything is fixed; OBSERVE_SECONDS=300 for the full five minutes
```

Do not open `files/` or `exercises/L07_solution.md` before you have tried; `bash solution.sh` applies the reference fix; `bash cleanup.sh` removes it.

**In-browser practice.** A SIM-K8S simulation is planned for this lesson: you will see probes, requests, limits and QoS classes decide what gets restarted or evicted, in the browser. Until it exists, use the kind lab.

**Honest status.** Not run end to end (authored without Docker). The `check.sh` requirement to fail after `setup.sh` and pass after `solution.sh` follows from the design but has not been demonstrated.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| Pods restart every 15 to 30 seconds with exit 137 and `Liveness probe failed` events | wrong probe port or path, or too-tight timeouts | run the probe by hand; correct the port and loosen thresholds |
| `CrashLoopBackOff` only on a cold start | start-up longer than liveness allows | `startupProbe` with a window from measured start-up time |
| `OOMKilled` repeating | memory limit below real peak, or a leak | `describe` last state; trend memory; fix or raise with evidence |
| Pods Ready flapping under load | probe timeout too short for the load | raise `timeoutSeconds`; make the endpoint cheap |
| All pods restart together when a dependency fails | liveness checks the dependency | liveness checks the process only |
| No pods for a Deployment and no Pending | quota or admission refused creation | `describe rs`, `describe resourcequota` |
| `must specify requests.cpu` | quota on compute without request defaults | add a LimitRange with defaults |
| Pods `Pending`, `Insufficient memory` | requests larger than free allocatable | lower requests, add nodes, or evict others |
| Requests and limits mixed up `128M` vs `128Mi` | decimal vs binary suffix | use `Mi`/`Gi` consistently |
| Evictions at night | BestEffort or low-request pods on shared nodes | set requests/limits, aim for Guaranteed for critical pods |
| Latency spikes with no restarts | CPU throttling under a low limit | check throttling; raise or drop the CPU limit |
| Memory limit change has no effect | you edited a running pod, or the Deployment template unchanged | change the template; or use in-place resize and also update the template |

## 10. Best practices

- **Define readiness for every service;** use startup probes for slow starters; keep liveness minimal and independent of dependencies.
- **Test probes by hand** before shipping; document what each endpoint checks.
- **Set requests from measurements** and memory limits with headroom; decide CPU limits deliberately and write down why.
- **Aim for Guaranteed or well-sized Burstable for critical pods;** never leave production pods BestEffort.
- **Use LimitRange defaults and ResourceQuota in every shared namespace,** and alert on quota use and `FailedCreate` events.
- **Alert on restarts, OOMKilled and unready pods,** not only on crashes.
- **Keep failure switches out of production configuration** (a lesson from Brewbase's `DROP_READINESS`, `ORDERS_MEMORY_LEAK`).
- **Change one thing at a time** during diagnosis and record evidence.
- **Remember in-place resize** exists for CPU and memory changes without recreating pods, and that the Deployment template must still be updated.

## 11. Knowledge check

Answers are in `exercises/L07_answers.md`.

1. **(Multiple choice)** A readiness probe fails for a running container. What happens? a) the container is restarted  b) the pod is deleted  c) the pod is removed from Service endpoints and not restarted  d) nothing, probes are advisory
2. **(Multiple choice)** Which statement about the startup probe is true? a) it runs forever alongside liveness  b) it disables liveness and readiness until it succeeds  c) it only checks TCP  d) it replaces readiness
3. **(Calculation)** A startup probe has `periodSeconds: 5` and `failureThreshold: 6`. An application needs 40 seconds to start. Will it start? What value would you choose and why?
4. **(Calculation)** A node has 3,800m allocatable CPU and 7,200Mi allocatable memory. Each pod requests 250m CPU and 512Mi memory. How many pods fit, and which resource limits it?
5. **(Conceptual)** Explain why exceeding a CPU limit and exceeding a memory limit have different consequences, and how each shows up to an operator.
6. **(Scenario)** Pods show `RESTARTS` rising every 20 seconds, `Last State: Terminated, Reason: Error, Exit Code: 137`, and events `Liveness probe failed: connection refused` followed by `Killing`. The app logs are healthy. Diagnose and fix.
7. **(Multiple choice)** Which pod is Guaranteed? a) CPU request 100m, no limit  b) CPU and memory requests equal to limits in every container  c) memory limit only  d) no resources
8. **(Interpretation)** `kubectl get deploy worker` shows `READY 0/1` and no pods exist. `describe rs` shows `exceeded quota: team-quota, requested: pods=1, used: pods=10, limited: pods=10`. What are your two options and what do you check first?
9. **(Scenario)** Why is a liveness probe that queries the database dangerous? Describe what happens during a database restart and the safer design.
10. **(Practical)** Write a LimitRange for namespace `brewbase` with default request 50m CPU and 64Mi memory, default limit 250m CPU and 128Mi memory, and a maximum of 1 CPU and 1Gi memory per container, and say what QoS class a container with no resources gets after it exists.

## 12. Practical assignment

**Scenario.** After the lab, the platform lead asks you to turn the diagnosis into standards and tests that stop these faults reaching production.

**Requirements.** On the LAB07 cluster (after fixing it) or a fresh one:

1. Write a reusable probe-and-resources "standard" for Brewbase services: a YAML snippet and a table of the values for `orders-api`, `inventory-api` and `web`, with the reasoning for each (start-up measurement, timeouts, request and limit values from observed usage, QoS class achieved).
2. Measure the real start-up time of the `inventory-api` stand-in (25 seconds in the lab) and compute a startup probe window with a 100 percent margin. Show that a probe window equal to the measured time is fragile by running it ten times and recording the failures.
3. Reproduce three failure modes on purpose in a scratch namespace and capture the evidence for each: a wrong-port liveness probe, an OOM kill, and a quota rejection. For each write the symptom, the commands, the output and the fix.
4. Write a `lint-resources.sh` (or Python script) that fails when any Deployment in a namespace has a container without CPU and memory requests, a request above a limit, a liveness probe whose port is not a declared container port, or no readiness probe. Run it on the broken and the fixed namespace.
5. Add a LimitRange and a ResourceQuota to the namespace and demonstrate a rejection and a default being applied.
6. Perform one in-place resize of a running pod's CPU request and describe what the pod conditions and `kubectl describe` show (skip if your cluster is older than 1.35).

**Acceptance criteria:** the standard has numbers and reasons; the fragility experiment records outcomes honestly; three failures have commands and output; the lint script returns non-zero on the broken namespace and zero on the fixed one; LimitRange and quota behaviours are demonstrated.

Hints: `exercises/L07_hints.md`. Reference solution and the lab's fault list: `exercises/L07_solution.md`.

## 13. Lesson summary

- **Startup** gates the others and restarts containers that never finish starting; **liveness** restarts stuck containers; **readiness** removes a pod from endpoints without restarting it. Rollouts depend on readiness.
- Liveness should check only the process; never dependencies. Use a startup probe (window = `failureThreshold` x `periodSeconds`) for slow starters. Always test probes by hand.
- **Requests** reserve capacity for scheduling and set CPU share; **limits** are enforced by the kernel. CPU over limit is **throttled**; memory over limit is **OOMKilled** (exit 137).
- Units: `m` millicores; `Mi`/`Gi` binary versus `M`/`G` decimal.
- **QoS classes** (Guaranteed, Burstable, BestEffort) derive from requests and limits and decide kernel OOM scores and node-pressure eviction order; BestEffort goes first.
- **In-place resize** (stable in 1.35) changes resources of running pods, with `resizePolicy` for restarts; update the template too.
- **LimitRange** supplies defaults and bounds; **ResourceQuota** caps totals and counts and can block creation silently (look at the ReplicaSet's events).
- Diagnose from evidence: last state, events, probe commands, quota events; change one thing at a time.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes authors), <https://kubernetes.io/docs/home/>: "Liveness, Readiness and Startup Probes", "Resource Management for Pods and Containers", "Pod Quality of Service Classes", "Node-pressure Eviction", "Limit Ranges" and "Resource Quotas".
- **A visual guide on troubleshooting Kubernetes deployments** (LearnKube), <https://learnkube.com/troubleshooting-deployments>: a flow for pods that do not become ready.
- Next lesson: [C15-L08](L08_Jobs_CronJobs_And_Daemonsets.md).


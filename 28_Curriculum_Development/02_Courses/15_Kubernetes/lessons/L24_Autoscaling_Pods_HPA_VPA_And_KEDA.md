---
id: C15-L24
course: C15
module: C15-M7
title: Autoscaling pods - HPA, VPA and KEDA
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L23, C15-L17]
environment: local-k8s
cost: "Free. kind on Docker Engine; public images only; no accounts."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "kubectl v1.37.x", "metrics-server", "Vertical Pod Autoscaler (kubernetes/autoscaler)", "KEDA v2.21.1", "Bash on Ubuntu 24.04"]
diagrams: [C15-D18]
labs: [C15-LAB24]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Autoscaling pods - HPA, VPA and KEDA

## 1. Lesson introduction

At 08:00 the Brewbase `orders-api` serves a handful of requests per minute with two replicas. At 08:15, when the morning rush hits, the same two replicas run at 95% CPU, latency climbs and orders time out. At 11:00 the rush is over and eight replicas idle. Overnight the `worker` sits with three Pods and an empty queue. Fixed replica counts are always wrong: too small when it matters, too large when it does not.

Kubernetes can change the number of Pods automatically (**horizontal** scaling, HPA), change the size of each Pod (**vertical** scaling, VPA), and scale on things other than CPU such as the number of messages in a queue (**event-driven** scaling, KEDA), including scaling to zero. All three depend on a measurement pipeline and on honest resource requests, and each has failure modes, such as flapping replica counts, no metrics at all, or two autoscalers fighting over the same number.

You will learn the **metrics pipeline** (metrics-server and the custom and external metrics APIs), the **HPA algorithm** and its `behavior` rules, how to read VPA recommendations and update modes, and how KEDA's ScaledObject scales the Brewbase worker on RabbitMQ queue depth.

**The problem this lesson solves:** manual replica counts waste money or cause outages. Autoscaling fixes both only when the signals, targets and timing are right, so you must understand the arithmetic rather than just apply a YAML snippet.

## 2. Prerequisites

- C15-L23: requests drive scheduling; Pending Pods when the cluster is full (C15-L25 adds node autoscaling).
- C15-L17: installing software with Helm and manifests (metrics-server, KEDA).
- C15-L07: requests, limits and probes. A Pod that is not Ready is treated specially by the HPA.

**Self-check:**

1. What does `resources.requests.cpu: 200m` mean? (The scheduler reserves 0.2 CPU for the container; it is also the baseline for utilisation percentages.)
2. What stops traffic going to a Pod that is not Ready? (The EndpointSlice controller removes it from the Service's ready endpoints.)
3. Which object owns the Pods of a Deployment? (A ReplicaSet.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure the Horizontal Pod Autoscaler (autoscaling/v2) on resource and custom metrics with scaling behaviour policies.
2. Explain the metrics pipeline (metrics-server, custom and external metrics APIs) that autoscalers depend on.
3. Use the Vertical Pod Autoscaler in recommendation mode to right-size requests and explain its update modes.
4. Scale the Brewbase worker on RabbitMQ queue depth with KEDA, including scale to zero.

## 4. Conceptual explanation

### 4.1 The metrics pipeline

Autoscalers need numbers. Kubernetes exposes them through **aggregated APIs** that look like part of the API server but are served by add-ons:

| API | Served by | Provides | Used by |
|---|---|---|---|
| `metrics.k8s.io` (resource metrics) | **metrics-server** | Current CPU and memory of nodes and Pods (from each kubelet's summary data, about every 15 seconds) | `kubectl top`, HPA on CPU and memory, VPA |
| `custom.metrics.k8s.io` | An adapter such as **Prometheus Adapter** or KEDA | Per-object application metrics (requests per second per Pod) | HPA on custom metrics |
| `external.metrics.k8s.io` | An adapter such as KEDA | Metrics from outside the cluster (queue length, cloud metrics) | HPA on external metrics |

metrics-server is a **short-term, in-memory** source for autoscaling and `kubectl top`. It stores no history and is not a monitoring system; Prometheus (C15-L26, C25) does that. It is not installed in kind by default. kind's kubelets use self-signed certificates, so the lab starts metrics-server with `--kubelet-insecure-tls`. Never use that flag on a real cluster.

```bash
kubectl top nodes
kubectl top pods -n brewbase
```

If these commands answer `error: Metrics API not available`, nothing that depends on resource metrics will work, including the HPA.

### 4.2 The HPA algorithm

The **HorizontalPodAutoscaler** is a control loop in the controller manager. Every 15 seconds (by default) it reads the metric for the target workload and computes:

```text
desiredReplicas = ceil( currentReplicas * currentMetricValue / targetMetricValue )
```

Worked example: 4 replicas average 90% CPU utilisation, the target is 60%. `4 * 90 / 60 = 6`, so desired is 6. If instead they average 30%: `4 * 30 / 60 = 2`, desired is 2. If the ratio is within a **tolerance** of 10% of 1.0 (for example 63% versus a target of 60%, ratio 1.05), nothing changes. The result is then clamped between `minReplicas` and `maxReplicas`. With several metrics the HPA computes a desired count for each and takes the **largest**.

Details that matter in practice:

- **Utilisation is a percentage of the request**, not of the node. `averageUtilization: 60` means 60% of each container's `requests.cpu`. **No request, no utilisation**: the HPA reports `FailedGetResourceMetric ... missing request for cpu`. Use `AverageValue` to target an absolute figure instead.
- **Not-ready and brand-new Pods** are handled conservatively. Pods that are not yet Ready, or that have just started, are excluded or assumed to use zero or full resources depending on direction, so that start-up spikes do not trigger runaway scaling.
- **A target resource that has `replicas` in Git conflicts with the HPA.** If your manifest says `replicas: 2` and GitOps re-applies it, the HPA's decision is overwritten on every sync. With an HPA, **omit `spec.replicas`** from the Deployment manifest (or tell Argo CD or Flux to ignore the field).

A minimal `autoscaling/v2` HPA:

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: orders-api
  namespace: brewbase
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: orders-api
  minReplicas: 2
  maxReplicas: 10
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 60
```

Metric types: `Resource` (CPU, memory of all containers), `ContainerResource` (one container, useful with sidecars), `Pods` (a custom per-Pod metric averaged over Pods), `Object` (a metric of another object such as an Ingress) and `External` (a metric not tied to a Kubernetes object, for example queue depth).

### 4.3 Behaviour: stopping flapping

Without limits, the HPA reacts to every wobble: scale up, load dips, scale down, load returns, scale up again. The `behavior` section controls the rate separately for each direction:

```yaml
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 0
      policies:
        - {type: Percent, value: 100, periodSeconds: 15}
        - {type: Pods, value: 4, periodSeconds: 15}
      selectPolicy: Max
    scaleDown:
      stabilizationWindowSeconds: 120
      policies:
        - {type: Percent, value: 50, periodSeconds: 60}
```

- **`stabilizationWindowSeconds`**: the HPA remembers the recommendations of the last N seconds and for **scale down uses the highest** (for scale up, the lowest). It only scales down when the load has been low for the whole window. The default is 300 seconds for scale down and 0 for scale up.
- **`policies`**: how much change is allowed per period: at most N Pods or N percent per `periodSeconds`. `selectPolicy` chooses the largest (`Max`, default), smallest (`Min`) change when several policies apply, or `Disabled` to forbid scaling in that direction.

The defaults scale up fast (double or add 4 Pods every 15 seconds) and down slowly. Tune scale-up for how fast your Pods become Ready and scale-down for how costly a premature reduction is. A shorter window than the load's natural rhythm produces flapping.

### 4.4 Custom and external metrics

CPU is a poor signal for many services: an I/O-bound API may be overloaded at 20% CPU. Better signals are requests per second, latency or queue depth. To use them with the HPA a **metrics adapter** must serve `custom.metrics.k8s.io` or `external.metrics.k8s.io`. **Prometheus Adapter** translates Prometheus queries into the custom metrics API; it needs configuration rules mapping series to Kubernetes objects and is fiddly. **KEDA** (section 4.6) is the simpler route for event-driven and external signals and manages the HPA for you. Writing good PromQL for these signals belongs to C25.

### 4.5 The Vertical Pod Autoscaler

Right-sizing requests is the other half of autoscaling: HPA percentages mean nothing if the request is a guess, and the scheduler packs nodes by requests (C15-L23). The **Vertical Pod Autoscaler (VPA)** is an add-on (not built in) from the Kubernetes autoscaler project with three components: the **recommender** watches usage history and computes target requests; the **updater** evicts or resizes Pods whose requests differ too much; the **admission controller** rewrites requests of new Pods. You create a `VerticalPodAutoscaler` object per workload:

```yaml
apiVersion: autoscaling.k8s.io/v1
kind: VerticalPodAutoscaler
metadata:
  name: inventory-api
  namespace: brewbase
spec:
  targetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: inventory-api
  updatePolicy:
    updateMode: "Off"          # recommendations only
```

| `updateMode` | Behaviour |
|---|---|
| `Off` | Only compute recommendations in `status`; change nothing. **The safe way to start** and the mode the lab uses |
| `Initial` | Set requests only when Pods are created; never touch running Pods |
| `Recreate` | Evict Pods to apply new requests (a restart per change); older documents call the evicting behaviour `Auto` |
| `InPlaceOrRecreate` | Try to resize the running Pod's resources in place (Kubernetes in-place Pod resize) and fall back to eviction. Per the VPA project's feature notes it needs Kubernetes 1.33 or newer and a recent VPA release; check the VPA version you install |

Read recommendations with `kubectl describe vpa inventory-api`: each container shows **Lower Bound, Target, Uncapped Target and Upper Bound**. Use Target as the request, and Upper Bound to sanity-check limits. Recommendations need minutes to hours of data to be meaningful.

**VPA and HPA conflict if both act on CPU or memory** of the same workload: the HPA adds Pods because utilisation is high, VPA raises requests, utilisation (a percentage of request) drops, the HPA scales down, and the system oscillates. Either use VPA in `Off` mode for advice, or let HPA use a different metric (custom or external) while VPA manages requests.

### 4.6 KEDA: event-driven autoscaling and scale to zero

**KEDA** (Kubernetes Event-driven Autoscaling, a CNCF project) adds scalers for more than sixty event sources such as RabbitMQ, Kafka, cloud queues, Prometheus queries and cron schedules. It is installed as a few Deployments plus CRDs, and it does two jobs: it serves the external metrics API and **creates and manages an HPA** for each `ScaledObject`, and it **itself** performs the step the HPA cannot, scaling between **0 and 1** replica.

```yaml
apiVersion: keda.sh/v1alpha1
kind: ScaledObject
metadata:
  name: worker
  namespace: brewbase
spec:
  scaleTargetRef:
    name: worker               # a Deployment in the same namespace
  minReplicaCount: 0           # scale to zero when idle
  maxReplicaCount: 10
  cooldownPeriod: 60           # seconds of inactivity before 1 -> 0
  pollingInterval: 10          # how often KEDA checks the queue
  triggers:
    - type: rabbitmq
      metadata:
        protocol: http
        queueName: order-processing
        mode: QueueLength
        value: "5"             # target: about 5 messages per replica
      authenticationRef:
        name: rabbitmq-auth    # TriggerAuthentication holding the connection string
```

How it behaves: with 23 messages and a target of 5 per replica, KEDA's metric leads the HPA to `ceil(23 / 5) = 5` replicas; when the queue drains the HPA reduces replicas (respecting `behavior` and stabilisation) and, after `cooldownPeriod`, KEDA takes it to zero; the next message makes KEDA scale 0 to 1 within a polling interval. **ScaledJob** is the variant that creates a Kubernetes Job per batch of events, suited to long tasks that should not be interrupted by a scale-down.

Connection details do not belong in the ScaledObject: put them in a `TriggerAuthentication` referencing a Secret (C15-L22 for protecting it). Scaling to zero saves money but costs a cold start: the first message waits for a Pod to schedule, pull its image and become Ready, so use it for work that tolerates a delay. A ScaledObject must **own** the scale of its target: do not also create your own HPA for the same Deployment.

### 4.7 Making load repeatable

An autoscaling test needs a controllable load. Simple tools suffice: a loop of `wget` or `curl` in a Pod; **hey** (`hey -z 2m -c 50 URL`); or **k6**, which scripts virtual users and thresholds and suits CI. Record the load level, the time scale-out starts and the time scale-in finishes, and chart replicas against time. The lab uses a plain shell loop to avoid extra installs.

## 5. Architecture and working principles

### 5.1 Autoscaling layers

```mermaid
%% C15-D18 Autoscaling layers - pods nodes and events
%% Used in: C15-L24. Alt text: A concept diagram of three autoscaling layers. Metric sources (metrics-server, Prometheus adapter, queue length via KEDA) feed the HPA and KEDA, which change the replica count of a workload; VPA changes the size of each pod's requests; Pending pods caused by more or larger pods feed the node autoscaler, which adds nodes.
flowchart TD
    subgraph SRC["Signals"]
        MS["metrics-server: CPU and memory"]
        PA["Prometheus Adapter: custom metrics"]
        Q["Queue depth and other events (KEDA scalers)"]
    end
    subgraph POD["Pod layer"]
        HPA["HPA: how many replicas"]
        KEDA["KEDA: 0 to 1 and event metrics"]
        VPA["VPA: how big is each replica (requests)"]
    end
    W["Workload: Deployment replicas and requests"]
    subgraph NODE["Node layer (C15-L25)"]
        SCH["Scheduler: Pending when nothing fits"]
        CA["Cluster Autoscaler or Karpenter: add or remove nodes"]
    end
    MS --> HPA
    PA --> HPA
    Q --> KEDA
    KEDA --> HPA
    HPA -->|"changes replicas"| W
    KEDA -->|"scales 0 and 1"| W
    MS --> VPA
    VPA -->|"changes requests"| W
    W -->|"more or larger pods"| SCH
    SCH -->|"unschedulable pods"| CA
    CA -->|"new nodes"| SCH
```

*Figure 1. Three autoscaling layers: pods (count and size), events, and nodes.*

How to read it:

1. Signals come from metrics-server (CPU and memory), an adapter (custom metrics) or KEDA scalers (events).
2. The HPA, directly or through KEDA, changes the **number** of replicas; KEDA also handles the 0 to 1 step.
3. VPA changes the **size** (requests) of each replica.
4. More or larger Pods need room: when the scheduler cannot place them, they stay Pending, and a node autoscaler (C15-L25) adds nodes.
5. Each layer reacts on a different time scale: seconds for HPA, minutes for VPA recommendations, minutes for new nodes.

**Alt text:** a layered diagram from signals to the HPA, KEDA and VPA, to the workload and then to the scheduler and node autoscaler.

### 5.2 Timing: why scaling is never instant

Rough timeline of a load spike on a healthy cluster: load rises; metrics-server's next scrape (up to about 15 seconds); the HPA's next sync (up to 15 seconds); new Pods created, scheduled and images pulled (seconds to minutes); containers start and pass readiness (seconds); Services begin sending traffic. Realistic reaction time is one to three minutes, plus node provisioning if the cluster is full. Capacity planning must cover that gap: keep a minimum replica count and headroom (target 60 to 70 percent utilisation, not 95).

### 5.3 What owns `replicas`

The HPA writes the `scale` subresource of the Deployment, so `spec.replicas` changes at run time. Three writers must not compete: your manifest or Helm values, the HPA (or KEDA), and a human running `kubectl scale`. Pick the autoscaler as the owner and remove the others (omit `replicas`, or configure GitOps to ignore it).

## 6. Real-world engineering examples

1. **The yo-yo.** An HPA with the default zero scale-up window and a 30-second scale-down window oscillates between 3 and 9 replicas every few minutes. A 5-minute scale-down window and a policy that removes at most 1 Pod per minute stabilise it, and the cloud bill drops.
2. **No requests, no scaling.** A new service goes live without CPU requests. The HPA shows `<unknown>/60%` and never scales. Setting requests from measured usage fixes both scheduling and autoscaling.
3. **Queue-driven workers.** The Brewbase worker idles 20 hours a day. With KEDA it scales from zero when orders arrive and back again, and a backlog of 500 messages brings up ten workers instead of waiting for CPU to climb.
4. **VPA as an advisor.** A team runs VPA in `Off` mode for two weeks on every Deployment, then pastes Target values into Helm values during a review. Requests drop by a third on average without any risk of surprise restarts.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

Commands are for Linux (Ubuntu 24.04) on a kind cluster. Outputs are typical; numbers vary.

### 7.1 Install metrics-server and check it

```bash
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
kubectl -n kube-system patch deployment metrics-server --type=json \
  -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
kubectl -n kube-system rollout status deploy/metrics-server
kubectl top nodes
```

```text
NAME                 CPU(cores)   CPU(%)   MEMORY(bytes)   MEMORY(%)
kind-control-plane   180m         4%       700Mi           9%
```

`latest` is acceptable for a throwaway lab; pin a version for anything shared. The insecure TLS flag is for kind only.

### 7.2 An HPA and a load loop

```bash
kubectl create namespace demo
kubectl -n demo create deployment web --image=registry.k8s.io/hpa-example --port=80
kubectl -n demo set resources deployment web --requests=cpu=200m --limits=cpu=500m
kubectl -n demo expose deployment web --port=80
kubectl -n demo autoscale deployment web --cpu=50% --min=1 --max=5
kubectl -n demo run load --image=docker.io/library/busybox:1.36 --restart=Never -- \
  sh -c 'while true; do wget -q -O- http://web.demo.svc >/dev/null; done'
kubectl -n demo get hpa web -w
```

```text
NAME   REFERENCE        TARGETS    MINPODS   MAXPODS   REPLICAS
web    Deployment/web   cpu: 0%/50%    1         5         1
web    Deployment/web   cpu: 250%/50%  1         5         1
web    Deployment/web   cpu: 250%/50%  1         5         5
```

The `registry.k8s.io/hpa-example` image is the PHP page from the Kubernetes HPA walkthrough: it burns CPU on every request. With 1 replica at 250% of request and a target of 50%, `ceil(1 * 250 / 50) = 5`, capped by `maxReplicas: 5`. Delete the `load` Pod and watch the replicas fall after the scale-down window.

### 7.3 When it says `<unknown>`

```bash
kubectl -n demo describe hpa web | sed -n '/Conditions/,/Events/p'
```

Look at `AbleToScale`, `ScalingActive` and the event `FailedGetResourceMetric`. The usual causes: metrics-server not running or not reachable (`kubectl top pods` fails), no `requests.cpu` on the container, or the Pods are not Ready yet.

### 7.4 Reading a VPA recommendation

After installing VPA and creating an object with `updateMode: "Off"` and sending traffic for a while:

```bash
kubectl -n brewbase describe vpa inventory-api | sed -n '/Recommendation/,$p'
```

```text
  Recommendation:
    Container Recommendations:
      Container Name:  inventory-api
      Lower Bound:     Cpu: 25m   Memory: 52Mi
      Target:          Cpu: 35m   Memory: 64Mi
      Upper Bound:     Cpu: 80m   Memory: 110Mi
```

(Illustrative values.) Set requests near **Target**; if the current request is 500m the Pod is hugely over-provisioned.

### 7.5 A ScaledObject and its HPA

After `kubectl apply` of the ScaledObject from section 4.6, `kubectl get scaledobject,hpa -n brewbase` shows the ScaledObject `READY=True` and an HPA named `keda-hpa-worker` that KEDA created. Delete the ScaledObject and that HPA disappears; never edit it by hand.

## 8. Hands-on lab

**Lab C15-LAB24, Scale Brewbase on load and queue depth** (tier `local-k8s`, free, about 90 to 120 minutes). Folder: `labs/LAB24_Scale_Brewbase_On_Load_And_Queue_Depth/`.

You will: install metrics-server; give `orders-api` an HPA with a tuned scale-down window, run a load loop and watch replicas rise and fall; install VPA and run it in `Off` mode on `inventory-api` to read request recommendations; install KEDA and scale the `worker` from zero on RabbitMQ queue depth. `solution.sh` does every step and `check.sh` verifies the results (scale-out and scale-in events, a VPA recommendation, the worker at zero when the queue is empty and scaled up once when messages arrive). The browser **DRILL-CAPACITY** drill (coming on the website) practises working out HPA replica counts from metrics and targets.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `kubectl top` says Metrics API not available | metrics-server missing, not Ready, or kubelet TLS error (kind) | `kubectl -n kube-system logs deploy/metrics-server`; add `--kubelet-insecure-tls` on kind only |
| HPA shows `<unknown>/50%` | No `requests.cpu`, metrics not yet available, Pods not Ready | Set requests; wait one or two minutes; check `describe hpa` |
| HPA never scales down | Scale-down window (300 s default), or load not really gone | Check `behavior.scaleDown`; confirm load stopped |
| Replicas flap | Window too short, target too tight | Lengthen `stabilizationWindowSeconds`; limit with `policies` |
| Manifest sync resets replicas | `spec.replicas` in Git conflicts with HPA | Remove `replicas` from the manifest |
| VPA has no recommendation | Too little data or recommender not running | Wait; `kubectl -n kube-system get pods | grep vpa` |
| VPA and HPA fight | Both act on CPU or memory | VPA `Off`, or HPA on another metric |
| ScaledObject not Ready | Wrong queue name, wrong credentials, host unreachable | `kubectl describe scaledobject`; check the TriggerAuthentication Secret |
| Worker never scales from 0 | Queue empty, `pollingInterval` long, or auth failed | Publish a message; read KEDA operator logs |
| Two autoscalers on one Deployment | A hand-made HPA plus a ScaledObject | Delete your HPA; KEDA owns it |

## 10. Best practices

- **Set requests from measurement** (VPA `Off` recommendations, `kubectl top`, Prometheus) before relying on utilisation targets.
- **Omit `replicas` for autoscaled workloads** and let one controller own scale.
- **Target 60 to 70 percent utilisation** to leave headroom for the scaling delay.
- **Tune `behavior`**: fast up, slow down, with a window longer than the load's rhythm.
- **Use `minReplicas` of at least 2 for production services** and PodDisruptionBudgets (C15-L25) so scaling and drains do not cause downtime.
- **Prefer event or request-based signals** (KEDA, custom metrics) over CPU for I/O-bound and queue-driven services.
- **Use VPA for recommendations first**; do not combine VPA and HPA on the same resource.
- **Test with repeatable load** and record replica count against time.
- **Scale to zero only where a cold start is acceptable.**

## 11. Knowledge check

1. An HPA targets 50% CPU utilisation. Three replicas average 80%. How many replicas does it want (ignoring limits and tolerance)? (a) 3 (b) 4 (c) 5 (d) 6.
2. An HPA shows `<unknown>/60%`. List three causes and the command you use for each.
3. Explain what `stabilizationWindowSeconds: 300` in `scaleDown` does and why it reduces flapping.
4. Compute: 10 replicas, target 70%, current average 63%. What does the HPA do, and why?
5. Why should you not put `replicas: 2` in a Deployment manifest that an HPA manages and that Argo CD syncs?
6. Describe the four VPA update modes `Off`, `Initial`, `Recreate` and `InPlaceOrRecreate`, and which one you use first on a production service.
7. Why do HPA on CPU and VPA on CPU conflict, and what are two ways to avoid it?
8. A RabbitMQ queue has 47 messages and the ScaledObject target is `value: "10"` with `maxReplicaCount: 8`. How many replicas result, and what happens when the queue becomes empty?
9. What is the difference between metrics-server and Prometheus, and why does the HPA not use Prometheus directly?

Answers are in `exercises/L24_answers.md`.

## 12. Practical assignment

The Brewbase `orders-api` receives bursts every hour on the hour and the `inventory-api` is over-provisioned. On the lab cluster:

1. Write an HPA for `orders-api` (min 2, max 8, CPU target 60%) with `scaleUp` allowing +4 Pods per 30 seconds and `scaleDown` removing at most 1 Pod per minute after a 3-minute window. Run a load for 3 minutes, stop it, and chart replicas over time (a table of timestamps and replica counts is enough).
2. Use VPA in `Off` mode on `inventory-api`, record Target, Lower Bound and Upper Bound, and propose new requests with reasons.
3. Make the `worker` scale on queue depth with a target of 5 messages per replica, max 6; publish 30 messages and show replica counts as they are consumed, then show scale to zero.
4. Explain, with numbers from your run, how long scale-out and scale-in took and which setting controlled each.

Acceptance criteria: the chart or table shows scale-out then scale-in matching your `behavior` settings; the VPA values are quoted with a reasoned change; the worker reaches `ceil(30/5)=6` at the start and zero at the end. Hints: `exercises/L24_hints.md`; reference solution: `exercises/L24_solution.md`.

## 13. Lesson summary

- Autoscaling needs metrics (metrics-server for CPU and memory; adapters or KEDA for custom and external) and honest requests.
- HPA: `desired = ceil(current * metric / target)`, 10 percent tolerance, clamped by min and max, the largest of several metrics wins; `behavior` controls stabilisation and rate per direction.
- Do not let manifests and the HPA both own `replicas`.
- VPA recommends (and optionally applies) requests; start with `Off`; do not combine it with HPA on the same resource.
- KEDA turns external events (such as queue depth) into scaling, creates the HPA for 1..N and handles 0 to 1.
- Scaling takes minutes end to end; leave headroom and add nodes through C15-L25.

## 14. Further learning

- Kubernetes documentation (`k8s_docs`): "Horizontal Pod Autoscaling" and the HPA walkthrough, https://kubernetes.io/docs/home/ (Kubernetes project).
- A visual guide on troubleshooting Kubernetes deployments (`learnk8s_troubleshooting`), https://learnkube.com/troubleshooting-deployments (LearnKube).
- Optional: the KEDA and VPA project documentation, C25 for the Prometheus queries behind custom metrics, and C26-L09 for capacity and scaling theory.

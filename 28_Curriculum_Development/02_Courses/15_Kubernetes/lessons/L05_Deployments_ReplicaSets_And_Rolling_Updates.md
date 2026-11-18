---
id: C15-L05
course: C15
module: C15-M2
title: Deployments, ReplicaSets and rolling updates
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C15-L04]
environment: local-k8s
cost: "Free. kind and kubectl on a laptop or VM; public images only."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "kind v0.33.0", "kubectl v1.37.0"]
diagrams: [C15-D05]
labs: [C15-LAB05]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Deployments, ReplicaSets and rolling updates

## 1. Lesson introduction

Release day for Brewbase `orders-api` v2. With Compose you would run `docker compose up -d` and accept a few seconds in which the API is down. On Kubernetes the expectation is different: customers keep ordering while twenty pods are replaced by twenty new ones, and if the new version is broken, the old one must still be serving and a single command must bring everything back.

A bare pod cannot do any of this: it is not replaced when it dies, and nothing replaces it with a newer image. A **Deployment** is the object that does. It declares "run N copies of this pod template", and when you change the template, it moves from the old version to the new one in controlled steps, watching readiness at every step, keeping the old version around for a rollback. That rollout behaviour is controlled by a handful of settings (`maxSurge`, `maxUnavailable`, `minReadySeconds`, `progressDeadlineSeconds`) that are easy to leave at defaults and costly to misunderstand: the wrong values mean dropped traffic during a good release, or a bad release that quietly replaces every healthy pod.

In this lesson you will see how a Deployment, its ReplicaSets and its Pods relate; how to choose and tune an update strategy with real numbers; how to roll out, pause, inspect and undo; and when `Recreate` is the correct choice. In the lab you ship v2 under load, then ship a deliberately broken v3 and watch Kubernetes refuse to finish.

**The problem this lesson solves:** replacing a running version of a service with a new one, without downtime and with a safe way back, requires understanding what a Deployment actually does and which knobs control it.

## 2. Prerequisites

- [C15-L04](L04_Pods_The_Unit_Of_Scheduling.md): pods, readiness at a glance, graceful termination.
- [C15-L03](L03_Working_With_The_API_Objects_Manifests_And_Kubectl.md): applying manifests, labels and selectors.
- [C11-L21](../../11_CI_CD/lessons/): deployment strategies on VMs and containers (rolling, blue-green), which this lesson turns into Kubernetes settings. If you have not met them, section 4.4 explains each from scratch.

**Self-check:**

1. Why can you not move a running pod to another node? (A pod is bound to a node for life; you replace pods.)
2. What does a selector on a Service or Deployment match? (Pods by label.)
3. In a pod's termination sequence, what protects in-flight requests? (A `preStop` pause, SIGTERM handling and a sufficient grace period.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy a stateless service with a Deployment and explain how it manages ReplicaSets through the pod-template hash.
2. Tune rolling updates with `maxSurge`, `maxUnavailable`, `minReadySeconds` and `progressDeadlineSeconds`.
3. Roll out, pause, inspect history and roll back with `kubectl rollout`.
4. Choose between `RollingUpdate` and `Recreate` strategies for a given service.

## 4. Conceptual explanation

### 4.1 The ownership chain: Deployment, ReplicaSet, Pod

Three objects cooperate.

- A **Pod** runs the containers (C15-L04).
- A **ReplicaSet** keeps *N identical pods* running: if a pod disappears it creates another; if there are too many it deletes some. It knows nothing about versions or rollouts.
- A **Deployment** manages ReplicaSets. It owns one ReplicaSet per distinct **pod template** and changes their replica counts to perform rollouts and rollbacks.

You write a Deployment; the Deployment controller creates a ReplicaSet; the ReplicaSet controller creates the pods.

```text
Deployment orders-api  (replicas 3, template T2)
  ├─ ReplicaSet orders-api-7c9b8d6f5   (template T2: current, desired 3)
  │    ├─ Pod orders-api-7c9b8d6f5-4kq2x
  │    ├─ Pod orders-api-7c9b8d6f5-p8wzn
  │    └─ Pod orders-api-7c9b8d6f5-xt7hv
  └─ ReplicaSet orders-api-5d4c4f6b9   (template T1: previous, desired 0, kept for rollback)
```

Two mechanisms hold this together:

- **`ownerReferences`.** Each pod's metadata names its ReplicaSet as its controller owner, and each ReplicaSet names its Deployment. When you delete a Deployment, the **garbage collector** deletes its ReplicaSets and their pods too (cascading delete). `kubectl delete deploy x --cascade=orphan` deletes only the Deployment and leaves the pods running, which is rarely what you want but is a useful escape hatch.
- **The `pod-template-hash` label.** The Deployment computes a hash of the pod template and adds `pod-template-hash=<hash>` to the ReplicaSet's selector and to its pods' labels. The ReplicaSet name is `<deployment>-<hash>`. Different templates give different hashes, so two ReplicaSets of the same Deployment never fight over the same pods, and "the new version" is simply "the ReplicaSet whose hash matches the current template".

A rollout is triggered **only when `spec.template` changes** (image, command, env, resources, labels of the template, and so on). Changing `replicas` is a scale, not a rollout and creates no new ReplicaSet. Changing something outside the template (for example an annotation on the Deployment) does not roll anything.

Another consequence: the Deployment's `spec.selector` must match the template's labels and is **immutable** in `apps/v1`; the selector defines which pods belong to the Deployment's ReplicaSets, so changing it would orphan running pods. Choose stable selector labels (`app.kubernetes.io/name`) and put anything that changes (such as a version) elsewhere (C15-L03).

### 4.2 Rolling updates and the two numbers that matter

The default strategy is `RollingUpdate`. It replaces pods gradually so the application stays available. Two settings bound how the Deployment may deviate from `replicas` during the rollout:

- **`maxSurge`**: how many pods **above** the desired count may exist. Extra capacity during the rollout.
- **`maxUnavailable`**: how many pods may be **missing** (not available) relative to the desired count. Lost capacity during the rollout.

Each can be an absolute number or a percentage of `replicas`. The defaults are 25% for both. Percentages are rounded: `maxSurge` **up**, `maxUnavailable` **down**. They cannot both be zero, otherwise no progress could be made.

Work it out: with `replicas: 10` and the defaults, surge = ceil(2.5) = 3 and unavailable = floor(2.5) = 2. So at most 13 pods exist, and at least 8 must be available at all times. With `replicas: 3` and the defaults, surge = ceil(0.75) = 1 and unavailable = floor(0.75) = 0: at most 4 pods, at least 3 available. That is a "surge-first" rollout: start one new pod, wait until it is ready, retire one old pod, and repeat.

| Settings | Behaviour | Cost |
|---|---|---|
| `maxSurge: 1, maxUnavailable: 0` | New pod first, never lose capacity | needs room for one extra pod; slowest per step |
| `maxSurge: 0, maxUnavailable: 1` | Remove one, then add one | no extra capacity needed; one pod's capacity is lost during each step |
| `maxSurge: 25%, maxUnavailable: 25%` (default) | Faster, some of both | bigger swing in capacity |
| `maxSurge: 100%, maxUnavailable: 0` | Start a whole new set, then switch | double resources, a near blue-green rollout |

Choose by asking two questions: *can the service tolerate reduced capacity during a release?* and *is there spare capacity in the cluster for extra pods?* A service running near its limits should use `maxUnavailable: 0`; a cluster with no spare node should avoid surge.

### 4.3 Readiness, minReadySeconds and the progress deadline

How does the Deployment know a new pod is *good enough* to continue? By its **readiness**. A pod counts as **ready** when its readiness probe succeeds (or, if you have no probe, as soon as its containers start, which is a trap). A pod counts as **available** when it has been ready for at least **`minReadySeconds`** (default 0). The rollout proceeds on availability.

- **Without a readiness probe** the first container start counts as ready, so a pod that starts and immediately fails to serve is treated as healthy and the rollout replaces every old pod with broken ones. Always define readiness for rolled-out services (C15-L07).
- **`minReadySeconds`** adds a settling period: a pod that crashes after 5 seconds is not counted if you require 10.
- **`progressDeadlineSeconds`** (default 600) is the time the Deployment waits for progress. If no new pod becomes available within it, the Deployment gets the condition `Progressing=False` with reason `ProgressDeadlineExceeded`, and `kubectl rollout status` exits with an error. Important: the controller does **not** roll back automatically; it simply stops. The old pods keep serving (as long as `maxUnavailable` has not let them go), so a failed rollout is usually *safe but stuck*. A human or the pipeline must decide to `undo` or fix forward.
- **`revisionHistoryLimit`** (default 10) is how many old ReplicaSets (scaled to zero) are kept for rollback. A limit of 0 means no rollback.

### 4.4 Recreate, rolling and the other strategies

`strategy.type: Recreate` kills **all** old pods first, then starts the new ones. There is a gap in service. Choose it when two versions must not run at the same time: a schema change that old code cannot read, an application that holds an exclusive lock or licence, a single pod that mounts a volume that can attach to only one node at a time (`ReadWriteOnce`, C15-L13), or a development environment where speed beats availability.

| Strategy | Mixed versions during rollout? | Downtime | Use for |
|---|---|---|---|
| `RollingUpdate` | yes, briefly | none if configured well | stateless services with backward-compatible versions (the usual case) |
| `Recreate` | no | yes, during the switch | incompatible versions, exclusive resources, dev |
| Blue-green, canary | controlled | none | not built into Deployment; use two Deployments with a router, or Argo Rollouts (C15-L31) |

The word *backward-compatible* matters: during a rolling update, v1 and v2 pods run at the same time behind the same Service. Database migrations must be compatible with both (add columns first, remove later), and clients must tolerate both.

### 4.5 Operating a rollout

```bash
kubectl set image deploy/orders-api orders-api=orders-api:2.0.0     # change the image in the template
kubectl rollout status deploy/orders-api                            # wait; exit code 0 on success, non-zero on failure
kubectl rollout history deploy/orders-api                           # list revisions
kubectl rollout history deploy/orders-api --revision=3              # show the template of revision 3
kubectl rollout undo deploy/orders-api                              # back to the previous revision
kubectl rollout undo deploy/orders-api --to-revision=2              # back to a specific revision
kubectl rollout pause deploy/orders-api                             # hold: further changes accumulate
kubectl rollout resume deploy/orders-api                            # release them as one rollout
kubectl rollout restart deploy/orders-api                           # roll the same template (new pods, same image)
```

Points to remember:

- **Pause and resume** let you apply several edits (image, resources, env) and have them roll out as **one** revision instead of three.
- **`rollout restart`** works by adding a `kubectl.kubernetes.io/restartedAt` annotation to the pod template, which changes the hash and triggers a normal rolling update. Use it to pick up a new ConfigMap value that is only read at start (C15-L06).
- **Revisions** are numbered by ReplicaSet. An undo does not "go back in time": it applies the old template again as a **new, higher** revision, and the old revision number disappears from the list because its ReplicaSet is reused.
- **Change cause.** Revisions show a `CHANGE-CAUSE` column filled from the annotation `kubernetes.io/change-cause`. The old `--record` flag that wrote it automatically is deprecated; set the annotation yourself (`kubectl annotate deploy/x kubernetes.io/change-cause="v2: new menu"`) or from your pipeline.
- **`kubectl set image` versus editing manifests.** `set image` is quick for demos and incident response. In production, change the image in the manifest in Git and apply, so the repository stays the truth (C15-L29). Applying the old manifest from Git is also a perfectly good rollback.

A mid-rollout scaling detail: if you change `replicas` while a rollout is running, the Deployment divides new pods proportionally between the old and new ReplicaSets (*proportional scaling*), so a scale-up does not wait for the rollout.

## 5. Architecture and working principles

### 5.1 One rolling update, step by step

```mermaid
%% C15-D05 Rolling update with maxSurge and maxUnavailable
%% Used in: C15-L05. Alt text: A sequence diagram of a rolling update of a three-replica Deployment with maxSurge 1 and maxUnavailable 0. The Deployment controller scales the new ReplicaSet up by one, waits until the new pod is ready for minReadySeconds, then scales the old ReplicaSet down by one, repeating until three new pods are ready and the old ReplicaSet has zero.
sequenceDiagram
    autonumber
    participant U as kubectl set image
    participant D as Deployment controller
    participant N as New ReplicaSet (v2)
    participant O as Old ReplicaSet (v1)
    participant S as Service endpoints
    U->>D: pod template changed (new image)
    Note over D,O: start: old 3 ready, new 0. Max pods 4, min ready 3
    D->>N: scale to 1 (surge)
    N-->>D: pod 1 Ready, then minReadySeconds
    N->>S: pod 1 receives traffic
    D->>O: scale to 2
    O->>S: removed pod stops receiving traffic
    D->>N: scale to 2
    N-->>D: pod 2 Ready, then minReadySeconds
    D->>O: scale to 1
    D->>N: scale to 3
    N-->>D: pod 3 Ready, then minReadySeconds
    D->>O: scale to 0
    Note over D,O: done: new 3 ready, old 0 (kept for rollback)
    Note over D,N: if a new pod never becomes ready, progressDeadlineSeconds expires: the rollout stalls, old pods keep serving
```

*Figure C15-D05. A three-replica rolling update with `maxSurge: 1` and `maxUnavailable: 0` (simplified: the real controller interleaves steps and scales both ReplicaSets as soon as the limits allow).*

1. You change the pod template; the Deployment controller sees a new template hash.
2. It creates the new ReplicaSet at 1 replica (using the surge allowance, so 4 pods exist) while all 3 old pods keep serving.
3. When the new pod is ready and has stayed ready for `minReadySeconds`, it counts as available and joins the Service endpoints.
4. The controller scales the old ReplicaSet down by one (back to 3 pods in total) and the removed pod goes through graceful termination (C15-L04).
5. It repeats, one pod at a time, until the new ReplicaSet has 3 and the old one has 0.
6. The old ReplicaSet stays with zero replicas as history for rollback.
7. If the new pod never becomes ready, the loop stops at step 3, the deadline passes, `ProgressDeadlineExceeded` is recorded, and the old pods continue serving.

*Alt text: a sequence diagram of the Deployment controller scaling a new ReplicaSet up and an old ReplicaSet down in alternating steps, and stopping if a new pod does not become ready.*

### 5.2 What the Deployment status tells you

`kubectl get deploy orders-api` shows `READY 3/3`, `UP-TO-DATE 3`, `AVAILABLE 3`. The fields behind it:

| Field | Meaning |
|---|---|
| `replicas` | pods that exist (all ReplicaSets) |
| `updatedReplicas` | pods built from the current template |
| `readyReplicas` | pods whose readiness probe passes |
| `availableReplicas` | ready for at least `minReadySeconds` |
| `unavailableReplicas` | desired minus available |
| `conditions` | `Available` (minimum availability met), `Progressing` (rollout moving or finished; `False` with `ProgressDeadlineExceeded` when stuck), `ReplicaFailure` (pods cannot be created, for example a quota) |

`kubectl rollout status` simply waits until `updatedReplicas` equals `replicas`, all are available, and no old replicas remain, or until the deadline passes.

## 6. Real-world engineering examples

Illustrative scenarios.

**Example 1: a good release under load.** Brewbase runs `orders-api` with 6 replicas, `maxSurge: 2`, `maxUnavailable: 0`, a readiness probe on `/readyz`, `minReadySeconds: 10` and a `preStop` sleep. A release replaces pods two at a time while a synthetic checker posts test orders every second. The graph shows no failed requests and a brief rise in total pod count. The deployment takes four minutes; the team accepts that for zero risk to orders.

**Example 2: the bad release that stalled.** v3 contains a typo in a configuration key, and the application starts but fails its readiness check. The Deployment starts one new pod, which never becomes ready; five old pods keep serving; after the progress deadline the pipeline's `kubectl rollout status` fails and the pipeline runs `kubectl rollout undo`. Customers never noticed. The same release without a readiness probe would have been declared healthy and would have replaced every pod with broken ones.

**Example 3: Recreate on purpose.** `inventory-api` v2 changes the schema of a table in a way v1 cannot read, and the migration must run with no v1 writers. The team uses `Recreate`, announces a 30-second maintenance window, and later redesigns the migration into backward-compatible steps (expand, migrate, contract) so that it can use `RollingUpdate`.

**Example 4: the rollout that did nothing.** A team pushes a new image under the same tag `latest` and runs `kubectl apply`. Nothing happens: the pod template did not change, so no rollout is triggered. They now release immutable tags (or digests) and `rollout restart` is no longer used as a deployment tool.

## 7. Technical demonstration

For **Ubuntu 24.04**, kind cluster `c15-lab05`, namespace `lab05`. Outputs are typical, not captured.

### 7.1 Create and inspect the chain

```bash
kubectl apply -f orders-api.yaml         # the lab's v1 Deployment and Service
kubectl -n lab05 rollout status deploy/orders-api
kubectl -n lab05 get deploy,rs,pods -l app.kubernetes.io/name=orders-api
```

```text
NAME                         READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/orders-api   3/3     3            3           40s

NAME                                    DESIRED   CURRENT   READY   AGE
replicaset.apps/orders-api-6b7d5c8f9d   3         3         3       40s

NAME                              READY   STATUS    RESTARTS   AGE
pod/orders-api-6b7d5c8f9d-2xkqp   1/1     Running   0          40s
...
```

Show the ownership and the hash label:

```bash
kubectl -n lab05 get pod -l app.kubernetes.io/name=orders-api -o jsonpath='{.items[0].metadata.ownerReferences[0].kind}/{.items[0].metadata.ownerReferences[0].name}{"\n"}'
kubectl -n lab05 get pods --show-labels | head -n 3
```

```text
ReplicaSet/orders-api-6b7d5c8f9d
... app.kubernetes.io/name=orders-api,pod-template-hash=6b7d5c8f9d
```

### 7.2 Roll out v2 and watch the two ReplicaSets

In one terminal run `kubectl -n lab05 get rs -w`; in another:

```bash
kubectl -n lab05 set image deploy/orders-api orders-api=nginx:1.30.6-alpine
kubectl -n lab05 annotate deploy/orders-api kubernetes.io/change-cause="v2: nginx 1.30.6" --overwrite
kubectl -n lab05 rollout status deploy/orders-api
```

```text
orders-api-6b7d5c8f9d   3   3   3   2m     # old
orders-api-84f7c9d6b5   1   1   0   0s     # new, surge
orders-api-84f7c9d6b5   1   1   1   6s     # new pod ready
orders-api-6b7d5c8f9d   2   3   3   2m     # old scaled down
...
deployment "orders-api" successfully rolled out
```

At no moment does READY of the two ReplicaSets add up to fewer than 3 (`maxUnavailable: 0`), nor the total pods to more than 4 (`maxSurge: 1`).

### 7.3 A rollout that stalls, and the way back

```bash
kubectl -n lab05 set image deploy/orders-api orders-api=nginx:1.30.6-alpine-broken
kubectl -n lab05 rollout status deploy/orders-api --timeout=60s
kubectl -n lab05 get pods
kubectl -n lab05 get deploy orders-api -o jsonpath='{.status.conditions[?(@.type=="Progressing")].reason}{"\n"}'
```

```text
Waiting for deployment "orders-api" rollout to finish: 1 out of 3 new replicas have been updated...
error: deployment "orders-api" exceeded its progress deadline
orders-api-5f8c7d9b44-xxxxx   0/1   ErrImagePull   0   58s
orders-api-84f7c9d6b5-aaaaa   1/1   Running        0   3m
orders-api-84f7c9d6b5-bbbbb   1/1   Running        0   3m
orders-api-84f7c9d6b5-ccccc   1/1   Running        0   3m
ProgressDeadlineExceeded
```

Three healthy old pods still serve; one new pod cannot start. Undo and look at the history:

```bash
kubectl -n lab05 rollout undo deploy/orders-api
kubectl -n lab05 rollout status deploy/orders-api
kubectl -n lab05 rollout history deploy/orders-api
```

```text
REVISION  CHANGE-CAUSE
1         v1: initial deploy nginx 1.30.5
3         v3: broken image
4         v2: nginx 1.30.6
```

The undo re-used revision 2's template as revision 4. The text in the CHANGE-CAUSE column of the new revision depends on the annotation present at the time (the exact value may differ from the example), so set a fresh `kubernetes.io/change-cause` after an undo if you need an accurate trail.

### 7.4 Pause and batch changes

```bash
kubectl -n lab05 rollout pause deploy/orders-api
kubectl -n lab05 set image deploy/orders-api orders-api=nginx:1.30.5-alpine
kubectl -n lab05 set resources deploy/orders-api -c orders-api --requests=cpu=50m,memory=32Mi
kubectl -n lab05 rollout resume deploy/orders-api
kubectl -n lab05 rollout history deploy/orders-api | tail -n 2
```

Two edits, one new revision.

### 7.5 Scale and restart

```bash
kubectl -n lab05 scale deploy/orders-api --replicas=5     # no new ReplicaSet
kubectl -n lab05 rollout restart deploy/orders-api        # new ReplicaSet, same image
kubectl -n lab05 get rs
```

## 8. Hands-on lab

**C15-LAB05: Ship and roll back the orders API** (tier: local-k8s, free, about 60 minutes). Full instructions: `labs/LAB05_Ship_And_Roll_Back_The_Orders_API/README.md`.

You deploy `orders-api` v1 (NGINX 1.30.5 as a stand-in whose `Server` header shows the version), run a request loop, roll out v2 while it runs, roll out a broken v3 whose image cannot be pulled, observe the stalled rollout and roll back. Success: the loop records no failed requests during the v2 rollout and the history shows the undo; `bash check.sh` prints only `PASS` lines.

```bash
cd labs/LAB05_Ship_And_Roll_Back_The_Orders_API
bash setup.sh        # cluster, namespace, starter files in ~/c15-lab05
bash check.sh        # FAIL until you have done the rollouts
```

`bash solution.sh` performs the lab; `bash cleanup.sh` removes it.

**In-browser practice.** A SIM-K8S simulation is planned for this lesson: run rolling updates with different `maxSurge` and `maxUnavailable` values and watch the ReplicaSets, in the browser. Until it exists, the kind lab (and the stretch goals) cover the same ground.

**Honest status.** Not run end to end (authored without Docker). Manifests validated offline against the Kubernetes 1.37 schemas. The zero-failure result and exact outputs are expected, not observed.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `kubectl apply` of a new image under the same tag does nothing | The pod template is unchanged | use a new tag or digest; `rollout restart` only as a stopgap |
| Rollout "succeeds" but the new version is broken | No readiness probe (or a probe that always passes) | add a meaningful readiness probe and `minReadySeconds` |
| Brief errors during every release | `maxUnavailable` above 0 on a service at capacity, or no `preStop`/SIGTERM handling | `maxUnavailable: 0`, graceful termination (C15-L04) |
| Rollout hangs at "1 old replicas are pending termination" | Old pods are stuck `Terminating` (SIGTERM ignored, finalizer) | check pod logs, grace period, `describe` |
| Rollout stalls with `Pending` new pods | No capacity for the surge, quota exceeded, or an unschedulable template | `kubectl describe pod`; reduce surge or add capacity |
| `field is immutable` when changing `spec.selector` | Selectors cannot change after creation | delete and recreate the Deployment (accepting the downtime), or plan the migration |
| `rollout undo` does nothing useful | Only one revision exists, or `revisionHistoryLimit: 0` | keep a history limit of at least 3 to 10 |
| History is full of `<none>` change causes | No annotation | annotate after each change, ideally from the pipeline |
| Two ReplicaSets both have pods after a "finished" rollout | A rollout is paused | `kubectl rollout resume` |
| Pods keep restarting after `apply` | New template has a crash bug | `rollout status` fails; `undo`; read `--previous` logs |
| A Deployment keeps scaling back to its manifest value | An autoscaler or someone else owns `replicas` | remove `replicas` from the manifest when HPA is used (C15-L24) |

## 10. Best practices

- **Always define a readiness probe** on rolled-out workloads; add `minReadySeconds` so flapping pods are not counted.
- **Choose surge and unavailability deliberately**: `maxUnavailable: 0` with a small surge for services near capacity.
- **Immutable image references** (version tags or digests); never rely on `latest`.
- **Keep revision history** (the default of 10 is fine) and annotate change causes from your pipeline.
- **Gate pipelines on `kubectl rollout status`** with a timeout, and have a defined rollback step.
- **Design for mixed versions**: backward-compatible database and API changes during a rollout.
- **Use `Recreate` only with a reason**, and document it.
- **Keep manifests in Git**; treat `kubectl set image` as an emergency or demo tool.
- **Omit `replicas` from manifests when an autoscaler manages them.**

## 11. Knowledge check

Answers are in `exercises/L05_answers.md`.

1. **(Multiple choice)** Which change to a Deployment triggers a new rollout? a) `kubectl scale --replicas=5`  b) editing `spec.template.spec.containers[0].image`  c) adding an annotation to the Deployment's metadata  d) changing `revisionHistoryLimit`
2. **(Calculation)** A Deployment has `replicas: 8`, `maxSurge: 25%`, `maxUnavailable: 25%`. State the maximum number of pods during a rollout and the minimum number of available pods.
3. **(Calculation)** Repeat for `replicas: 3` with the defaults, and say what kind of rollout (surge-first or unavailable-first) this produces.
4. **(Conceptual)** Explain how a Deployment uses the `pod-template-hash` label and why two ReplicaSets of the same Deployment do not take over each other's pods.
5. **(Scenario)** A new version starts but fails its readiness check. With `maxSurge: 1`, `maxUnavailable: 0` and `progressDeadlineSeconds: 120`, describe what the cluster does for the first three minutes, and what your pipeline should do.
6. **(Multiple choice)** What does `minReadySeconds` change? a) how often probes run  b) how long a ready pod must stay ready before it counts as available  c) how long the old pod waits before termination  d) the grace period
7. **(Practical)** Write the commands to: roll out image `orders-api:2.1.0`, wait for it with a 2-minute limit, show revision 3's template, and return to revision 2.
8. **(Scenario)** A schema migration makes `inventory-api` v2 unreadable by v1. Which strategy do you choose and what is the better long-term fix?
9. **(Interpretation)** `kubectl get deploy` shows `READY 4/5  UP-TO-DATE 5  AVAILABLE 4`. What might be happening? Name the command that tells you why.
10. **(Practical)** Explain how to apply three changes (image, env var, resources) as one rollout, and what happens to the revision numbering if you apply them one by one.

## 12. Practical assignment

**Scenario.** The Brewbase team ships `orders-api` and `inventory-api` several times a day. They need a rollout design that tolerates bad releases and a runbook for rollbacks.

**Requirements.** On the LAB05 cluster:

1. Write Deployments `orders-api` (4 replicas) and `inventory-api` (2 replicas, using a different stand-in image tag), each with a readiness probe, `minReadySeconds`, `preStop` sleep, and a rolling update strategy you justify in notes with the numbers for maximum pods and minimum available.
2. Ship a new version of `orders-api` under a request loop and show zero failures; capture the ReplicaSet counts over time (`kubectl get rs -w` output or a script that samples every second).
3. Ship a bad version two different ways: (a) an image that does not exist; (b) an image that starts but whose readiness probe path returns 404 (use a probe path that does not exist on nginx). Report how each stalls and how `kubectl rollout status` and `describe` reveal it.
4. Write `rollback.sh` that runs `kubectl rollout status --timeout=...` after a deploy, and rolls back on failure with an annotation `change-cause` recording the rollback. Demonstrate it on the bad version.
5. Set `inventory-api` to `Recreate`, measure the gap with the loop, and write when this choice would be justified.
6. Compare a rollout with `maxSurge: 100%, maxUnavailable: 0` and `maxSurge: 0, maxUnavailable: 1`: record the peak pod count and the time to completion of each.

**Acceptance criteria:** loops show zero failures for the good rollouts; the bad rollouts stall without any outage; `rollback.sh` returns the Deployment to the previous good image and exits non-zero on failure; the notes contain the numeric reasoning and the measured gap for `Recreate`.

Hints: `exercises/L05_hints.md`. Reference solution: `exercises/L05_solution.md`.

## 13. Lesson summary

- A **Deployment** owns **ReplicaSets** (one per pod template, named with the `pod-template-hash`), which own **Pods**. Deleting the Deployment cascades through `ownerReferences`.
- A rollout is triggered by a change to `spec.template`; scaling is not a rollout. The selector is immutable.
- `RollingUpdate` is bounded by `maxSurge` (extra pods) and `maxUnavailable` (missing pods); percentages round up for surge and down for unavailable; both cannot be zero. `Recreate` stops everything first.
- A pod must be **ready** and stay ready for `minReadySeconds` to count as **available**. Without a readiness probe, bad versions roll out successfully. `progressDeadlineSeconds` makes a stuck rollout fail visibly but does not roll back by itself.
- `kubectl rollout status|history|undo|pause|resume|restart` operate rollouts; an undo creates a new revision from an old template. Annotate `kubernetes.io/change-cause` yourself.
- Plan for mixed versions during a rollout; use immutable image references; keep manifests in Git.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes authors), <https://kubernetes.io/docs/home/>: "Deployments" and "Performing a Rolling Update" in the Concepts and Tutorials sections.
- **A visual guide on troubleshooting Kubernetes deployments** (LearnKube), <https://learnkube.com/troubleshooting-deployments>: what to check when a Deployment does not roll out.
- Next lesson: [C15-L06](L06_Configuration_And_Secrets.md).


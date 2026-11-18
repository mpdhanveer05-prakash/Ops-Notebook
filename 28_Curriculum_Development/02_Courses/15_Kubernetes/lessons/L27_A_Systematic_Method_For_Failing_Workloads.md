---
id: C15-L27
course: C15
module: C15-M8
title: A systematic method for failing workloads
level: advanced
type: hands-on
estimated_minutes: 165
prerequisites: [C15-L26, C15-L22]
environment: local-k8s
cost: "Free. kind on Docker Engine; public busybox image only."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "kubectl v1.37.x", "Bash on Ubuntu 24.04"]
diagrams: [C15-D20]
labs: [C15-LAB27]
deprecations: [DEP-42]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# A systematic method for failing workloads

## 1. Lesson introduction

It is Saturday, 18:20. The pager says Brewbase checkout is failing. You open a terminal and `kubectl get pods` shows a wall of statuses: `CrashLoopBackOff`, `ImagePullBackOff`, `Pending`, `ContainerCreating`, `Terminating`. An inexperienced engineer starts changing things: restarting Pods, editing the Deployment, deleting the namespace "to get a clean state". Each action destroys evidence, and an hour later nobody knows what the original problem was.

A **status** in `kubectl get pods` is not a diagnosis; it is a pointer. Each one names a stage of the Pod's journey and the component that reported it, and each has a short list of causes that leave different evidence. If you work in a fixed order (scope, status, describe, events, logs, inspect from inside, compare with known-good), most failures resolve in minutes, and you can write down what happened for the next person.

This lesson gives you that method and then applies it to the failures you will meet most often: crash loops, image pull errors, configuration errors, out-of-memory kills, Pending and ContainerCreating Pods, and Pods stuck in `Terminating`. You will use `kubectl debug` for the awkward cases and finish each investigation with a short **incident note**.

**The problem this lesson solves:** under pressure, guessing is slow and destructive. A repeatable workflow turns a vague "it is broken" into a named cause with evidence, a fix and a prevention, and it works on workloads you have never seen.

## 2. Prerequisites

- C15-L26: events, logs, `kubectl top`, metrics and alerts as signals.
- C15-L22: NetworkPolicy and RBAC denials as failure causes.
- C15-L23 for Pending (scheduling) and C12-L06 and C12-L16 for the container-level diagnosis that this lesson generalises (exit codes, OOM, image pulls).

**Self-check:**

1. What does exit code 137 mean? (128 + 9: the process was killed with SIGKILL, often by the OOM killer.)
2. Which component starts containers on a node? (The kubelet, through the container runtime.)
3. What is the difference between a Pod's `phase` and a container's `state`? (Phase is the Pod summary: Pending, Running, Succeeded, Failed; state is per container: Waiting, Running, Terminated with a reason.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply a repeatable workflow (scope, status, describe, events, logs, exec or debug, compare with known-good) to any failing workload.
2. Diagnose CrashLoopBackOff, ImagePullBackOff and ErrImagePull, CreateContainerConfigError, OOMKilled, Pending and stuck Terminating pods from their evidence.
3. Fix private-registry pull failures with imagePullSecrets and explain the effect of registry rate limits.
4. Record findings in an incident note with timeline, cause, fix and prevention.

## 4. Conceptual explanation

### 4.1 The workflow

Work through these steps in order and stop as soon as you have a cause with evidence:

1. **Scope.** What is failing, since when, and how widely? One Pod, one Deployment, one namespace, one node, everything? `kubectl get pods -A | grep -v Running`, `kubectl get nodes`. Scope tells you whether to look at the workload, the node or the platform (C15-L28). Ask what changed recently.
2. **Status.** Read the `STATUS` and `READY` columns, `RESTARTS` and `AGE`. Use `kubectl get pod NAME -o wide` for the node. The status string is a pointer (section 4.2).
3. **Describe.** `kubectl describe pod NAME`: read **State**, **Last State** (reason, exit code), **Conditions**, volumes and, at the bottom, **Events**.
4. **Events.** `kubectl events --for pod/NAME` or `kubectl get events --sort-by=.lastTimestamp`. Events name the component (`scheduler`, `kubelet`, `replicaset-controller`) and the exact error. If a controller has no Pods, describe the ReplicaSet or Job instead.
5. **Logs.** `kubectl logs NAME` and **`--previous`** for a restarted container; `-c CONTAINER` for multi-container Pods, `--all-containers` to see them all.
6. **Exec or debug.** If the container runs, `kubectl exec -it NAME -- sh` to inspect files, environment, DNS, and connectivity. If it does not, or has no shell, use an **ephemeral debug container** or a **debug copy** (section 4.8).
7. **Compare with known-good.** `kubectl diff -f manifest.yaml`, `kubectl rollout history deploy/NAME`, `kubectl rollout history deploy/NAME --revision=N`, another environment's manifests, or the last Git commit. The cause is usually the **difference**.
8. **Fix, verify, write down.** Make one change, confirm recovery with the same evidence you used to diagnose, and write the incident note (section 4.9).

**Rules of the road:** change one thing at a time; do not delete Pods, namespaces or PVCs to "reset" before you have captured logs and `describe` output; prefer reversible actions (`rollout undo`, scale down) when users are affected, and diagnose afterwards.

### 4.2 Statuses and where they come from

The `STATUS` column mixes the Pod phase with the reason of a waiting or terminated container. Knowing **who** reports each tells you where to look:

| Status | Reported by | Meaning |
|---|---|---|
| `Pending` (no node) | Scheduler | No node satisfies the Pod (C15-L23) |
| `ContainerCreating` | Kubelet | Assigned to a node; setting up sandbox, volumes, network or pulling the image |
| `ImagePullBackOff`, `ErrImagePull` | Kubelet | The runtime cannot pull the image |
| `CreateContainerConfigError` | Kubelet | Container config cannot be built (missing ConfigMap or Secret key) |
| `CreateContainerError`, `RunContainerError` | Runtime | The runtime could not create or start the container (bad command, bad mount) |
| `CrashLoopBackOff` | Kubelet | The container keeps exiting; restarts are spaced out with growing delay (10s, 20s, ... up to 5 minutes) |
| `OOMKilled` (in Last State) | Kernel through runtime | Killed for exceeding its memory limit |
| `Evicted` | Kubelet | Removed because the node ran short of memory, disk or PIDs |
| `Terminating` | API server and kubelet | Deletion requested but not yet complete |
| `Completed`, `Error` | Kubelet | Container exited 0 or non-zero (for Jobs and one-shot Pods) |
| `Running` but not `Ready` | Kubelet probes | Readiness probe failing: no traffic is sent (C15-L07) |

### 4.3 CrashLoopBackOff

The container starts, exits and is restarted, again and again. The **exit code** and the **previous logs** name the cause:

- `kubectl describe pod` shows `Last State: Terminated  Reason: Error  Exit Code: 1`. Read `kubectl logs NAME --previous`: a stack trace, "connection refused" to a dependency, a missing environment variable.
- **Exit code 127 / 126**: the command was not found or not executable. A typo in `command` or `args`, the wrong image or a script without a shebang or with Windows line endings (C12-L06). The log is often empty or says `exec: "foo": executable file not found in $PATH`.
- **Exit code 137**: killed, often OOM (section 4.5). **143**: terminated by SIGTERM (graceful stop, or a failed liveness probe).
- **Exit code 0** in a loop: the container ran to completion but the Pod expects a long-running process (for example a shell with no TTY, or a `command` that is not a server). Use a Job if the work is finite.
- **Failing liveness probe**: events show `Liveness probe failed`, then the kubelet kills the container. The application may be fine and the probe wrong (port, path, too short `initialDelaySeconds`; C15-L07).
- **Missing configuration**: the process exits at start because a file, environment variable or dependency is absent. The Brewbase switch `BAD_CONFIG_KEY` simulates this.

Because the loop hides the first failure, always read `--previous` and the **first** restart if you can (events and logs rotate).

### 4.4 ImagePullBackOff and ErrImagePull

`ErrImagePull` is the pull error; `ImagePullBackOff` is the kubelet waiting before retrying. The event under `Failed` carries the real message. Typical causes:

| Event message contains | Cause | Fix |
|---|---|---|
| `manifest unknown`, `not found` | Wrong tag or image name, tag deleted | Correct the reference; check the registry |
| `pull access denied`, `authorization failed`, `unauthorized` | Private registry without credentials, or the wrong credentials | Create a docker-registry Secret and set `imagePullSecrets` |
| `toomanyrequests` | Registry rate limit (Docker Hub anonymous pulls) | Authenticate, use a mirror or pull-through cache, or pre-load images |
| `no match for platform`, `exec format error` | Architecture mismatch (an amd64-only image on an arm64 node) | Use a multi-architecture image or select nodes by `kubernetes.io/arch` |
| `i/o timeout`, `no such host`, `x509` | Node cannot reach the registry, DNS, proxy or TLS trust problem | Check node networking, proxy settings, CA certificates |

**Private registries.** Create a Secret of type `kubernetes.io/dockerconfigjson` and reference it:

```bash
kubectl create secret docker-registry regcred -n brewbase \
  --docker-server=registry.example.com --docker-username=ci --docker-password="$REGISTRY_TOKEN"
kubectl patch serviceaccount default -n brewbase -p '{"imagePullSecrets":[{"name":"regcred"}]}'
```

Patching the ServiceAccount means every Pod in the namespace that uses it gets the credential; alternatively set `spec.imagePullSecrets` per Pod template. The Secret must be in the **same namespace** as the Pod.

**Rate limits (DEP-42).** Docker Hub limits anonymous pulls (100 per six hours per IP address) and Personal accounts (200 per six hours); a short-lived plan to cut these to 10 per hour was announced for April 2025 but never enforced. A cluster whose nodes share one NAT address can hit the limit during a busy rollout, and the symptom is `toomanyrequests` on many Pods at once. Authenticating, mirroring images to your own registry and a pull-through cache (C12-L13) are the cures.

### 4.5 Config errors, OOMKilled and Evicted

**`CreateContainerConfigError`.** The kubelet cannot assemble the container because something it references is missing: a ConfigMap or Secret that does not exist (`configmap "app-config" not found`), a key that is not in it (`couldn't find key DB_HOST in ConfigMap brewbase/app-config`), or an invalid security setting (`container has runAsNonRoot and image will run as root`). The Pod never starts, so there are **no logs**; `describe` and events hold the message. Fix the reference or create the object (C15-L06). Note that a *required* reference (`secretKeyRef` without `optional: true`) blocks the Pod, whereas a missing key in an `envFrom` ConfigMap simply gives fewer variables.

**`OOMKilled`.** A container that exceeds its memory limit is killed by the kernel. Evidence: `describe pod` shows `Last State: Terminated  Reason: OOMKilled  Exit Code: 137`. The application's logs usually just stop. The memory limit is hard: unlike CPU, memory cannot be throttled. Check `kubectl top pod` and Prometheus working-set memory against the limit; fix by raising the limit based on measurement, reducing the application's memory use or fixing a leak. A limit that is too low for start-up peaks is a classic cause. Distinguish this from **eviction**: an *OOMKilled* container exceeded **its own limit**, while an *Evicted* Pod was removed by the kubelet because the **node** ran short (`The node was low on resource: memory`), which tends to hit Pods using more than they requested first (C15-L07, QoS classes). Evicted Pods stay in the list as `Failed` objects until cleaned up.

### 4.6 Pending and ContainerCreating

**Pending with no node** is a scheduling problem: read the `FailedScheduling` event as in C15-L23 (resources, taints, affinity, volume topology, quota).

**`ContainerCreating` for a long time** means the Pod has a node, and the kubelet is stuck preparing it. Check events:

- `FailedMount` / `Unable to attach or mount volumes`: a ConfigMap, Secret or PVC that does not exist or is not bound; a volume still attached to another node; a CSI driver problem (C15-L13, C15-L15).
- `FailedCreatePodSandBox` with `network plugin` errors: the CNI is not working on that node (C15-L10, C15-L28).
- Pulling a large image: events show `Pulling` and no error; be patient or check registry speed.

### 4.7 Stuck Terminating

A Pod stays `Terminating` when something prevents its removal:

- **Finalizers.** A string in `metadata.finalizers` means a controller must do clean-up before the object disappears. If that controller is gone or broken, the Pod waits forever. `kubectl get pod NAME -o jsonpath='{.metadata.finalizers}'`. Fix the owner of the finalizer first; removing it (`kubectl patch pod NAME -p '{"metadata":{"finalizers":null}}' --type=merge`) skips the clean-up and should be a conscious decision.
- **A long grace period** (`terminationGracePeriodSeconds`) or an application that ignores SIGTERM: the kubelet waits, then sends SIGKILL.
- **An unreachable node.** If the node is `NotReady` or gone, the kubelet cannot confirm that containers stopped, so the API server keeps the Pod `Terminating` (for StatefulSets this is deliberate, to avoid two Pods with the same identity). 
- **A volume that will not unmount.**

**Force deletion** (`kubectl delete pod NAME --force --grace-period=0`) removes the **API object** without waiting for the kubelet. It is acceptable for a Pod from a Deployment on a node you know is dead (the node will clean up when it returns), and for debugging objects. It is dangerous for StatefulSet Pods and for anything on a node that may still be running it, because the old and new Pod may then run at once and corrupt data. Confirm the node state first, and write down why you did it.

### 4.8 Debugging a running or broken Pod

When `exec` is impossible (the container crashes at once, or the image has no shell), use **`kubectl debug`**:

```bash
# attach a throwaway container with tools to the running Pod, sharing its process namespace
kubectl debug -it POD --image=docker.io/nicolaka/netshoot --target=CONTAINER

# make a copy of the Pod with a different command, so a crashing container stays alive for inspection
kubectl debug POD -it --copy-to=POD-debug --container=CONTAINER -- sh

# same copy, but with changed image or shared process namespace
kubectl debug POD --copy-to=POD-debug --share-processes --image=docker.io/library/busybox:1.36 -it -- sh

# a debugging Pod on a node, with the node's filesystem mounted at /host
kubectl debug node/NODE -it --image=docker.io/library/busybox:1.36
```

An **ephemeral container** (the first form) is added to the *live* Pod without restarting it and, with `--target`, shares the process namespace of that container, so you can see its processes and files under `/proc/PID/root`. `--copy-to` clones the Pod so you can change the command without touching the original (delete the copy afterwards). `debug node/...` starts a Pod on that node with the host filesystem mounted at `/host`, useful for kubelet and runtime log inspection (C15-L28).

### 4.9 Compare with known-good, and write the incident note

The fastest diagnosis is often a **diff**: what changed between "worked" and "broken"? `kubectl rollout history deploy/NAME` lists revisions; `kubectl rollout history deploy/NAME --revision=3` prints one; `kubectl diff -f manifests/` shows what applying would change relative to the live object; Git history shows who changed what. For a failing rollout, `kubectl rollout undo deploy/NAME` restores service quickly, and you diagnose afterwards.

Finish every investigation with a short **incident note** (the full practice belongs to C22): **Timeline** (when it started, when detected, when fixed), **Impact** (who and what was affected), **Cause** (the verified root cause, with the evidence you saw), **Fix** (the exact change) and **Prevention** (the alert, test or guard that would catch it next time). Keep it blameless and factual. The lab asks for one paragraph per scenario.

## 5. Architecture and working principles

### 5.1 The decision tree

```mermaid
%% C15-D20 Workload troubleshooting decision tree
%% Used in: C15-L27. Alt text: A decision tree for a failing pod. It starts from kubectl get pods and branches by status. Pending leads to FailedScheduling events; ContainerCreating leads to mount and network events; ImagePullBackOff leads to the pull error message; CreateContainerConfigError leads to missing ConfigMap or Secret keys; CrashLoopBackOff leads to previous logs and exit codes including OOMKilled; Terminating leads to finalizers and nodes; Running but not Ready leads to readiness probes and Service endpoints. Every branch ends in fix, verify and write the incident note.
flowchart TD
    A["kubectl get pods: scope and status"] --> B{"STATUS?"}
    B -->|"Pending"| C["describe pod: FailedScheduling. Resources, taints, affinity, volume zone, quota (L23)"]
    B -->|"ContainerCreating"| D["describe pod events: FailedMount, sandbox or CNI errors, big image pull"]
    B -->|"ImagePullBackOff or ErrImagePull"| E["Event message: tag not found, unauthorized, toomanyrequests, platform mismatch"]
    B -->|"CreateContainerConfigError"| F["Missing ConfigMap, Secret or key; runAsNonRoot mismatch"]
    B -->|"CrashLoopBackOff"| G["logs --previous and Last State exit code"]
    G --> G1["137 OOMKilled: raise limit or fix leak"]
    G --> G2["126 or 127: bad command or args"]
    G --> G3["1: app error, config, dependency"]
    G --> G4["liveness probe failures: fix probe or app"]
    B -->|"Terminating"| H["finalizers, unreachable node, long grace period: force delete only if safe"]
    B -->|"Running but not Ready or no traffic"| I["readiness probe, Service selector and EndpointSlices, NetworkPolicy"]
    C --> Z["Fix one thing, verify with the same evidence"]
    D --> Z
    E --> Z
    F --> Z
    G1 --> Z
    G2 --> Z
    G3 --> Z
    G4 --> Z
    H --> Z
    I --> Z
    Z --> Y["Write the incident note: timeline, cause, fix, prevention"]
```

*Figure 1. A workload troubleshooting decision tree.*

How to read it:

1. Start from scope and status: `kubectl get pods`.
2. Follow the branch for the status; each branch names the one place (describe, events, previous logs, Service) that holds the evidence.
3. Fix one thing, verify using the same evidence that diagnosed the problem, and record the note.

**Alt text:** a decision tree from pod status to the evidence to read for each class of failure, ending in fix, verify and incident note.

### 5.2 Who writes the evidence

Three components produce most evidence, which is why the method reads the same few places: the **scheduler** writes `FailedScheduling` events; the **kubelet** writes container states, probe results, image pull, mount and sandbox events, and `OOMKilled` reasons from the runtime; **controllers** (ReplicaSet, Job, StatefulSet) write `FailedCreate` events when they cannot create Pods (quota, admission, missing ServiceAccount). If a Pod object does not exist, the evidence is on its **controller**, not on the Pod.

### 5.3 Why `describe` beats `get -o yaml` at first

`describe` combines the object, its related events and a human-readable summary of states and conditions. `get -o yaml` gives the full `status` (container statuses, `lastState`, conditions) and is better for scripting and exact fields such as `lastState.terminated.exitCode`. Use `describe` to find the story, `jsonpath` to extract the exact fact.

## 6. Real-world engineering examples

1. **The typo in `command`.** A new release crash-loops with exit code 127 in every Pod. The diff against the previous revision shows `command: ["/app/server"]` became `["/app/sever"]`. `kubectl rollout undo` restores service in a minute; a test that starts the container in CI is added.
2. **Friday's pull limit.** A cluster of 30 nodes behind a single NAT address upgrades a DaemonSet that pulls from Docker Hub. Half of the new Pods fail with `toomanyrequests`. The team authenticates pulls with an `imagePullSecret` and mirrors base images to its own registry.
3. **The silent OOM.** `orders-api` restarts every few hours with exit code 137 and no error in the logs. `Last State` says OOMKilled and memory working set graphs show a steady climb: a leak. A higher limit buys time; the real fix is in the code.
4. **A Pod that would not die.** A node was powered off during maintenance. Its StatefulSet Pod stays `Terminating` for hours. The engineer confirms the node is really off, force-deletes the Pod, and records why, so the replacement can start without two Pods sharing a volume.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

Linux (Ubuntu 24.04) with a kind cluster. Each example is a small broken Pod; messages are typical.

### 7.1 CrashLoopBackOff by exit code

```bash
kubectl create namespace demo
kubectl -n demo run crash --image=docker.io/library/busybox:1.36 -- sh -c 'echo starting; echo "missing DB_HOST" >&2; exit 1'
kubectl -n demo get pod crash
kubectl -n demo logs crash --previous
kubectl -n demo get pod crash -o jsonpath='{.status.containerStatuses[0].lastState.terminated}'
```

```text
NAME    READY   STATUS             RESTARTS      AGE
crash   0/1     CrashLoopBackOff   3 (30s ago)   75s
starting
missing DB_HOST
{"containerID":"...","exitCode":1,"finishedAt":"...","reason":"Error","startedAt":"..."}
```

### 7.2 ImagePullBackOff

```bash
kubectl -n demo run pull --image=docker.io/library/busybox:no-such-tag
kubectl -n demo describe pod pull | tail -6
```

```text
Warning  Failed   ...  Failed to pull image "docker.io/library/busybox:no-such-tag": ... not found
Warning  Failed   ...  Error: ErrImagePull
Normal   BackOff  ...  Back-off pulling image "docker.io/library/busybox:no-such-tag"
Warning  Failed   ...  Error: ImagePullBackOff
```

### 7.3 CreateContainerConfigError

```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata: {name: cfg, namespace: demo}
spec:
  containers:
    - name: c
      image: docker.io/library/busybox:1.36
      command: ["sleep", "3600"]
      env:
        - name: DB_HOST
          valueFrom: {configMapKeyRef: {name: app-config, key: DB_HOST}}
EOF
kubectl -n demo get pod cfg
kubectl -n demo describe pod cfg | grep -A2 Warning
```

```text
cfg   0/1   CreateContainerConfigError   0   10s
Warning  Failed  ...  Error: configmap "app-config" not found
```

Create the ConfigMap and the Pod starts without being touched: `kubectl -n demo create configmap app-config --from-literal=DB_HOST=db`.

### 7.4 OOMKilled

```bash
kubectl -n demo run hog --image=docker.io/library/busybox:1.36 --overrides='{"spec":{"containers":[{"name":"hog","image":"docker.io/library/busybox:1.36","command":["sh","-c","x=$(head -c 30000000 /dev/zero | tr \"\\0\" a); sleep 3600"],"resources":{"limits":{"memory":"16Mi"}}}]}}'
kubectl -n demo describe pod hog | grep -A4 "Last State"
```

```text
Last State:     Terminated
  Reason:       OOMKilled
  Exit Code:    137
```

(Exact timing varies; the Pod will be in `OOMKilled` or `CrashLoopBackOff`.) Raise the limit to 128Mi and the shell survives.

### 7.5 A stuck Terminating Pod and debug

```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata: {name: stuck, namespace: demo, finalizers: ["lab.brewbase.dev/hold"]}
spec:
  containers: [{name: c, image: docker.io/library/busybox:1.36, command: ["sleep", "3600"]}]
EOF
kubectl -n demo delete pod stuck --wait=false
kubectl -n demo get pod stuck
kubectl -n demo get pod stuck -o jsonpath='{.metadata.finalizers}'
kubectl -n demo patch pod stuck --type=merge -p '{"metadata":{"finalizers":null}}'
```

The Pod shows `Terminating` with a deletion timestamp until the finalizer is removed; in real life, ask what owns that finalizer first. For a crashing container, `kubectl -n demo debug crash -it --copy-to=crash-debug --container=crash -- sh` gives you a shell in a copy whose command is replaced by `sh`.

## 8. Hands-on lab

**Lab C15-LAB27, Break the cluster: eight failing workloads** (tier `local-k8s`, free, about 120 to 150 minutes, **broken start**). Folder: `labs/LAB27_Break_The_Cluster_Eight_Failing_Workloads/`.

`setup.sh` creates a kind cluster and a namespace `lab27` with **eight independent broken workloads**, named neutrally (`s1` to `s8`) so the name gives nothing away. Each is a different failure class from this lesson. For each scenario you: scope and read the status; describe and read events; read logs; decide the cause; fix it with one change; verify; and write a **one-paragraph incident note** in `~/c15-lab27/incident.md` under the heading `## S1` to `## S8` (symptom, evidence, cause, fix, prevention). A timer and graded hints are in `exercises/L27_hints.md` (use a hint, subtract points yourself, as the lab is self-scored). `check.sh` fails after setup, checks every workload is healthy and that each note names the correct cause with a keyword check; `solution.sh` applies the fixes and writes reference notes. The **SIM-K8S** simulation (coming on the website) offers the same diagnosis practice in the browser.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| You restart the Pod and the problem returns | The cause is in the template, not the Pod | Fix the Deployment, not the instance |
| `logs` is empty for a Pod that never started | Container never ran (config error, pull error) | Read `describe` and events instead |
| `logs` shows nothing useful for a crash | Looking at the current instance | `--previous` |
| You deleted a Pod and lost the evidence | Acted before capturing | Capture `describe` and logs first; consider `kubectl debug --copy-to` |
| `ImagePullBackOff` after you "fixed" the tag | Old ReplicaSet or typo; Pod template not updated | `kubectl rollout status`; check the live image with `jsonpath` |
| A change had no effect | Edited a Pod directly, or edited Git but not the cluster | Edit the owning Deployment, check GitOps sync |
| `kubectl exec` fails: no shell | Minimal image | `kubectl debug -it --image=...` |
| Force delete made things worse | StatefulSet or live node | Confirm node state first; prefer fixing the finalizer's owner |
| Fixed one scenario but another appears | Multiple faults in one workload | Re-run the workflow from step 2 |
| Cannot tell which component reported an error | Not reading the event's source | Look at `FROM` (scheduler, kubelet, replicaset-controller) |

## 10. Best practices

- **Follow the order**: scope, status, describe, events, logs (`--previous`), exec or debug, compare, then fix.
- **Capture before you change**: `kubectl describe` and logs into a file; use `--copy-to` for experiments.
- **One change at a time**, verified by the same evidence that diagnosed it.
- **Prefer rollback when users are affected**, and investigate after service is restored.
- **Read events from the owner when a Pod does not exist** (ReplicaSet, Job, StatefulSet).
- **Use `jsonpath` for exact facts** (`lastState.terminated.exitCode`, finalizers, images).
- **Treat force deletion and finalizer removal as deliberate acts** and record why.
- **Make failures cheap to see**: probes that tell the truth, structured logs, restart alerts (C15-L26).
- **Write the incident note every time**; it is how the same failure gets prevented.
- **Authenticate and mirror image pulls** to avoid registry rate limits.

## 11. Knowledge check

1. A Pod is `CrashLoopBackOff`. Which two commands give you the most information first, and what do you look for in each?
2. Match each to its likely cause: (i) exit code 127; (ii) exit code 137 with `OOMKilled`; (iii) `CreateContainerConfigError`; (iv) `ErrImagePull` with `toomanyrequests`.
3. A Deployment shows `0/3` and no Pods. Where is the evidence and what are two possible causes?
4. Explain the difference between `OOMKilled` and `Evicted`.
5. Why does a Pod stuck in `ContainerCreating` have no logs, and where do you look?
6. List three causes of a Pod stuck in `Terminating`, and say when force deletion is and is not acceptable.
7. Write the commands to give a namespace's Pods credentials for a private registry, and say what happens if the Secret is in a different namespace.
8. A container has no shell and crashes at once. Describe two ways to inspect it.
9. Write an incident note (five lines) for: `orders-api` crash-loops after a release because an environment variable name was misspelt in the Deployment; rollback restored service in 6 minutes.

Answers are in `exercises/L27_answers.md`.

## 12. Practical assignment

You are on call. For three workloads that you have not seen (use the lab's setup but ignore the names; or have a colleague break three Deployments in a scratch namespace in different ways):

1. Diagnose each using the workflow, and keep a log of the commands you ran in order.
2. Write an incident note for each (timeline, impact, cause with evidence, fix, prevention).
3. For each, state which signal earlier in the pipeline (an alert from C15-L26, a probe, a CI check, a policy) would have caught it before users noticed.
4. Create a one-page personal checklist of the first five commands you run for each of: Pending, ContainerCreating, ImagePullBackOff, CrashLoopBackOff, Terminating.

Acceptance criteria: the cause in each note matches the evidence quoted; fixes are single, verified changes; no unnecessary deletions; the checklist uses the right command for each status. Hints: `exercises/L27_hints.md`; reference solution: `exercises/L27_solution.md`.

## 13. Lesson summary

- A status is a pointer. Work in order: scope, status, describe, events, logs (`--previous`), exec or debug, compare with known-good, fix, verify, write down.
- Know who reports each status: scheduler (Pending), kubelet (everything about starting and probing), controllers (`FailedCreate`).
- CrashLoopBackOff: exit code and previous logs; 127 command, 137 OOM, liveness failures, missing config.
- ImagePullBackOff: read the event message (tag, credentials, rate limit, architecture); use `imagePullSecrets`; authenticate or mirror to avoid Docker Hub limits (100 per six hours anonymous).
- CreateContainerConfigError means a missing ConfigMap, Secret or key and produces no logs.
- OOMKilled is a container exceeding its own limit; Evicted is the node running short.
- Terminating hangs on finalizers, unreachable nodes and grace periods; force delete only when you know the node state.
- `kubectl debug` (ephemeral container, `--copy-to`, node) reaches Pods you cannot exec into. Close with an incident note. C15-L28 applies the same method to platform faults.

## 14. Further learning

- A visual guide on troubleshooting Kubernetes deployments (`learnk8s_troubleshooting`), https://learnkube.com/troubleshooting-deployments (LearnKube).
- Kubernetes documentation (`k8s_docs`): "Debug Pods", "Debug Running Pods" and "Debug Services", https://kubernetes.io/docs/home/ (Kubernetes project).
- Optional: C12-L06 and C12-L16 for the container-level view of the same failures, and C22 for incident management and postmortems.

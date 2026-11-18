---
id: C15-L04
course: C15
module: C15-M2
title: Pods - the unit of scheduling
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C15-L03]
environment: local-k8s
cost: "Free. kind and kubectl on a laptop or VM; public images only."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "kind v0.33.0", "kubectl v1.37.0"]
diagrams: [C15-D04]
labs: [C15-LAB04]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Pods - the unit of scheduling

## 1. Lesson introduction

On release day the Brewbase team deletes an `orders-api` pod to roll a configuration change, and for about three seconds customers get connection errors. The same afternoon, a new pod sits at `Init:0/1` for ten minutes and nobody knows why. A third pod keeps restarting and `kubectl logs` shows an empty screen, because it has just been restarted and the useful lines belong to the *previous* container. A fourth is built on a minimal image with no shell, and the engineer who needs to look inside cannot `exec` into it.

Each of these is a **pod** problem. The pod is the smallest thing Kubernetes schedules, and almost everything you do afterwards (Deployments, Services, probes, volumes, security) attaches to it. Many engineers use pods for months while holding a vague picture ("a container with extra steps"). The accurate picture explains why helper containers can share a network with your application, why init containers block start-up, what the status words really mean, and why shutting a pod down without dropping requests needs more than a signal.

You will learn what a pod is and why it exists, when to use multiple containers, init containers and native sidecars, how the pod and container states map to the words in `kubectl get pods`, how to inspect and debug running pods (including ones with no shell), and how termination works. The lab applies all of it to a Brewbase `orders-api` that waits for its database, ships its own logs and shuts down without losing a request.

**The problem this lesson solves:** starting, inspecting and stopping a workload reliably requires the exact semantics of a pod; guesswork produces dropped requests, mysterious restarts and unreadable failures.

## 2. Prerequisites

- [C15-L03](L03_Working_With_The_API_Objects_Manifests_And_Kubectl.md): manifests, labels, `kubectl get/describe/apply`.
- [C12-L04](../../12_Docker/lessons/L04_Container_Lifecycle_Signals_And_The_Docker_CLI.md): container lifecycle, signals and exit codes; [C12-L06](../../12_Docker/lessons/L06_Diagnosing_Containers_That_Crash_Exit_Or_Hang.md): diagnosing crashing containers.
- A kind cluster (C15-L01).

**Self-check:**

1. What does a container receive when `docker stop` is run, and what happens after the timeout? (SIGTERM, then SIGKILL after the grace period, default 10 seconds.)
2. Why does a process started by a shell wrapper in a Dockerfile `CMD` often ignore SIGTERM? (The shell is PID 1 and does not forward the signal; use `exec` or the exec form.)
3. What does exit code 137 mean? (128 + 9: killed by SIGKILL, often out-of-memory or a stop timeout.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write Pod specs with multiple containers, init containers and native sidecar containers and explain when each pattern fits.
2. Describe pod phases, container states and restart policies and read them from `kubectl describe` and events.
3. Inspect and debug running pods with `logs`, `exec`, `port-forward` and ephemeral debug containers.
4. Configure graceful termination with `terminationGracePeriodSeconds` and `preStop` hooks.

## 4. Conceptual explanation

### 4.1 Why pods, not containers

Kubernetes does not schedule containers; it schedules **pods**. A pod is a group of one or more containers that are always placed on the same node and share some resources:

- **One network identity.** All containers in a pod share one network namespace: one IP address, one set of ports, and they can reach each other on `localhost`. Two containers in the same pod cannot listen on the same port.
- **Shared volumes.** Containers can mount the same volume (for instance an `emptyDir`, a scratch directory that lives as long as the pod) to exchange files.
- **Shared lifecycle.** A pod is created, scheduled, and deleted as a unit. All its containers run on one node.
- **Optional shared IPC and process namespaces.** IPC (shared memory, semaphores) is shared by default. The process namespace is shared only when you set `shareProcessNamespace: true`, or when a debug container targets another container.

Why this design? Real applications often need a *main process plus a helper that must live right next to it*: a log shipper that reads the app's log file, a proxy that terminates TLS for the app on localhost, a script that waits until a database is reachable. If each were a separate scheduled unit, nothing would guarantee they land on the same machine or can share a disk. The pod is the answer: co-located, co-scheduled and co-fated containers with one address.

Under the hood a pod is implemented with a small **sandbox** (often called the *pause* container): the runtime creates it first, it holds the shared namespaces, and the application containers join them. You normally do not see it, but you will meet the name `pause` in `crictl pods` and in container lists.

**One main container per pod is the default.** Add a second container only when the helper must share the pod's network or files and must scale one-to-one with the main container. If two pieces can run on different nodes and scale independently (Brewbase's `orders-api` and `inventory-api`), they belong in different pods.

Three facts about pods that surprise newcomers:

1. A pod is **ephemeral and mostly immutable.** You cannot move it to another node, and most of its spec cannot be changed after creation (changing the image is allowed). You replace pods, you do not edit them. That is why controllers (Deployments, C15-L05) exist.
2. A **bare pod** (created directly, with no owner) is not recreated if its node fails or you delete it. Use bare pods for experiments and debugging only.
3. A pod's **name and IP are not stable.** A replacement has a new name and a new address; Services (C15-L09) provide stable names.

### 4.2 Multi-container patterns

| Pattern | Idea | Example |
|---|---|---|
| **Sidecar** | A helper that extends the main container and runs for the pod's whole life | log shipper tailing a file; a service-mesh proxy; a certificate refresher |
| **Adapter** | Normalises the main container's output | converts the app's custom metrics format to Prometheus format |
| **Ambassador** | Proxies the main container's outgoing connections | a local proxy that talks to a sharded database |
| **Init container** | A one-off step that must finish before the app starts | wait for a database, fetch configuration, run a quick check |

The first three are *roles* of long-running helpers and use the same mechanism. The fourth has a mechanism of its own, described next. Use multiple containers sparingly: each adds resources, start-up time and ways to fail.

### 4.3 Init containers

**Init containers** are listed in `spec.initContainers`. They run **one at a time, in order, each to successful completion** (exit code 0) *before* any regular container starts. If one fails, it is retried according to the pod's `restartPolicy` (with `Never`, the pod is marked failed). While they run, the pod's status reads `Init:0/2`, `Init:1/2` and so on. They share the pod's volumes and network but can use different images, so they can include tools (like `nc`, `psql`, or a migration CLI) that you do not want in the application image.

Good uses: waiting for a dependency (but see the warning below), populating a volume from another image, setting file permissions on a volume, one-time registration. Bad uses: anything long-running, and anything that hides a dependency problem the application should handle itself.

> **Warning.** "Wait for the database in an init container" is a convenient start-up order tool, not a substitute for retrying in the application. The database can still go away later, and every restart of the application would otherwise crash.

### 4.4 Native sidecar containers

Before Kubernetes 1.28 a sidecar was just another entry in `spec.containers`, which created two long-standing problems: there was no way to say "start this *before* the main container", and in a Job the pod never finished because the sidecar never exited. **Native sidecar containers** solve both. They are **init containers with `restartPolicy: Always`**:

```yaml
spec:
  initContainers:
    - name: log-tail
      image: busybox:1.37.0
      restartPolicy: Always          # makes this a sidecar
      command: ["sh", "-c", "tail -F /var/log/app/app.log"]
```

Behaviour:

- It starts **in init order** and the next init container starts once it is *started* (or ready, if it has a startup probe); it then **keeps running** next to the main containers.
- It is **restarted** if it fails, even if the pod's own `restartPolicy` is `Never`.
- It can have probes (startup, readiness, liveness), and it counts toward the pod's readiness.
- At shutdown, regular containers stop first and sidecars last (in reverse order), so the log shipper can still flush the final lines.
- In a **Job** the pod can complete when the main containers finish; the sidecar is terminated, which fixes the "Job never finishes" problem.

Native sidecars reached **stable in Kubernetes 1.33**, so on current clusters (1.35 to 1.37) they are the right way to run helpers. The older "second regular container" pattern still works and you will see it in existing manifests; prefer native sidecars when the helper must start early or end late.

### 4.5 Pod phases and container states

`kubectl get pods` shows a `STATUS` column that is *not* a single field. It is a friendly summary built from several. Know the real fields.

**Pod phase** (`status.phase`), a coarse summary:

| Phase | Meaning |
|---|---|
| `Pending` | accepted, but not all containers are running yet: waiting to be scheduled, pulling images, or running init containers |
| `Running` | bound to a node and at least one container is running (or starting or restarting) |
| `Succeeded` | all containers exited with 0 and will not restart (`restartPolicy` `Never` or `OnFailure`; typical for Jobs) |
| `Failed` | all containers ended and at least one failed, and will not restart |
| `Unknown` | the state cannot be determined, typically because the node is unreachable; rare in current versions |

**Container state** (`status.containerStatuses[*].state`), exactly one of:

| State | Meaning | Common `reason` values |
|---|---|---|
| `Waiting` | not running yet | `ContainerCreating`, `PodInitializing`, `ImagePullBackOff`, `ErrImagePull`, `CrashLoopBackOff` |
| `Running` | the process has started | (none; has `startedAt`) |
| `Terminated` | the process ended | `Completed`, `Error`, `OOMKilled`; with `exitCode` |

The words in `STATUS` such as `CrashLoopBackOff` or `Init:0/1` are *reasons* of waiting containers or init progress, not phases. A pod whose app crashes repeatedly has phase `Running` while its container flips between `Terminated` (`Error`) and `Waiting` (`CrashLoopBackOff`). Likewise a pod with a failing readiness probe is `Running` but has the condition `Ready=False`. Read the **conditions** too: `PodScheduled`, `Initialized`, `ContainersReady`, `Ready`. `kubectl describe pod` lists states, last states, exit codes and the events at the bottom, which is where you start any diagnosis.

### 4.6 Restart policy and back-off

`spec.restartPolicy` applies to all containers in the pod: `Always` (the default; restart whatever the exit code), `OnFailure` (restart only if exit code is non-zero) or `Never`. Pods in Deployments must use `Always`; Jobs use `OnFailure` or `Never` (C15-L08).

The kubelet restarts a failed container with an **exponential back-off**: roughly 10 seconds, then 20, 40, 80, ... capped at **5 minutes**, and the timer resets after a container has run successfully for 10 minutes. `CrashLoopBackOff` is simply the *waiting* state between those attempts: it says "the container keeps exiting and I am pausing before the next try". It is a symptom, not a cause. The cause is the exit code and the logs of the previous run.

```bash
kubectl logs orders-api-abc --previous        # the logs of the terminated container, not the new one
kubectl describe pod orders-api-abc           # Last State: Terminated, Reason: Error, Exit Code: 1
```

Decode the exit code with what you learned in C12-L06: `1` application error, `137` killed by SIGKILL (often `OOMKilled`, C15-L07), `143` terminated by SIGTERM, `126`/`127` command not executable or not found.

### 4.7 Debugging a running pod

Five tools cover almost everything.

```bash
kubectl logs web-1                         # current container, all of it
kubectl logs web-1 -c sidecar              # a specific container
kubectl logs web-1 --previous              # the previous (crashed) instance
kubectl logs -f --tail=50 -l app.kubernetes.io/name=web --all-containers   # follow several pods
kubectl exec -it web-1 -c app -- sh        # a shell in a container (if the image has one)
kubectl port-forward pod/web-1 8080:3000   # reach the pod from your laptop
```

`kubectl port-forward` tunnels through the API server to the pod (or `svc/<name>`); use it for one-off checks, never as a production path. `kubectl cp` copies files; `kubectl top pod` shows usage if metrics-server is installed (C15-L24).

**Ephemeral debug containers** solve the "no shell in the image" problem. Hardened images (distroless, `scratch`, the `pause` image) contain only your binary: no `sh`, no `curl`, no `ps`. Kubernetes lets you *add a temporary container to a running pod*:

```bash
kubectl debug -it web-1 --image=busybox:1.37.0 --target=app -c debugger --profile=general
```

The new container joins the pod's network and, with `--target`, the process namespace of the named container, so `ps`, `ls /proc/1/root` and `wget localhost:3000` all work against the real application. Ephemeral containers cannot be removed or restarted, and the pod cannot change them afterwards; they disappear with the pod. The `--profile` flag selects the security profile of the debug container (for example `general`, `baseline`, `restricted`, `netadmin`, `sysadmin`); pick the least privileged one that works and say so in your notes. Two more forms: `kubectl debug web-1 --copy-to=web-1-debug --image=...` makes a *copy* of the pod you can change (for example to override the command and keep a crashing container alive), and `kubectl debug node/<name> -it --image=busybox` starts a pod on a node with the node's filesystem mounted at `/host`.

### 4.8 Termination: SIGTERM, preStop, grace period, SIGKILL

When a pod is deleted, a precise sequence runs. The order matters because a part of it happens **in parallel**.

1. The API server sets `deletionTimestamp` on the pod; its status becomes `Terminating`.
2. **In parallel:** (a) the endpoint machinery marks the pod as terminating and removes it from Service endpoints, and `kube-proxy` and other consumers update rules on every node; (b) the kubelet starts shutting the pod's containers down.
3. For each container the kubelet runs the **`preStop` hook**, if any, and waits for it to finish.
4. The kubelet sends **SIGTERM** to the container's main process (PID 1 in the container).
5. If the container has not exited when **`terminationGracePeriodSeconds`** (default 30) has passed *since step 1*, the kubelet sends **SIGKILL**. The `preStop` time counts against the same budget.

The race in step 2 is the cause of dropped requests during shutdown: some nodes remove the pod from their load-balancing rules a moment *after* the application has already begun to stop, so a few requests still arrive at a pod that is exiting. Two defences work together:

- A **`preStop` hook that sleeps a few seconds** (for example `sleep 5`) keeps the application serving while the removal spreads through the cluster.
- The application must **handle SIGTERM**: stop accepting new connections, finish in-flight requests, then exit with code 0 before the grace period ends. If it runs as a shell wrapper that does not forward the signal, nothing hears SIGTERM and the container gets SIGKILL after 30 seconds. Use `exec` in the entrypoint or an init-style process, and test it.

Set `terminationGracePeriodSeconds` to *longer than the preStop sleep plus the time to drain*, and shorter than you would be willing to wait on every rollout.

### 4.9 Image pull policy and image references

`imagePullPolicy` controls whether the kubelet pulls the image on start: `Always` (check the registry each time), `IfNotPresent` (use a local copy if it exists) or `Never`. If you do not set it, Kubernetes chooses: `Always` when the tag is `latest` or absent, otherwise `IfNotPresent`. When the image is referenced **by digest** (`nginx@sha256:...`) the content is fixed, so `IfNotPresent` is safe. A **tag** can be re-pushed to point at different content, so a `Deployment` that pins only a tag can behave differently after a node pulls again. For production use immutable tags or digests (C12-L05, C12-L16); for kind, remember that images you build locally must be loaded into the cluster nodes with `kind load docker-image`.

## 5. Architecture and working principles

### 5.1 The life of a pod

```mermaid
%% C15-D04 Pod lifecycle and container states
%% Used in: C15-L04. Alt text: A state diagram of a pod. A pod starts Pending, runs its init containers in order, becomes Running when the app containers start, and ends as Succeeded or Failed. During deletion it gets a termination notice, runs preStop hooks, receives SIGTERM, and is killed with SIGKILL after the grace period. A separate group shows container states Waiting, Running and Terminated and the restart loop that produces CrashLoopBackOff.
stateDiagram-v2
    [*] --> Pending: pod created, not yet scheduled or containers not started
    Pending --> Init: scheduled, volumes and network ready
    Init --> Init: next init container (each must exit 0)
    Init --> Running: init done, app containers started
    Init --> Failed: init failed and restartPolicy Never
    Running --> Succeeded: all containers exit 0 (restartPolicy Never or OnFailure)
    Running --> Failed: a container fails and is not restarted
    Running --> Terminating: delete requested
    Terminating --> Terminating: preStop hook runs, then SIGTERM
    Terminating --> [*]: containers exit or SIGKILL after grace period
    Succeeded --> [*]
    Failed --> [*]
    state Running {
        [*] --> Waiting
        Waiting --> CRunning: container started
        CRunning --> Terminated: process exits
        Terminated --> Waiting: restart with back-off (CrashLoopBackOff)
        Terminated --> [*]: not restarted
    }
```

*Figure C15-D04. A pod's life and the state of each container inside it.*

1. A pod is created and is `Pending` until it is scheduled and its volumes and network exist. (In the API the phase stays `Pending` during init; `Init` in the picture is the stage that `kubectl` shows as `Init:n/m`.)
2. Init containers run one after another; each must exit 0.
3. When the last init container finishes, the app containers start and the pod phase becomes `Running`.
4. Inside, each container is `Waiting`, then `Running`, and when its process exits it is `Terminated`; with `restartPolicy: Always` it goes back to `Waiting` with a growing back-off (`CrashLoopBackOff`).
5. Pods that are allowed to finish end as `Succeeded` or `Failed`.
6. On delete the pod is `Terminating`: the `preStop` hook runs, SIGTERM is sent, and SIGKILL follows if the grace period expires.

*Alt text: a state diagram showing Pending, init stage, Running, Succeeded, Failed and Terminating for the pod, and Waiting, Running and Terminated with a restart loop for each container.*

### 5.2 What the kubelet does for a new pod

When the kubelet sees a pod assigned to its node it performs, in order: create the **sandbox** (shared namespaces) and ask the CNI plugin for an address; pull images according to `imagePullPolicy`; set up volumes; run init containers one by one; start sidecars (they are init containers with `restartPolicy: Always`, so the next step does not wait for them to finish); start the regular containers; begin probes (C15-L07); and report status. Each step leaves a trace in the pod's events (`Scheduled`, `Pulling`, `Pulled`, `Created`, `Started`) or in a waiting reason, so `kubectl describe pod` reads as a timeline.

### 5.3 Reading a symptom

| What you see | Meaning | Look at |
|---|---|---|
| `Pending`, no node | not scheduled | events: `FailedScheduling` (C15-L23) |
| `ContainerCreating` for long | sandbox, image pull, volume or CNI | events; node `crictl` |
| `Init:0/1` for long | the init container is still running or retrying | `kubectl logs pod -c init-name` |
| `Init:Error` / `Init:CrashLoopBackOff` | an init container exits non-zero | its logs, `--previous` |
| `ImagePullBackOff` | wrong name or tag, missing credentials, no network | events message |
| `CrashLoopBackOff` | the app exits repeatedly | `logs --previous`, exit code |
| `Running` but `READY 0/1` | readiness probe failing | `describe` conditions, probe path and port |
| `Terminating` for minutes | the app ignores SIGTERM or a finalizer blocks | logs, grace period, `metadata.finalizers` |
| `Completed` | the container exited 0 and will not restart | expected for Jobs |

## 6. Real-world engineering examples

Illustrative scenarios.

**Example 1: the log file nobody can see.** A legacy application writes to `/var/log/app/app.log` and cannot log to stdout. The team adds a native sidecar that tails the file, so `kubectl logs -c log-tail` and the cluster's log collector see the lines. Because the sidecar is an init container with `restartPolicy: Always`, it starts first and stops last, and a Job using the same pattern now finishes instead of hanging.

**Example 2: three seconds of errors.** Rolling a configuration change, customers see `connection refused` for a few seconds per pod. The application exits on SIGTERM immediately, while kube-proxy rules on some nodes still send it traffic. Adding `preStop: sleep 5`, graceful draining in the application, and a 30-second grace period removes the errors. The change is verified with a request loop during a rollout, exactly as in the lab.

**Example 3: an init container that hides an outage.** A pod waits in `Init:0/1` for nine minutes because the init container waits for a database host that was renamed. The team keeps the wait (start-up order is useful) but adds a timeout that fails the init container with a clear message, and the application itself retries its connection so a later database restart does not crash it.

**Example 4: the image without a shell.** A distroless production image crashes only on one node. `kubectl exec` fails (no shell). The engineer attaches an ephemeral container with `--target`, sees via `ps` and `/proc/1/root` that the process cannot read a mounted file, and finds a permissions problem on the volume.

## 7. Technical demonstration

For **Ubuntu 24.04**, kind cluster `c15-lab04`, namespace `lab04`. Outputs are typical, not captured.

### 7.1 Two containers, one network

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: twins
  namespace: lab04
spec:
  containers:
    - name: web
      image: nginx:1.30.6-alpine
    - name: probe
      image: busybox:1.37.0
      command: ["sh", "-c", "sleep 5; wget -qO- http://localhost:80 | head -n 4; sleep 3600"]
```

```bash
kubectl apply -f twins.yaml
kubectl -n lab04 logs twins -c probe
kubectl -n lab04 get pod twins
```

```text
<!DOCTYPE html>
<html>
<head>
<title>Welcome to nginx!</title>
NAME    READY   STATUS    RESTARTS   AGE
twins   2/2     Running   0          20s
```

The `probe` container reaches `web` on **localhost**, because both share the pod's network namespace. `READY 2/2` counts containers that are ready. Delete it with `kubectl delete pod twins`.

### 7.2 An init container and a native sidecar

Apply the lab's `files/orders-api.yaml`. Watch one pod start:

```bash
kubectl -n lab04 get pods -w
```

```text
orders-api-5d8f7-abcde   0/2   Init:0/2   0   2s
orders-api-5d8f7-abcde   0/2   Init:1/2   0   22s
orders-api-5d8f7-abcde   0/2   PodInitializing   0   24s
orders-api-5d8f7-abcde   1/2   Running   0   25s
orders-api-5d8f7-abcde   2/2   Running   0   27s
```

`Init:0/2` means zero of two init containers are done (the `wait-for-db` step waits for the slow database). The sidecar `log-tail` counts as an init entry but, being a sidecar, the pod proceeds once it has started. Read both:

```bash
kubectl -n lab04 logs deploy/orders-api -c wait-for-db
kubectl -n lab04 logs deploy/orders-api -c log-tail --tail=3
kubectl -n lab04 describe pod -l app.kubernetes.io/name=orders-api | sed -n '/Init Containers:/,/Containers:/p'
```

### 7.3 Debug without a shell

```bash
kubectl -n lab04 exec pausebox -- sh
kubectl -n lab04 debug pausebox --image=busybox:1.37.0 --target=pause -c debugger --profile=general -- sh -c 'ps; echo debug-done'
kubectl -n lab04 logs pausebox -c debugger
```

```text
error: Internal error occurred: ... exec: "sh": executable file not found in $PATH
PID   USER     COMMAND
    1 65535    /pause
    7 root     sh -c ps; echo debug-done
debug-done
```

The first command fails because the image has only the `pause` binary. The second adds an ephemeral container that sees the target's process as PID 1. `kubectl get pod pausebox -o jsonpath='{.spec.ephemeralContainers[*].name}'` prints `debugger`.

### 7.4 Observe termination

In one terminal run `kubectl -n lab04 get pods -w`; in another apply `files/loadloop.yaml` and delete one `orders-api` pod. You will see the old pod move to `Terminating` while a new one starts; `kubectl -n lab04 get events --sort-by=.metadata.creationTimestamp` shows `Killing` for the old pod's container. Read the app's own message:

```bash
kubectl -n lab04 logs <old-pod-name> -c orders-api    # may already be gone; run it quickly or use: kubectl logs -f before deleting
```

```text
got SIGTERM, exiting
```

Then count failures: `kubectl -n lab04 logs loadloop | grep -c FAIL` (expected `0` with the `preStop` hook).

### 7.5 A crash you can read

```bash
kubectl -n lab04 run crasher --image=busybox:1.37.0 --restart=Always -- sh -c 'echo starting; sleep 2; exit 3'
kubectl -n lab04 get pod crasher -w
kubectl -n lab04 logs crasher --previous
kubectl -n lab04 describe pod crasher | grep -A6 'Last State'
kubectl -n lab04 delete pod crasher
```

```text
crasher   0/1   CrashLoopBackOff   2 (20s ago)   50s
starting
    Last State:     Terminated
      Reason:       Error
      Exit Code:    3
```

The back-off grows (10 s, 20 s, 40 s...), the restart count rises, and the **previous** logs and the exit code carry the information.

## 8. Hands-on lab

**C15-LAB04: Pods with helpers** (tier: local-k8s, free, about 75 minutes). Full instructions: `labs/LAB04_Pods_With_Helpers/README.md`.

You run an `orders-api` stand-in whose pod template has an init container that waits for a (deliberately slow) database stand-in and a native sidecar that tails a log file, debug a container that has no shell with `kubectl debug`, and tune graceful shutdown. Success: a request loop records zero failed requests while an `orders-api` pod is deleted, and `bash check.sh` prints only `PASS` lines. The real Brewbase images are not published yet, so busybox shell scripts stand in for them.

```bash
cd labs/LAB04_Pods_With_Helpers
bash setup.sh
bash check.sh      # FAIL until your Deployment and the loop exist
```

`bash solution.sh` completes the lab; `bash cleanup.sh` removes everything.

**In-browser practice.** This lesson has no simulation; use the kind lab.

**Honest status.** Not run end to end (authored without Docker). Manifests validated offline against the Kubernetes 1.37 schemas. The zero-failure result and the shell `trap` shutdown behaviour are unverified.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `CrashLoopBackOff` and `kubectl logs` is empty | You are reading the new container; the failure was in the previous one | `kubectl logs --previous`; `describe` for exit code |
| Pod `Terminating` for 30 seconds on every delete | The process ignores SIGTERM (shell as PID 1) | `exec` the app in the entrypoint or trap TERM; test with `kubectl delete` timing |
| Requests fail for a moment on every rollout | Endpoint removal race, no preStop | `preStop` sleep, graceful drain, adequate grace period |
| Pod never leaves `Init:0/1` | Init container waits for something that never comes | `kubectl logs -c <init>`; add a timeout and a clear error |
| `Init:Error` | The init container exits non-zero | logs and `--previous` of the init container |
| Sidecar written as a regular container, Job never completes | The sidecar never exits | use a native sidecar (`initContainers` with `restartPolicy: Always`) |
| Two containers cannot start: port already in use | Containers in a pod share one port space | give each container a different port |
| `ImagePullBackOff` on a local image | The image is on your host's Docker, not inside the kind nodes | `kind load docker-image name:tag --name c15-lab04` |
| `exec` says executable not found | Distroless or `scratch` image | `kubectl debug` with an ephemeral container |
| An edit to a running pod is rejected | Most Pod fields are immutable | change the Deployment (C15-L05) or recreate the pod |
| A debug container cannot see the app's processes | `--target` missing or runtime does not support it | pass `--target=<container>`; or set `shareProcessNamespace: true` |
| Using `latest` and getting different behaviour on different nodes | Mutable tag with `Always`/cache differences | pin a version tag or digest |

## 10. Best practices

- **One main container per pod**; add helpers only when they must share the network or files and scale one-to-one.
- **Prefer native sidecars** for helpers that must start before and stop after the app (current clusters support them); keep init containers for one-off steps.
- **Make the application resilient on its own:** retry dependencies; do not rely only on init ordering.
- **Handle SIGTERM** and use `exec` in entrypoints; pair it with a short `preStop` sleep and a grace period longer than drain time.
- **Always read `--previous` logs and the exit code** before changing anything on a restarting container.
- **Prefer ephemeral debug containers** to adding debugging tools to production images; use the least-privileged `--profile` that works.
- **Pin images** by version tag or digest and set `imagePullPolicy` knowingly.
- **Never run bare pods in production**; use a controller.

## 11. Knowledge check

Answers are in `exercises/L04_answers.md`.

1. **(Multiple choice)** Which resource do all containers in one pod share by default? a) the filesystem  b) the network namespace  c) the process list  d) memory limits
2. **(Multiple choice)** A pod status reads `Init:1/3`. What does it mean? a) one of three containers is ready  b) one of three init containers has completed  c) the pod restarted once  d) one init container failed
3. **(Conceptual)** Explain the difference between an init container, a regular sidecar listed under `containers`, and a native sidecar. Name one problem native sidecars fix.
4. **(Scenario)** `kubectl get pods` shows `CrashLoopBackOff` with `RESTARTS 8`. Give the three commands you run first and what each tells you.
5. **(Interpretation)** `describe pod` shows `Last State: Terminated, Reason: OOMKilled, Exit Code: 137`. State what happened and where you look next (C15-L07 follows up).
6. **(Practical)** Write the command that attaches a busybox debug container to pod `api-1`, targeting container `app`, and the command that reads its output without an interactive terminal.
7. **(Scenario)** A deployment's pods return a few 502s every time one is deleted. Describe the race that causes it and two changes that remove it.
8. **(Conceptual)** A pod has `terminationGracePeriodSeconds: 30` and a `preStop` hook that sleeps 25 seconds, and the app needs 10 seconds to drain after SIGTERM. What happens, and how do you fix it?
9. **(Multiple choice)** With `restartPolicy: Always`, how does the kubelet space repeated restarts of a crashing container? a) fixed 10 seconds  b) exponentially, up to five minutes  c) never restarts  d) immediate restart
10. **(Practical)** Explain how you would stop `nginx:latest` behaving differently on two nodes, and why `imagePullPolicy` alone does not solve it.

## 12. Practical assignment

**Scenario.** Brewbase's `inventory-api` (stand-in) must not start before its database is reachable, must ship the log file it writes, and must stop cleanly during releases. The platform lead needs a pod spec the whole team can copy.

**Requirements.** In namespace `lab04` of your LAB04 cluster:

1. Write a Deployment `inventory-api` (2 replicas) using `busybox:1.37.0` that serves `/healthz` on port 5000, writes a heartbeat to `/var/log/app/app.log`, and traps SIGTERM.
2. Add an init container that waits for the `db` Service on port 5432 **with a 60-second timeout** that fails clearly, and a native sidecar that tails the log.
3. Set a readiness probe, a `preStop` sleep and a `terminationGracePeriodSeconds` justified by a calculation in your notes (drain time plus propagation delay plus margin).
4. Prove graceful shutdown: a request loop with zero failures while one pod is deleted, then repeat without the `preStop` and report what changes (it may still be zero; report your observation honestly).
5. Break it on purpose three ways (wrong db Service name, an init container that exits 1, a process that ignores SIGTERM), and for each write the symptom, the command that revealed the cause, and the fix.
6. Debug a no-shell container with an ephemeral container and record `ps` output.

**Acceptance criteria:** the Deployment is Ready; loop log shows zero `FAIL`; the notes contain the grace-period calculation and the three fault write-ups with command output; the `kubectl get pod -o yaml` of a running pod shows the sidecar with `restartPolicy: Always` and an ephemeral container.

Hints: `exercises/L04_hints.md`. Reference solution: `exercises/L04_solution.md`.

## 13. Lesson summary

- A pod is a group of containers scheduled together, sharing one network identity (one IP, `localhost`), volumes and a lifecycle. It is ephemeral and mostly immutable; use controllers, not bare pods.
- Init containers run to completion in order before app containers. **Native sidecars** are init containers with `restartPolicy: Always`; they start early, run alongside the app and stop last (stable since 1.33).
- Pod phase is coarse (`Pending`, `Running`, `Succeeded`, `Failed`, `Unknown`); container state is `Waiting`, `Running` or `Terminated`. Words like `CrashLoopBackOff` and `Init:0/1` are reasons or progress, not phases.
- `restartPolicy` governs restarts; back-off grows to five minutes. Read `--previous` logs and exit codes.
- Debug with `logs`, `exec`, `port-forward` and ephemeral containers (`kubectl debug --target --profile`).
- Termination is preStop, then SIGTERM, then SIGKILL after the grace period; endpoint removal races with it, so use a short `preStop` sleep and handle SIGTERM.
- Pin images by tag or digest and know your `imagePullPolicy`.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes authors), <https://kubernetes.io/docs/home/>: "Pods", "Init Containers", "Sidecar Containers" and "Pod lifecycle" under Concepts, and "Debug Running Pods" under Tasks.
- **A visual guide on troubleshooting Kubernetes deployments** (LearnKube), <https://learnkube.com/troubleshooting-deployments>: a flow for finding why pods do not start.
- Next lesson: [C15-L05](L05_Deployments_ReplicaSets_And_Rolling_Updates.md).


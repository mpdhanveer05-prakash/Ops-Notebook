---
id: C08-L13
title: "Talking to Kubernetes with client-go"
course: C08
module: C08-M6
type: hands-on
level: intermediate
duration: 180
lab_id: C08-LAB13
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

Kubernetes controllers, monitoring tools, deploy automation and admission webhooks all talk to the same API server. The official Go client library for this is client-go, and knowing how to use it opens up a large class of infrastructure tools. This lesson teaches you to load credentials, list and watch Kubernetes resources, understand the informer cache, and grant a tool only the RBAC permissions it needs.

The problem you will solve: build `podwatch`, a tool that lists pods that are not Ready or are restarting on a kind cluster running Brewbase services. It runs from a laptop with kubeconfig, and then inside the cluster with a read-only ServiceAccount. When you set a `DROP_READINESS` environment variable on the orders-api Deployment, podwatch should report it within seconds.

## 2. Prerequisites

- C08-L10 (context, cancellation and shared state) — the informer cache and watches use contexts.
- C15-L03 (Kubernetes objects, deployments, pods) — you need to know what a Pod, Deployment and ReadinessProbe are.
- A kind cluster with Brewbase service manifests (provided in the lab).

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Load kubeconfig and in-cluster configuration and create a typed clientset.
2. List, get and watch Kubernetes resources with label and field selectors.
3. Explain informers and the shared cache, and when a watch-based tool needs them.
4. Grant a tool only the RBAC permissions it needs through a ServiceAccount and a Role.

## 4. Conceptual explanation

### Three client levels in client-go

| Level | Type | Use when |
|---|---|---|
| Typed clientset | `kubernetes.Clientset` | You know the resource type at compile time (Pods, Deployments, Services) |
| Dynamic client | `dynamic.Interface` | You need to work with arbitrary or CRD resources at runtime |
| controller-runtime | `sigs.k8s.io/controller-runtime` | Writing a full controller or operator (adds reconciliation loop, caching) |

This lesson uses the typed clientset. It is the right choice for tools, scripts and reporters.

### Key terms

| Term | Definition |
|---|---|
| **kubeconfig** | YAML file (usually `~/.kube/config`) with cluster addresses, certificates and credentials |
| **in-cluster config** | Automatic credential loading when the process runs inside a Pod (uses mounted ServiceAccount token) |
| **clientset** | A struct with a typed client per API group: `clientset.CoreV1().Pods(ns)` |
| **Informer** | A client-side cache that keeps a local copy of a resource type, updated by a long-running watch |
| **ResourceVersion** | An opaque version token; lists and watches use it to resume without re-listing |
| **Label selector** | A key=value filter applied server-side: `app=orders-api` |
| **Field selector** | A filter on resource fields: `status.phase=Running` |
| **ServiceAccount** | A Kubernetes identity for a process running in a Pod |
| **Role/RoleBinding** | Namespace-scoped RBAC rules granting a ServiceAccount specific verbs on specific resources |

### Why informers beat plain watches for controllers

A plain `Watch` call works fine for a short-lived tool. For a long-running controller:
- The watch connection drops and must be re-established.
- After reconnect, you must re-list to catch changes you missed.
- Multiple goroutines wanting the same resource each need their own watch.

An **informer** handles all of this: it lists once, starts a watch, re-establishes on drop, and provides an in-memory index. The **SharedInformerFactory** ensures one informer per resource type per process regardless of how many goroutines read from it. For `podwatch` (a short-lived reporter), a plain watch is simpler. The lesson explains both.

### Least-privilege RBAC

The principle: grant only the verbs and resources the tool actually needs.

| Tool | Needs | Should NOT have |
|---|---|---|
| podwatch | `get`, `list`, `watch` on `pods` | `create`, `update`, `delete`, `patch` |
| A deployer | `get`, `update` on `deployments` | `delete`, `*` wildcard |
| Admission webhook | No cluster access (receives JSON) | Cluster admin |

## 5. Architecture and working principles

```mermaid
%% C08-D05 client-go talking to the API server (kubeconfig, clientset, watch, informer cache)
%% Used in: C08-L13. Alt text: An architecture diagram showing two paths from a Go tool
%% to the Kubernetes API server: (1) a laptop path using kubeconfig loaded with clientcmd,
%% and (2) an in-cluster path using rest.InClusterConfig reading the mounted ServiceAccount
%% token. The clientset sits above the REST client and issues typed calls. A separate
%% informer path shows the SharedInformerFactory maintaining a local cache with a list+watch
%% loop, and event handlers receiving Add/Update/Delete notifications.
flowchart TD
    subgraph Laptop["Laptop / external"]
        kc["~/.kube/config\n(clientcmd.BuildConfigFromFlags)"]
    end
    subgraph Pod["Inside a Pod"]
        sa["Mounted ServiceAccount token\n/var/run/secrets/kubernetes.io/serviceaccount/\n(rest.InClusterConfig)"]
    end
    subgraph Client["Go tool"]
        rc["rest.Config"]
        cs["kubernetes.NewForConfig\n(typed clientset)"]
        list["clientset.CoreV1().Pods(ns)\n.List(ctx, opts)"]
        watch["clientset.CoreV1().Pods(ns)\n.Watch(ctx, opts)"]
        inf["SharedInformerFactory\n(in-memory cache + event handlers)"]
    end
    apiserver["Kubernetes API server\n(kube-apiserver)"]

    kc --> rc
    sa --> rc
    rc --> cs
    cs --> list
    cs --> watch
    cs --> inf
    list -- "HTTP GET /api/v1/namespaces/ns/pods" --> apiserver
    watch -- "HTTP GET ...?watch=true (long poll)" --> apiserver
    inf -- "List then Watch loop" --> apiserver

    style apiserver fill:#2a9d8f,color:#fff
    style inf fill:#264653,color:#fff
```

*Figure 1: A Go tool loads credentials from kubeconfig (laptop) or the mounted ServiceAccount token (in-cluster), creates a rest.Config, then builds a typed clientset. Direct List and Watch calls go to the API server over HTTPS. For long-running tools, the SharedInformerFactory maintains a local cache with a list+watch loop.*

**Loading configuration:**

```go
// Try in-cluster first, fall back to kubeconfig
config, err := rest.InClusterConfig()
if err != nil {
    kubeconfig := filepath.Join(os.Getenv("HOME"), ".kube", "config")
    config, err = clientcmd.BuildConfigFromFlags("", kubeconfig)
    if err != nil {
        return fmt.Errorf("load kubeconfig: %w", err)
    }
}
clientset, err := kubernetes.NewForConfig(config)
```

## 6. Real-world engineering examples

**kubectl:** kubectl itself is a client-go consumer. When you run `kubectl get pods`, it uses the same `kubernetes.Clientset` path shown above.

**Prometheus kube-state-metrics:** kube-state-metrics uses SharedInformerFactory to watch every resource type it exports. One long-running watch per resource type serves all Prometheus scrapes, rather than a new API call per scrape.

**Brewbase podwatch:** The Brewbase orders-api has an occasional bug where its readiness probe fails during a surge. Instead of waiting for a Slack alert, the on-call engineer runs `podwatch --namespace brewbase --watch` to see failures in real time and confirm they resolve after the surge.

## 7. Technical demonstration

### List pods with a label selector

```go
pods, err := clientset.CoreV1().Pods("brewbase").List(ctx, metav1.ListOptions{
    LabelSelector: "app=orders-api",
})
if err != nil {
    return fmt.Errorf("list pods: %w", err)
}
for _, pod := range pods.Items {
    ready := isPodReady(&pod)
    fmt.Printf("%s\t%v\n", pod.Name, ready)
}
```

`isPodReady` checks the `PodReady` condition:

```go
func isPodReady(pod *corev1.Pod) bool {
    for _, c := range pod.Status.Conditions {
        if c.Type == corev1.PodReady {
            return c.Status == corev1.ConditionTrue
        }
    }
    return false
}
```

### Watch for changes

```go
watcher, err := clientset.CoreV1().Pods("brewbase").Watch(ctx, metav1.ListOptions{
    LabelSelector: "app=orders-api",
})
if err != nil {
    return fmt.Errorf("watch pods: %w", err)
}
defer watcher.Stop()

for event := range watcher.ResultChan() {
    pod, ok := event.Object.(*corev1.Pod)
    if !ok {
        continue
    }
    switch event.Type {
    case watch.Modified:
        if !isPodReady(pod) {
            fmt.Printf("NOT READY: %s\n", pod.Name)
        }
    }
}
```

### RBAC for podwatch

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: podwatch
  namespace: brewbase
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: podwatch
  namespace: brewbase
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: podwatch
  namespace: brewbase
subjects:
  - kind: ServiceAccount
    name: podwatch
    namespace: brewbase
roleRef:
  kind: Role
  name: podwatch
  apiGroup: rbac.authorization.k8s.io
```

## 8. Hands-on lab

**Lab: C08-LAB13 — A not-ready pod reporter on kind**

See `labs/LAB13_A_Not_Ready_Pod_Reporter_On_Kind/README.md`.

**Goal:** On a kind cluster running Brewbase services, build `podwatch` that lists and watches pods. Setting `DROP_READINESS=1` on orders-api should appear in podwatch output within seconds.

**Success criteria:**
- `DROP_READINESS=1` on orders-api is detected by podwatch within 10 seconds.
- When run in-cluster with the podwatch ServiceAccount, `kubectl auth can-i delete pods --as=system:serviceaccount:brewbase:podwatch` returns `no`.
- The in-cluster binary runs correctly on the kind cluster.

## 9. Common mistakes and troubleshooting

**`no configuration has been provided`**
Neither in-cluster config nor kubeconfig was found. Check `KUBECONFIG` env var or `~/.kube/config` exists.

**client-go version mismatch**
Client-go follows Kubernetes releases: `k8s.io/client-go v0.30.x` targets Kubernetes 1.30. Use the same minor version as your cluster. Check with `kubectl version`.

**Watch loop exits immediately**
The context was already cancelled when `Watch` was called, or the watcher's `ResultChan` was closed because the server sent a `BOOKMARK` or error event. Check `event.Type == watch.Error` and handle reconnect.

**Using the deprecated `Endpoints` API**
The `Endpoints` API is deprecated; use `EndpointSlices` for new tools. client-go has `clientset.DiscoveryV1().EndpointSlices(ns)`.

**RBAC errors in the pod log**
`User "system:serviceaccount:brewbase:podwatch" cannot list resource "pods"` means the Role or RoleBinding was not applied. Check with `kubectl auth can-i list pods --as=system:serviceaccount:brewbase:podwatch -n brewbase`.

## 10. Best practices

1. **Match client-go version to cluster minor.** Use `go get k8s.io/client-go@v0.N.x` where N matches the cluster minor.
2. **Use in-cluster config for in-Pod tools.** Only fall back to kubeconfig for local development.
3. **Apply label selectors server-side.** Never fetch all pods and filter client-side — it wastes memory and API bandwidth.
4. **Use informers for long-running watches.** Plain `Watch` calls drop; informers reconnect automatically.
5. **Grant least privilege.** Enumerate the exact verbs and resources. Never grant `*` wildcards.
6. **Use short-lived tokens.** `kubectl create token podwatch --duration=1h` instead of static secrets.

## 11. Knowledge check

> Answers are in `exercises/L13_answers.md`.

1. What does `rest.InClusterConfig()` load when called from inside a Pod?
   - A) The kubeconfig from the node's filesystem
   - B) The ServiceAccount token and CA cert mounted at `/var/run/secrets/kubernetes.io/serviceaccount/`
   - C) The admin kubeconfig from the control plane node
   - D) Nothing — it always returns an error inside a Pod

2. Why should a long-running watch-based tool use a SharedInformerFactory instead of a plain Watch loop?
   - A) `Watch` only works for namespaced resources
   - B) The informer handles reconnection and maintains a local cache; a plain watch does not reconnect automatically
   - C) `SharedInformerFactory` is faster because it uses UDP
   - D) Plain watches are deprecated in Kubernetes 1.24+

3. You need to filter pods by `app=orders-api` server-side. Which field of `metav1.ListOptions` do you use?
   - A) `FieldSelector`
   - B) `LabelSelector`
   - C) `TypeMeta`
   - D) `Continue`

4. `kubectl auth can-i list pods --as=system:serviceaccount:brewbase:podwatch -n brewbase` returns `no`. What does this indicate?
   - A) The ServiceAccount does not exist
   - B) The ServiceAccount exists but has no Role or RoleBinding granting `list` on `pods` in the `brewbase` namespace
   - C) The API server is unreachable
   - D) The token is expired

5. The `Endpoints` API is deprecated. Which API should new tools use?
   - A) `Services`
   - B) `EndpointSlices`
   - C) `NetworkPolicies`
   - D) `IngressRoutes`

6. What client-go version should you use with a Kubernetes 1.30 cluster?
   - A) Any version — client-go is fully backward compatible
   - B) `k8s.io/client-go v0.30.x` matching the cluster minor
   - C) Always the latest available release
   - D) The version bundled with your Go toolchain

7. A pod is in `Running` phase but its readiness probe is failing. `pod.Status.Phase` returns `Running`. How do you correctly detect that the pod is not Ready?
   - A) Check `pod.Status.Phase == "NotReady"`
   - B) Check the `PodReady` condition in `pod.Status.Conditions`
   - C) Check `pod.Status.ContainerStatuses[0].State.Waiting`
   - D) Check `pod.Spec.ReadinessProbe.FailureThreshold`

8. Your tool needs to create Kubernetes resources of an unknown CRD type at runtime. Which client type is correct?
   - A) Typed clientset (`kubernetes.Clientset`)
   - B) Dynamic client (`dynamic.Interface`)
   - C) REST client (`rest.RESTClient`)
   - D) HTTP client (`http.Client`)

## 12. Practical assignment

**Task:** Extend `podwatch` to also report Pods in a CrashLoopBackOff state (detected by checking `pod.Status.ContainerStatuses[i].State.Waiting.Reason == "CrashLoopBackOff"`). Add a `--restart-threshold` flag: only report a pod as restarting if its `RestartCount` exceeds the threshold.

**Acceptance criteria:**
- Pods in CrashLoopBackOff appear in the report with their restart count.
- `--restart-threshold 5` suppresses pods restarting fewer than 5 times.
- The RBAC Role needs no changes (no new permissions required).
- `go test -race ./...` passes with table-driven tests for the detection logic.

See `exercises/L13_hints.md` for hints and `exercises/L13_solution.md` for the reference solution.

## 13. Lesson summary

Client-go provides a typed clientset that talks to the Kubernetes API server over HTTPS using credentials from kubeconfig (laptop) or a mounted ServiceAccount token (in-cluster). List and Watch calls use label selectors server-side to filter resources efficiently. For long-running tools, the SharedInformerFactory maintains a local cache with automatic reconnection. Detecting pod readiness requires checking the `PodReady` condition, not `pod.Status.Phase`. Every tool should run with a least-privilege Role and RoleBinding, granting only the exact verbs and resources it needs.

## 14. Further learning

- **client-go examples** (github.com/kubernetes/client-go/tree/main/examples) — official worked examples.
- **Programming Kubernetes** (O'Reilly, Hausenblas & Schimanski) — deep dive into the informer architecture.
- **C15 Kubernetes** — objects, deployments, RBAC fundamentals.
- **RBAC good practices** (Kubernetes docs) — principle of least privilege in Kubernetes.

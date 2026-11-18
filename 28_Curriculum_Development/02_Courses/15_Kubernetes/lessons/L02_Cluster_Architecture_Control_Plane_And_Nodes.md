---
id: C15-L02
course: C15
module: C15-M1
title: Cluster architecture - control plane and nodes
level: intermediate
type: mixed
estimated_minutes: 135
prerequisites: [C15-L01, C12-L03]
environment: local-k8s
cost: "Free. Docker Engine, kind and kubectl on a laptop or VM; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "kind v0.33.0", "kubectl v1.37.0", "crictl and etcdctl (inside the nodes)"]
diagrams: [C15-D02, C15-D03]
labs: [C15-LAB02]
deprecations: [DEP-02, DEP-06, DEP-47, DEP-50]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Cluster architecture - control plane and nodes

## 1. Lesson introduction

At 02:10 an engineer scales `orders-api` from three to ten replicas before a promotion. Seven new pods appear and every one of them says `Pending`. Nothing is crashing, no error is printed, and `kubectl describe pod` shows an empty Events section. A colleague on the same cluster has the opposite problem: her pods are assigned to nodes, but stay `ContainerCreating` for ten minutes. Both people say "Kubernetes is broken". In fact two completely different components are at fault, and the two symptoms are different clues. The first is a pod that nobody has tried to place; the second is a pod that was placed and that the node cannot start.

To read clues like these you need a map of the machine: which component does what, what each one watches, what each one writes, and which object carries the baton to the next. This lesson gives you that map. You will meet every component of the control plane and of a node, follow one `kubectl apply` through all of them, look at the real processes inside a kind control-plane node, read data directly out of etcd, and switch the scheduler off on purpose to see exactly what stops working.

**The problem this lesson solves:** without a model of how a request travels through the control plane and node components, a symptom such as "pods stay Pending" gives no direction, and troubleshooting turns into restarting things at random.

## 2. Prerequisites

- [C15-L01](L01_From_Containers_To_Orchestration.md): desired state, reconciliation, and a running kind cluster.
- [C12-L03](../../12_Docker/lessons/L03_Docker_Architecture_Containerd_Runc_And_The_OCI_Standards.md): containerd, runc and the OCI standards. A node's container runtime is the same containerd you met there.
- Basic Linux process and systemd knowledge (C02).

**Self-check:**

1. Which component receives every request made with `kubectl`? (The API server.)
2. What is the difference between desired state and observed state? (What the object's `spec` asks for versus what exists now.)
3. What does containerd do that `runc` does not? (containerd manages images, snapshots and container lifecycle and calls runc to create the container process; runc only creates and runs it.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the responsibilities of kube-apiserver, etcd, kube-scheduler, kube-controller-manager, cloud-controller-manager, kubelet, the container runtime and kube-proxy.
2. Trace what happens between `kubectl apply` and a running container, naming each component and API object involved.
3. Inspect static pod manifests, the CRI runtime with `crictl`, and etcd keys on a kind control-plane node.
4. Predict which component is failing from a symptom such as "pods stay Pending" versus "pods are scheduled but never start".

## 4. Conceptual explanation

### 4.1 kube-apiserver: the only front door

Every interaction with the cluster is an HTTPS request to the **API server** (`kube-apiserver`): your `kubectl`, the scheduler, the kubelets, controllers and your CI. It is a stateless web server in front of etcd, and it is the *only* component that reads or writes etcd. A write request passes through a fixed pipeline:

1. **Authentication**: who is calling? (client certificate, bearer token, OIDC identity). C15-L20 covers this.
2. **Authorization**: may this identity do this verb on this resource? (RBAC.)
3. **Mutating admission**: plug-ins and webhooks that may *change* the object, for example adding default values or injecting a sidecar.
4. **Schema validation**: is the object well formed for its API version?
5. **Validating admission**: policies that may *reject* the object (Pod Security Admission, quotas, validating policies).
6. **Persistence**: the object is written to etcd and the caller gets the answer.

Reads and **watches** go through the same front door. A watch is a long-running request that streams changes to a resource ("tell me whenever a Pod changes"). Watches are how every other component learns that there is work to do. Because the API server is stateless, you can run several copies behind a load balancer for availability.

The API server also serves the **API discovery documents** (what resource types exist) and runs the **aggregation layer** that lets extensions add APIs. You will use both when you meet CRDs in C15-L32.

### 4.2 etcd: the only stateful component

**etcd** is a distributed, consistent key-value store. Every Kubernetes object (Pods, Deployments, Secrets, ConfigMaps, RBAC rules, the lot) lives in it as a value under a key such as `/registry/deployments/default/web`. If etcd is lost and there is no backup, the cluster forgets everything it was asked to run, even though containers may still be running on nodes. If etcd is slow, the whole cluster is slow, because every write waits for it.

etcd replicates data between members using the **Raft** consensus algorithm. Raft elects a leader; a write is committed only when a **majority** (a quorum) of members have stored it. The quorum of an `n`-member cluster is `floor(n/2) + 1`.

| Members | Quorum | Failures tolerated |
|---|---|---|
| 1 | 1 | 0 |
| 2 | 2 | 0 |
| 3 | 2 | 1 |
| 4 | 3 | 1 |
| 5 | 3 | 2 |

Two consequences. First, run an **odd** number of members: 4 tolerates no more failures than 3 but needs more machines. Second, a majority must stay reachable: a 3-member cluster that loses two members stops accepting writes (it fails safe instead of risking two different histories). kind clusters use a single member. Production clusters usually use three or five (C15-L33 and C15-L35 build and recover one).

The hard rule for engineers: **only the API server talks to etcd**. You may read it for learning, as in this lesson's lab. Never write to it by hand, because that bypasses validation and admission and can corrupt the cluster.

### 4.3 kube-scheduler: choosing a node

The **scheduler** watches for Pods that have no node assigned (`spec.nodeName` is empty). For each one it does two steps:

- **Filter:** drop nodes that cannot run the pod: not enough free CPU or memory for the pod's requests, a taint the pod does not tolerate, a node selector or affinity rule that does not match, a port conflict.
- **Score:** rank the remaining nodes with scoring plug-ins (for example, prefer spreading replicas, prefer nodes that already have the image) and choose the best.

It then writes a **binding**: it sets the node name on the Pod through the API server. That is all it does. It does not start containers; it does not even contact the node. C15-L23 covers the rules in depth. If no node passes the filters, the pod stays `Pending` and the scheduler records a `FailedScheduling` event that says which filters failed. If the scheduler is not running, pods stay `Pending` and there is **no** such event, because nobody is trying.

### 4.4 kube-controller-manager and cloud-controller-manager

The **controller manager** is one binary that runs dozens of controllers, each a reconciliation loop (C15-L01) for one kind of object:

| Controller | Watches | Does |
|---|---|---|
| Deployment | Deployments | creates and scales ReplicaSets for rollouts |
| ReplicaSet | ReplicaSets, Pods | creates or deletes Pods to match `replicas` |
| Node | Nodes and their heartbeats | marks silent nodes `NotReady`, taints them, evicts pods |
| Job, CronJob, StatefulSet, DaemonSet | their objects | run batch and stateful workloads |
| EndpointSlice | Services, Pods | records which Pods back each Service (C15-L09) |
| ServiceAccount, Namespace, garbage collection | various | keep tokens, namespace deletion and orphan cleanup working |

The **cloud-controller-manager** runs the controllers that depend on a cloud provider: creating routes, deleting a Node object when its VM disappears, and creating a cloud load balancer when you make a `LoadBalancer` Service. Older Kubernetes versions compiled this logic into the core binaries as **in-tree cloud providers**; these were removed (DEP-47, v1.31) in favour of external cloud-controller-managers and CSI storage drivers. So on EKS, AKS or GKE the provider runs this component for you, and a local kind cluster has none (that is why `LoadBalancer` Services stay `<pending>` until you add `cloud-provider-kind`, C15-L09).

### 4.5 The kubelet and the container runtime

The **kubelet** is the agent on every node. It watches the API server for Pods whose `spec.nodeName` is its own node, and makes reality match: it asks the runtime to create the Pod's sandbox and containers, runs the probes (C15-L07), mounts volumes, restarts failed containers, and reports Pod and Node status back. It also sends a regular **heartbeat** (a small Lease object, plus status updates); the node controller reads those, and when they stop, the node is declared `NotReady`.

The kubelet does not start containers itself. It uses the **Container Runtime Interface (CRI)**, a gRPC API, to talk to a runtime. The mainstream runtimes are **containerd** and **CRI-O**, which both call an OCI runtime such as runc. **dockershim**, the adapter that let the kubelet drive Docker Engine, was removed in Kubernetes v1.24 (DEP-02); images built by Docker are unaffected, since images follow the OCI standard. Also current: **containerd 1.x** was supported up to Kubernetes v1.35 and **containerd 2.x** is expected from v1.36 on (DEP-50), so check the runtime version when you build or upgrade nodes.

Two node requirements to know now:

- **cgroup v2.** Resource limits (CPU, memory) are enforced through Linux control groups. cgroup v1 entered maintenance mode in v1.31, and from v1.35 the kubelet refuses to start on a cgroup v1 node by default, with removal planned for a later release (DEP-06). Modern distributions (Ubuntu 24.04, Rocky 9) default to v2. Check with `stat -fc %T /sys/fs/cgroup`, which prints `cgroup2fs` on v2.
- **The systemd cgroup driver.** The kubelet and the runtime must use the *same* driver to create cgroups. On systemd-based systems that is `systemd`; a mismatch causes unstable pods. kubeadm and kind configure this for you; when you build nodes by hand (C15-L33) you must set it.

### 4.6 kube-proxy and the CNI plugin

Two more things run on every node and are covered in module 3. **kube-proxy** watches Services and EndpointSlices and programs the node's packet-filter rules (iptables or nftables) so that a Service's virtual address reaches a real Pod. The **CNI plugin** (Container Network Interface) gives each Pod an address and connects it to the network. In kind the default plugin is `kindnet`. For this lesson, remember that without a working CNI plugin a node stays `NotReady` and Pods stay in `ContainerCreating`.

### 4.7 Static pods and mirror pods

Who starts the API server if Kubernetes starts everything else? The answer is the **static pod**: a Pod defined by a YAML file in a directory on the node (`/etc/kubernetes/manifests` on kubeadm clusters). The kubelet watches that directory and runs whatever it finds, with no API server involved. kubeadm writes `etcd.yaml`, `kube-apiserver.yaml`, `kube-controller-manager.yaml` and `kube-scheduler.yaml` there. The kubelet then creates a read-only **mirror pod** for each in the API so that you can see them with `kubectl get pods -n kube-system`; the mirror's name ends with the node name, for example `kube-scheduler-c15-lab02-control-plane`. You cannot change a static pod by editing the mirror. You edit the file on the node, or move it away to stop the pod, which is exactly what the lab does.

### 4.8 Watches, informers and eventual consistency

Components do not poll. Each uses a client library that performs one **list** (get everything of a kind and a version number called `resourceVersion`) and then a **watch** from that version, keeping a local cache (an **informer**). Controllers read their cache, queue the names of objects that changed, and process the queue one at a time. This keeps load on the API server low and explains two behaviours.

- **Eventual consistency.** After you `kubectl apply`, the object is in etcd immediately, but the Deployment controller learns about it a moment later, the ReplicaSet controller a moment after that, and so on. Reading state right after a write may show the old picture. Tools that need certainty wait on a condition (`kubectl wait`, `kubectl rollout status`).
- **Resilience.** If a controller restarts, it lists again, rebuilds its cache and continues. Nothing is lost, which is the level-triggered design of C15-L01 in practice.

## 5. Architecture and working principles

### 5.1 The cluster in one picture

```mermaid
%% C15-D02 Kubernetes cluster architecture
%% Used in: C15-L02. Alt text: A flowchart of a Kubernetes cluster. kubectl and every other component talk only to the API server on the control plane, which stores state in etcd. The scheduler and controller manager watch the API server. Each worker node runs a kubelet, a container runtime and kube-proxy, and the kubelet watches the API server for pods assigned to its node.
flowchart LR
    subgraph User["Client"]
        K["kubectl / CI / GitOps tool"]
    end
    subgraph CP["Control-plane node"]
        API["kube-apiserver<br/>authN, authZ, admission, validation"]
        ETCD[("etcd<br/>all cluster state")]
        SCH["kube-scheduler"]
        CM["kube-controller-manager"]
        CCM["cloud-controller-manager<br/>(cloud clusters only)"]
    end
    subgraph W1["Worker node 1"]
        KL1["kubelet"]
        RT1["container runtime<br/>containerd or CRI-O"]
        KP1["kube-proxy"]
        P1(["Pods"])
    end
    subgraph W2["Worker node 2"]
        KL2["kubelet"]
        RT2["container runtime"]
        KP2["kube-proxy"]
        P2(["Pods"])
    end
    K --> API
    API <--> ETCD
    SCH -- "watch and bind" --> API
    CM -- "watch and update" --> API
    CCM -- "nodes, load balancers" --> API
    KL1 -- "watch my pods, report status" --> API
    KL2 -- "watch my pods, report status" --> API
    KL1 -- "CRI" --> RT1 --> P1
    KL2 -- "CRI" --> RT2 --> P2
    KP1 -- "watch Services and EndpointSlices" --> API
    KP2 -- "watch Services and EndpointSlices" --> API
```

*Figure C15-D02. Components of a Kubernetes cluster. Every arrow to the API server is a request or a watch; nothing else connects components to each other.*

1. Clients (kubectl, CI, GitOps tools) send requests to the API server.
2. The API server is the only component that reads and writes etcd.
3. The scheduler, controller manager and cloud-controller-manager watch the API server and write results back through it.
4. Each node's kubelet watches for pods assigned to its node and drives the container runtime over the CRI.
5. kube-proxy on each node watches Services and EndpointSlices to program networking rules.

*Alt text: a flowchart showing kubectl, scheduler, controllers, kubelets and kube-proxy all connected only to the API server, with etcd attached to the API server and container runtimes attached to kubelets.*

The "hub and spoke" shape is the most useful thing to remember. When a component misbehaves you ask: *what does it watch, and what does it write?* A faulty scheduler leaves unbound pods; a faulty kubelet leaves bound pods that never start; a faulty API server makes everything fail at once, including `kubectl`.

### 5.2 One object's journey from `kubectl apply` to a running container

```mermaid
%% C15-D03 From kubectl apply to a running container
%% Used in: C15-L02. Alt text: A sequence diagram. kubectl sends a Deployment to the API server, which stores it in etcd. The Deployment controller creates a ReplicaSet, the ReplicaSet controller creates Pods, the scheduler binds each Pod to a node, and the kubelet on that node asks containerd to start the containers and reports the status back through the API server.
sequenceDiagram
    autonumber
    participant K as kubectl
    participant A as kube-apiserver
    participant E as etcd
    participant D as Deployment controller
    participant R as ReplicaSet controller
    participant S as kube-scheduler
    participant L as kubelet (worker)
    participant C as containerd
    K->>A: POST/PATCH Deployment web (replicas 2)
    Note over A: authenticate, authorise, admission, validate
    A->>E: write /registry/deployments/default/web
    A-->>K: 201 Created or 200 OK
    A-->>D: watch event: Deployment changed
    D->>A: create ReplicaSet web-hash (replicas 2)
    A->>E: store ReplicaSet
    A-->>R: watch event: new ReplicaSet
    R->>A: create Pod web-hash-xxxxx (no nodeName)
    A->>E: store Pod (phase Pending)
    A-->>S: watch event: Pod without node
    Note over S: filter nodes, score nodes, pick one
    S->>A: bind Pod to node worker1 (sets spec.nodeName)
    A->>E: update Pod
    A-->>L: watch event: Pod assigned to my node
    L->>C: CRI: create sandbox, pull image, create and start containers
    C-->>L: containers running
    L->>A: update Pod status (Running, Ready)
    A->>E: store status
```

*Figure C15-D03. The chain of objects and components between `kubectl apply` and a running container.*

1. `kubectl` sends the Deployment to the API server.
2. The API server runs the pipeline and writes the object to etcd; `kubectl` gets its answer here, long before any container exists.
3. The Deployment controller is notified and creates a ReplicaSet object.
4. The ReplicaSet controller is notified and creates Pod objects that have no node yet (phase `Pending`).
5. The scheduler is notified of unbound pods, chooses a node and writes the binding.
6. The kubelet on the chosen node is notified, pulls the image and starts the containers through containerd.
7. The kubelet writes the Pod's status back; `Ready` pods can then receive Service traffic.

*Alt text: a sequence diagram in which each component reacts to a watch event from the API server and writes the next object back, ending with the kubelet reporting a running pod.*

Notice that **no component calls another directly**. Every arrow goes via the API server. The "baton" between steps is an object: Deployment, ReplicaSet, Pod without `nodeName`, Pod with `nodeName`, Pod status.

### 5.3 From symptom to component

| Symptom | Pod state | Where the baton stopped | First checks |
|---|---|---|---|
| Pods exist but have no node and **no events** | `Pending`, `NODE <none>` | scheduler not running or not watching | `kubectl -n kube-system get pods`, scheduler logs |
| Pods `Pending` with `FailedScheduling` events | `Pending` | scheduler ran, no node fits | `kubectl describe pod` shows which filter failed (resources, taints, affinity) |
| Deployment exists but no ReplicaSet or no pods | no pods | controller manager down, or quota/admission refusing | `kubectl get rs`, `kubectl describe deploy`, controller-manager logs |
| Pods have a node but stay `ContainerCreating` | `ContainerCreating` | kubelet or runtime: image pull, CNI, volume mount | `kubectl describe pod` events; on the node `crictl ps`, `journalctl -u kubelet` |
| `kubectl` times out or `connection refused` | n/a | API server or its endpoint | `kubectl get --raw /readyz`, the load balancer, API server container |
| Everything slow, then errors like "etcdserver: request timed out" | n/a | etcd (slow disk, lost quorum) | etcd logs and disk latency |
| Node `NotReady` | pods unknown or evicted | kubelet stopped, runtime down, or network | `kubectl describe node` conditions; `systemctl status kubelet` |

## 6. Real-world engineering examples

Illustrative scenarios, not accounts of any named organisation.

**Example 1: pods Pending without events.** After a control-plane maintenance window an engineer notices new pods never leave `Pending`. `kubectl describe pod` has no events. Because the architecture says the scheduler produces a `FailedScheduling` event whenever it considers a pod, silence points to the scheduler itself. `kubectl -n kube-system get pods` shows `kube-scheduler-...` in `CrashLoopBackOff`: a manifest edit left a typo in a flag. Fixing the static pod file on the node restores scheduling and the Pending pods are bound within seconds. Existing workloads were never affected.

**Example 2: a cluster that is "up" but cannot change.** One of three etcd members is lost with its disk. The cluster still works (quorum is 2 of 3), so nobody notices until a second member's disk fills a week later. Now writes fail: Deployments cannot be created, controllers cannot update status, and kubelets cannot report. Existing containers keep serving traffic, because they do not need the control plane to run. The post-mortem moves etcd health and free disk onto the monitoring dashboard and schedules a restore drill (C15-L35).

**Example 3: ContainerCreating and the cgroup driver.** A team builds nodes from a golden image and some pods flap between `Running` and `ContainerCreating` with the kubelet reporting cgroup errors. The kubelet was set to the `cgroupfs` driver while containerd used `systemd`. Aligning both to `systemd` fixes it. The lesson: node-level configuration matters, and the fault appears in pod symptoms.

## 7. Technical demonstration

All commands are for **Ubuntu 24.04 with Docker Engine**, against the lab's kind cluster `c15-lab02` (one control-plane node and one worker). Outputs are typical, not captured.

### 7.1 Discover the architecture from the API

```bash
kubectl get nodes
kubectl -n kube-system get pods -o wide
```

```text
NAME                                            READY   STATUS    RESTARTS   NODE
coredns-xxxxxxxxxx-aaaaa                        1/1     Running   0          c15-lab02-control-plane
etcd-c15-lab02-control-plane                    1/1     Running   0          c15-lab02-control-plane
kindnet-xxxxx                                   1/1     Running   0          c15-lab02-worker
kube-apiserver-c15-lab02-control-plane          1/1     Running   0          c15-lab02-control-plane
kube-controller-manager-c15-lab02-control-plane 1/1     Running   0          c15-lab02-control-plane
kube-proxy-xxxxx                                1/1     Running   0          c15-lab02-worker
kube-scheduler-c15-lab02-control-plane          1/1     Running   0          c15-lab02-control-plane
```

Spot the pieces: four control-plane static pods (their names end with the node name: these are mirror pods), `coredns` (cluster DNS, C15-L09), `kube-proxy` and `kindnet` (a DaemonSet, one pod per node). The kubelet and the container runtime do not appear because they are not pods: they are system services on the node.

### 7.2 Look inside the control-plane node

A kind node is a Docker container, so you can enter it:

```bash
docker exec -it c15-lab02-control-plane bash
ls /etc/kubernetes/manifests
systemctl status kubelet --no-pager | head -5
crictl ps
```

```text
etcd.yaml  kube-apiserver.yaml  kube-controller-manager.yaml  kube-scheduler.yaml
```

`crictl ps` lists the **containers** that containerd runs, with the same four control-plane containers and any pods on this node. `crictl` speaks the CRI directly; it knows nothing about Deployments or namespaces, only runtime pods and containers. That is the right tool when the API server is down. Useful forms: `crictl ps -a` (including exited containers), `crictl logs <id>`, `crictl pods`, `crictl inspect <id>`.

Open `kube-scheduler.yaml` to see an ordinary Pod manifest with `hostNetwork: true`, a `command` list of flags and a `--kubeconfig` file that holds the scheduler's credentials. The control plane is made of containers that look just like yours.

### 7.3 Read the object from etcd

```bash
kubectl -n kube-system exec etcd-c15-lab02-control-plane -- etcdctl \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  get /registry --prefix --keys-only | head -n 20
```

You see keys such as `/registry/deployments/default/web`, `/registry/pods/default/web-...`, `/registry/namespaces/default` and `/registry/secrets/kube-system/...`. The three flags with certificates exist because etcd authenticates its clients with mutual TLS; the paths are inside the etcd container. The values are stored as protobuf (binary), so `get` without `--keys-only` prints unreadable bytes. That is by design: use the API, not etcd, to read objects. This also shows why **Secrets are only base64-encoded by the API but stored in etcd in plain form unless encryption at rest is configured** (C15-L06, C15-L22).

### 7.4 Switch the scheduler off

```bash
docker exec c15-lab02-control-plane mv /etc/kubernetes/manifests/kube-scheduler.yaml /etc/kubernetes/kube-scheduler.yaml.off
kubectl -n kube-system get pods -l component=kube-scheduler        # gone within a few seconds
kubectl scale deployment web --replicas=4
kubectl get pods -o wide
```

```text
NAME                  READY   STATUS    RESTARTS   AGE   NODE
web-6c5d9b7f4d-aaaaa  1/1     Running   0          5m    c15-lab02-worker
web-6c5d9b7f4d-bbbbb  1/1     Running   0          5m    c15-lab02-worker
web-6c5d9b7f4d-ccccc  0/1     Pending   0          8s    <none>
web-6c5d9b7f4d-ddddd  0/1     Pending   0          8s    <none>
```

`kubectl describe pod web-6c5d9b7f4d-ccccc` shows `Events: <none>`. The Deployment and ReplicaSet controllers did their jobs (the Pod objects exist); the step "bind to a node" never happened. Restore the file and the pods are bound within seconds:

```bash
docker exec c15-lab02-control-plane mv /etc/kubernetes/kube-scheduler.yaml.off /etc/kubernetes/manifests/kube-scheduler.yaml
```

Because Pods that already run do not need the scheduler, the first two replicas never stopped. A component outage in the control plane degrades the *ability to change*, not the running workload; this is why control-plane failures can be quiet.

### 7.5 Trace it with verbose output and events

```bash
kubectl apply -f web.yaml -v=6 2>&1 | head
kubectl get events --sort-by=.metadata.creationTimestamp
```

`-v=6` prints the HTTP requests kubectl makes (verbs and URLs), so you see `PATCH .../apis/apps/v1/namespaces/default/deployments/web`. The event list for a healthy start reads `Scheduled` (from the scheduler), `Pulled`, `Created`, `Started` (from the kubelet). Each event names the component that produced it in its `source`, which gives you the trace you will write in the lab.

## 8. Hands-on lab

**C15-LAB02: Look inside the control plane** (tier: local-k8s, free, about 60 minutes). Full instructions: `labs/LAB02_Look_Inside_The_Control_Plane/README.md`.

You exec into a kind control-plane node, list the static pod manifests, use `crictl` to find the API server container, read the key of a Deployment from etcd, stop the scheduler by moving its manifest and observe that new pods stay `Pending` until it returns. Success: a trace table (`trace.md`) maps each step of a pod's creation to a component, and `bash check.sh` prints only `PASS` lines.

```bash
cd labs/LAB02_Look_Inside_The_Control_Plane
bash setup.sh      # two-node kind cluster and a Deployment called web
bash check.sh      # FAIL until the trace and the evidence file exist
```

`bash solution.sh` does the whole lab; `bash cleanup.sh` removes it.

**In-browser practice.** A SIM-K8S simulation is planned for this lesson: follow an object from `kubectl` through the API server, etcd, scheduler and kubelet, and stop components to see the effect, without installing anything. Until it exists, use the kind lab.

**Honest status.** Not run end to end (authored without Docker). The `etcdctl` invocation and the timing of static pod removal are expected behaviour, not observed output.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| "Pods Pending, no events" read as "the cluster is full" | A full cluster produces `FailedScheduling` events; no events means no scheduler activity | Check the scheduler pod and its logs |
| Editing a mirror pod with `kubectl edit` and nothing changes | Mirror pods are read-only copies | Edit `/etc/kubernetes/manifests/<name>.yaml` on the node |
| `etcdctl` returns `context deadline exceeded` | Missing or wrong TLS flags, or you are talking to the wrong endpoint | Copy the endpoint and certificate paths from `/etc/kubernetes/manifests/etcd.yaml` |
| Writing keys in etcd to "fix" an object | Bypasses validation, admission and watch semantics | Never; use `kubectl` or the API |
| Even-sized etcd cluster (2 or 4 members) | No extra failure tolerance, more machines to keep healthy | Use 3 or 5 |
| Kubelet fails with cgroup errors | cgroup v1 host (v1.35 and later refuse by default), or driver mismatch with the runtime | Use a cgroup v2 distribution; set `systemd` driver in kubelet and containerd |
| `crictl` shows no containers on a worker | Wrong runtime socket, or you ran it on the host instead of inside the kind node | In kind run `docker exec <node> crictl ps`; elsewhere set `runtime-endpoint` in `/etc/crictl.yaml` |
| Old guides tell you to install Docker on nodes | They predate the dockershim removal (v1.24) | Use containerd or CRI-O |
| Controller-manager or scheduler logs seem silent | They log at low verbosity by default | `kubectl -n kube-system logs <pod>`; raise `--v` only temporarily |

**What changed.** Dockershim was removed in v1.24 (DEP-02); in-tree cloud providers were removed in v1.31 (DEP-47); containerd 1.x support ends with v1.35 so nodes need containerd 2.x from v1.36 (DEP-50); and cgroup v1 is being phased out (DEP-06). If an older tutorial tells you to install Docker on nodes or to edit cloud provider flags on the API server, that tutorial is out of date.

## 10. Best practices

- **Reason in chains.** For any symptom, ask which object should exist next in the chain (Deployment, ReplicaSet, Pod, binding, container) and which component produces it.
- **Treat etcd as precious.** Odd member count, fast local SSDs, monitored free space, regular encrypted backups and a tested restore (C15-L35).
- **Keep control-plane components minimal in access.** Only administrators should log in to control-plane nodes; use RBAC for everyone else.
- **Use `crictl` and `journalctl -u kubelet` when the API is unreachable**, since `kubectl` cannot help then.
- **Align node versions with the support matrix:** a cgroup v2 operating system, containerd 2.x for current Kubernetes, the `systemd` cgroup driver.
- **Never edit etcd directly**; never expose its client port outside the control plane.
- **Know your managed boundary.** On EKS, AKS and GKE you cannot see or restart the control plane; you must still understand it to read their behaviour.

## 11. Knowledge check

Answers are in `exercises/L02_answers.md`.

1. **(Multiple choice)** Which component is the only one that reads from and writes to etcd? a) kube-scheduler  b) kube-controller-manager  c) kube-apiserver  d) kubelet
2. **(Multiple choice)** New pods stay `Pending`, `NODE <none>`, with no events at all. The most likely failing component is: a) kubelet  b) kube-scheduler  c) kube-proxy  d) containerd
3. **(Conceptual)** Explain why a three-member etcd cluster survives one failure but not two, and why a four-member cluster is not better than three.
4. **(Scenario)** Pods are assigned to a worker (the NODE column is filled) but remain `ContainerCreating` for minutes. Name the two components you check first and three concrete causes.
5. **(Practical)** Write the commands that (a) list the static pod manifests on a kind control-plane node named `kc-control-plane`, (b) show the running API server container through the CRI, and (c) check whether the node uses cgroup v2.
6. **(Conceptual)** What is a mirror pod, and why does `kubectl delete pod kube-scheduler-kc-control-plane` not stop the scheduler for good?
7. **(Scenario)** You scale a Deployment and `kubectl get rs` shows the ReplicaSet with `DESIRED 5, CURRENT 5`, but `kubectl get pods` shows only 2 pods. Which controller created the ReplicaSet, which one should have created the Pods, and what two things might prevent it?
8. **(Interpretation)** `kubectl describe node worker2` shows `Ready False` with the message `container runtime network not ready: cni plugin not initialized`. Which node component is affected and what is its effect on pods?
9. **(Conceptual)** Why can existing pods keep serving traffic while the whole control plane is down, and which operations stop working?
10. **(Practical)** Draw (in text) the chain of objects and components for `kubectl apply -f web.yaml` creating two pods, with at least eight steps, as you would in `trace.md`.

## 12. Practical assignment

**Scenario.** You are on call for a cluster you did not build. The platform team wants an "architecture and failure map" so that the next on-call engineer can go from symptom to component in under five minutes.

**Requirements.** Using the kind cluster from LAB02 (or one you create):

1. Produce `trace.md`: a table of at least ten steps from `kubectl apply` to a ready pod, giving component, object or file, and the command that proves the step.
2. Produce `failure-map.md` with at least six rows (symptom, pod state, component, first command, expected evidence). Each row must be demonstrated on your cluster by a controlled fault: stop the scheduler (static pod moved), stop the controller manager, break the kubelet on the worker (`docker exec c15-lab02-worker systemctl stop kubelet`), and for three more rows use a different fault of your choosing (for example an unpullable image, a taint, or an oversized resource request).
3. For each controlled fault, paste the `kubectl` output that proves the symptom and the command that restores service, and state what kept working during the fault.
4. Add a short section "etcd" that shows one key read from etcd, explains the quorum rule for three and five members and states what you would back up.

**Acceptance criteria:** every row of the failure map has pasted evidence; the restore command for each fault works; `bash check.sh` of LAB02 still passes at the end; the document names all eight components of the objective list.

Hints: `exercises/L02_hints.md`. Reference solution: `exercises/L02_solution.md`.

## 13. Lesson summary

- The API server is the hub: it authenticates, authorises, runs admission, validates and persists objects in etcd, and it serves watches. Every other component only talks to it.
- etcd is the only stateful component; it needs a majority (quorum) of an odd number of members, regular backups and fast disks.
- The scheduler binds unplaced pods to nodes (filter, then score); the controller manager runs reconciliation loops for many objects; the cloud-controller-manager handles cloud-specific work (in-tree providers were removed in v1.31).
- The kubelet makes a node match its assigned pods through the CRI (containerd or CRI-O; dockershim is gone since v1.24). Nodes need cgroup v2 and the `systemd` cgroup driver.
- kube-proxy and the CNI plugin provide node networking; static pods let the control plane start itself, and mirror pods make them visible.
- Components learn of work by watches and caches, so the system is eventually consistent and resilient to restarts.
- Symptoms map to components: unbound pods without events point at the scheduler; bound pods that never start point at the kubelet, runtime, CNI or volumes.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes authors), <https://kubernetes.io/docs/home/>: "Cluster Architecture" covers each component and the API server request flow.
- **kind (Kubernetes IN Docker)** (Kubernetes SIGs), <https://kind.sigs.k8s.io/>: how kind nodes are built and how to inspect them.
- Next lesson: [C15-L03](L03_Working_With_The_API_Objects_Manifests_And_Kubectl.md).


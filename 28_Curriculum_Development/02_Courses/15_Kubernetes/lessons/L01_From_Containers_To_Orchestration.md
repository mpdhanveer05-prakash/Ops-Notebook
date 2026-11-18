---
id: C15-L01
course: C15
module: C15-M1
title: From containers to orchestration
level: intermediate
type: mixed
estimated_minutes: 105
prerequisites: [C12-L20]
environment: local-k8s
cost: "Free. Docker Engine, kind and kubectl on a laptop or VM; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "kind v0.33.0", "kubectl v1.37.0"]
diagrams: [C15-D01]
labs: [C15-LAB01]
deprecations: [DEP-71, DEP-44]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# From containers to orchestration

## 1. Lesson introduction

It is Black Friday week and Brewbase, the coffee-ordering system you containerised in C12, has outgrown its single server. Marketing expects ten times the usual orders. You have the images and a working `compose.yaml`, so the obvious plan is to rent four servers, copy the Compose file to each and put a load balancer in front. By Tuesday afternoon the questions start. Which server should run the next `orders-api` copy, given that server 3 is nearly out of memory? One server's disk fills up and its containers die: who notices, and who starts them again somewhere else? You release version 2: how do you replace twenty containers on four hosts without dropping orders? How does `web` on server 1 find `orders-api` on server 4, when its address changes every time a container restarts?

None of these questions can be answered by Docker or Compose, because both manage containers on **one machine**. The questions are about **many machines** and about **continuously keeping things true**. Kubernetes is the software that answers them. You describe the state you want ("three copies of `orders-api`, version 2, each with 256 MiB of memory") and Kubernetes keeps making the real world match that description, on whichever machines it has.

This lesson explains the problems that appear when containers run on many hosts, introduces the one idea on which everything in Kubernetes rests (declared desired state and reconciliation), shows a cluster in one picture, and gets you a real multi-node cluster on your laptop. You will deploy, scale and deliberately break a workload and watch it heal. It also places Kubernetes in its ecosystem (distributions, release cadence, the CNCF landscape) so that you can read vendor pages and job postings with a critical eye.

**The problem this lesson solves:** running containers across several machines by hand (placement, recovery, updates, discovery) does not scale beyond a handful of containers, and you need a mental model of the system that replaces that manual work.

## 2. Prerequisites

- [C12-L20](../../12_Docker/lessons/): where single-host Compose stops being enough. If you skipped it, the first half of section 4 here repeats the argument.
- A working Docker Engine on Linux (C12), and comfort with a terminal (C02).
- You do not need any Kubernetes knowledge. Every term is defined before it is used.

**Self-check:**

1. What does `docker run -d --restart unless-stopped nginx` do when the Docker daemon restarts? (It starts the container again; the restart policy lives in the daemon on that one host.)
2. Two containers on the same Compose network call each other by service name. What provides the name resolution? (Docker's embedded DNS on that network, which exists only on that host.)
3. What does an image tag like `orders-api:2.1.0` identify, and what is the risk of the tag `latest`? (A mutable name for an image; `latest` may point at different content over time.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the scheduling, self-healing, discovery and rollout problems that appear when containers run on many hosts by hand.
2. Contrast imperative commands with declarative desired state and describe a reconciliation loop.
3. Create a multi-node kind cluster from a configuration file and deploy and scale a first workload.
4. Compare Kubernetes distributions (upstream, k3s, RKE2, OpenShift, managed services) and describe the release and support cadence.

## 4. Conceptual explanation

### 4.1 What Compose cannot do

Compose (C12-L13) is excellent on one machine. Its model is "start these containers here, wire them with a private network, restart them if they crash". Four things are missing the moment you have more than one host.

| Problem | On one host with Compose | On many hosts by hand |
|---|---|---|
| **Placement (scheduling)** | There is only one place to run things | Someone decides which host runs what, based on free CPU, memory, disk and labels such as "has an SSD", and spreads copies so one host failure does not take every copy |
| **Self-healing** | `restart:` policies restart a crashed container on the same host | If the host dies, nothing starts its containers elsewhere; a human has to notice, decide and re-run commands |
| **Rolling updates** | `docker compose up -d` recreates a service, usually with a gap | You must replace copies a few at a time, check each new copy is healthy and stop if it is not |
| **Discovery** | Service names resolve through the Compose network's DNS | Containers move between hosts and change address; you need a stable name and a way to find the currently healthy copies |

A shell script could cover each of these for a while: a loop over hosts with `ssh` and `docker run`, a cron job that checks health. Teams did exactly that, and every such script ends up re-implementing the same four things badly. An **orchestrator** is a system that does them for you in a general, tested way. In this course **orchestration** means: deciding where containers run, keeping the intended number running, updating them safely, and letting them find each other, across a group of machines.

Kubernetes (often written K8s: K, eight letters, s) is the dominant open-source orchestrator. It began at Google, was released as open source in 2014 and is governed by the Cloud Native Computing Foundation (CNCF). Docker Swarm and HashiCorp Nomad solve the same problem with different trade-offs; this course teaches Kubernetes because it is what employers and the managed cloud services (EKS, AKS, GKE) use.

### 4.2 Imperative and declarative

There are two ways to tell a system what to do.

An **imperative** command says *what action to perform now*: `docker run`, `docker stop`, `kubectl create deployment`. Run it twice and you get two of something, or an error. The system holds no memory of your intention; it only did what you said at that moment.

A **declarative** description says *what the end state should be*: "there are three replicas of this container image". You hand it to the system and the system works out which actions are needed. Applying the same declaration twice changes nothing, because the state is already as described. This property is called **idempotence**, and you met it in C06 and will in C14.

Kubernetes supports both on the command line, but its design is declarative. Everything you create is stored as an **object** in a database. An object has a `spec` that says what you want and a `status` that says what exists. The imperative `kubectl create deployment` is only a convenient way to write such an object. In production you keep object descriptions in files (**manifests**) in Git and apply them; module C15-M9 builds on that.

Two terms you need constantly:

- **Desired state**: what the `spec` of your objects says should exist.
- **Observed state** (also *current* or *actual* state): what is really running right now, as measured by the components that watch the machines.

The whole system is a machine for closing the gap between them.

### 4.3 Control loops and reconciliation

A **controller** is a small program that runs a loop forever:

1. Read the desired state of the objects it cares about.
2. Observe the current state of the world.
3. If they differ, take one step that moves the current state toward the desired state.
4. Wait until something changes, then repeat.

A thermostat is the usual comparison: you set 21 degrees, the sensor says 18, the heater turns on, the sensor says 21, the heater turns off. The thermostat does not need to know *why* the room got cold (a window, a power cut, a cold morning), and neither does a Kubernetes controller. It only compares and corrects. The accurate version for Kubernetes is this diagram.

```mermaid
%% C15-D01 The reconciliation loop: desired state, observed state, action
%% Used in: C15-L01. Alt text: A flowchart of a controller loop. The controller reads desired state from the API server, observes current state, compares them, acts if they differ, and then waits for the next change event before repeating.
flowchart TD
    U["You: kubectl apply<br/>replicas: 3"] --> API[("API server<br/>desired state stored in etcd")]
    API -->|watch event| C["Controller<br/>(Deployment / ReplicaSet)"]
    C --> R["Read desired state<br/>3 pods"]
    C --> O["Observe current state<br/>2 pods running"]
    R --> D{"Same?"}
    O --> D
    D -- "yes" --> W["Do nothing<br/>wait for the next event"]
    D -- "no: 1 pod missing" --> A["Act: create 1 pod<br/>(a request to the API server)"]
    A --> API
    W --> C
    N["Node fails, pod deleted,<br/>or someone edits replicas"] -.->|changes observed state or desired state| API
```

*Figure C15-D01. The reconciliation loop that every Kubernetes controller runs.*

1. You declare `replicas: 3`; the API server stores it as desired state.
2. The controller is told (through a "watch", a long-lived request) that this object changed.
3. It compares the desired three pods with the pods that currently exist (two).
4. They differ, so it asks the API server to create one more pod.
5. That request changes the stored state and produces another event; the controller compares again, finds three, and waits.
6. If anything later changes the observed state (a pod deleted, a node lost) or the desired state (someone edits `replicas`), the loop runs again.

*Alt text: a flowchart showing a controller reading desired state, observing current state, comparing and acting only when they differ, then waiting for the next event.*

Two properties of this design matter for everything that follows.

**Level-triggered, not edge-triggered.** A controller does not react to "a pod was deleted" as an event with a script attached. It reacts to the *level*: "the number of pods is 2 and should be 3". If the controller is down for a minute and three events are missed, it simply compares again when it returns and finds the current difference. Nothing needs replaying. This is why Kubernetes survives restarts of its own components.

**Controllers only talk to the API server.** They never reach into each other. A controller that wants a pod creates a pod object; a different component (the scheduler) notices an unplaced pod and chooses a node; a third (the kubelet on that node) notices a pod assigned to it and starts the containers. Each does one small job, and the chain produces the result. Lesson C15-L02 follows exactly that chain.

### 4.4 A cluster in one picture

A **cluster** is a set of machines (**nodes**) that Kubernetes manages as one pool. Nodes come in two roles.

The **control plane** is the brain. It holds:

| Component | One-line role |
|---|---|
| `kube-apiserver` | The only front door. Every request, from you or from any component, goes through it. It authenticates, authorises, validates and stores objects |
| `etcd` | A consistent key-value database that stores all objects; the only stateful part of the control plane |
| `kube-scheduler` | Picks a node for each pod that has none |
| `kube-controller-manager` | Runs the built-in controllers (Deployment, ReplicaSet, Node, Job and many more) in one process |

**Worker nodes** run your containers. Each has:

| Component | One-line role |
|---|---|
| `kubelet` | The node agent. Watches for pods assigned to its node, asks the container runtime to run them, reports status |
| Container runtime | The program that really starts containers (containerd or CRI-O; you met containerd in C12-L03) |
| `kube-proxy` | Programs the node's networking rules so Services work (C15-L09) |

A machine can have both roles; small clusters often do. Lesson C15-L02 takes each component apart and traces a request through them. For now hold this: *you talk to the API server; everything else is controllers and agents watching the API server and reconciling.* You never SSH into a node to start a container.

### 4.5 Where Kubernetes sits among the tools you know

| Tool | Scope | Desired state? | Typical use |
|---|---|---|---|
| `docker run` | one container, one host | no | experiments |
| Compose | a multi-container app, one host | partly (`up -d` converges) | development, small servers |
| Kubernetes | many apps, many hosts | yes, continuously | production platforms |

Kubernetes is not free of cost: it is a large system with its own vocabulary and failure modes. A single small application on one server may be better served by Compose or a managed container service. Part of being a senior engineer is saying "you do not need a cluster for this". The course returns to that decision in C15-L36.

## 5. Architecture and working principles

### 5.1 How kind builds a cluster out of containers

For practice you need a cluster you can create in a minute and throw away. **kind** ("Kubernetes IN Docker") builds one by running each *node* as a Docker container. The container image (`kindest/node`) is a small Linux system that contains systemd, containerd and the Kubernetes binaries. `kind create cluster` starts one container per node, runs `kubeadm` (the standard cluster bootstrap tool) inside them, installs a basic pod network (kindnet) and a default StorageClass, and writes a context into your `~/.kube/config` so `kubectl` can reach it.

So in this lesson's lab, a "machine" is a Docker container named `c15-lab01-worker`, and the containers your pods run are started by containerd **inside** that container. Stopping a worker with `docker stop` is therefore a faithful simulation of a machine losing power: its kubelet stops reporting, and the control plane has to react. That is exactly what you want to study.

What kind is not: a production platform. All nodes share one kernel and one physical host, the control plane is usually a single node, and it provides no real load balancer or persistent disks beyond the host. It is for learning, development and CI.

| Tool | How it builds nodes | Strengths | Pick it when |
|---|---|---|---|
| **kind** | Docker (or Podman) containers running upstream `kubeadm` | Multi-node, fast, close to upstream, config file, widely used in CI | You want upstream behaviour and reproducible labs (this course) |
| **k3d** | Docker containers running **k3s** | Very fast, small, bundles a load balancer and a registry option | You use k3s in production or need a quick lightweight cluster |
| **minikube** | VM, container or bare-metal driver | Many add-ons, runs on several drivers | You want add-ons and a VM-like node |

All three are free. The labs use kind so that everyone runs the same Kubernetes as the upstream project ships.

### 5.2 kind cluster configuration

kind reads a YAML file with `kind: Cluster` and `apiVersion: kind.x-k8s.io/v1alpha4`. The parts you will use:

- `nodes`: a list; each entry has a `role` (`control-plane` or `worker`) and optionally an `image` to pick the Kubernetes version. Three entries make a three-node cluster.
- `extraPortMappings`: publish a port of a node container on your host, so a browser or `curl` on your laptop can reach a NodePort Service (C15-L09). Without it the cluster network is reachable only from inside Docker.
- `kubeadmConfigPatches`: YAML fragments merged into the kubeadm configuration, used to change component settings such as a kubelet option. In this lab a `KubeletConfiguration` patch sets `maxPods`, and you verify the effect on the node objects.
- `networking`: pod and Service address ranges, the API server address, and `kubeProxyMode` (used in C15-L09).

The node image is pinned by tag and digest, for example `kindest/node:v1.37.0@sha256:...`, because the tag alone selects a Kubernetes version but not an exact, reproducible image. The digest comes from the release notes of the kind version that built the image.

### 5.3 Versions, release cadence and skew

Kubernetes ships **three minor releases a year**: v1.35 (December 2025), v1.36 (April 2026) and v1.37 (August 2026) are recent examples. Each minor version receives patch releases for **about 14 months** (twelve months of regular support plus roughly two months to upgrade). On 2026-09-15 the project's release page listed 1.37, 1.36, 1.35 and 1.34 as maintained, with 1.34 ending on 2026-10-27, which is already past as you read this; always check the current table at <https://kubernetes.io/releases/>.

Consequences for an engineer:

- A cluster you create today must be **upgraded roughly every year** to stay supported. Upgrade planning is part of the job (C15-L34).
- Version numbers read `v<major>.<minor>.<patch>`. Features move through **alpha** (off by default), **beta** and **stable** (GA); the course says which stage a feature is at when it matters.
- **Version skew policy** (in brief). `kubectl` may differ from the API server by one minor in either direction; `kubelet` may be up to three minors *older* than the API server (never newer); other control-plane components may be one minor older. So you upgrade the control plane first, then nodes. The lab uses kubectl v1.37.0 against a v1.37.0 cluster, the simplest case.

### 5.4 Distributions

"Kubernetes" is a project, not a product you install. A **distribution** packages it with an installer, defaults and support. All **conformant** distributions pass the CNCF conformance tests, so the Kubernetes API behaves the same; what differs is how you install, secure and operate them.

| Distribution | What it is | Notes for engineers |
|---|---|---|
| **Upstream with kubeadm** | The community's own bootstrap tool; you provide machines, a runtime and a network plugin | Maximum control, maximum work; module C15-M10 builds one |
| **k3s** | A lightweight single-binary distribution from the Rancher/SUSE ecosystem, with SQLite or embedded etcd | Small footprint; edge, labs, IoT |
| **RKE2** | A security-focused Rancher distribution (hardening defaults, FIPS-capable) | Successor to RKE1, which reached end of life on 2025-07-31 (DEP-71); migrate RKE1 clusters to RKE2 or k3s |
| **OpenShift** (and its community edition OKD) | Red Hat's platform: Kubernetes plus a console, built-in registry, stricter default security (security context constraints), Routes and operator lifecycle tooling | Some objects and defaults differ from upstream; know the differences before moving workloads |
| **EKS, AKS, GKE** | Managed services: the cloud provider runs the control plane for you | You still own workloads, nodes (or node pools) and upgrades of your side; compared in C15-L36 and provisioned in C17-C19 |

A practical rule: learn upstream behaviour first (this course), then learn the delta of whichever distribution your employer uses.

### 5.5 The CNCF landscape, and how to read it

The CNCF hosts Kubernetes and several hundred related projects, drawn on a famously crowded "landscape" picture. Projects carry a **maturity level**: *sandbox* (early), *incubating* (growing adoption, healthy governance) and *graduated* (widely adopted, stable governance and a security audit). Graduated projects you will meet in this course include Kubernetes itself, containerd, etcd, CoreDNS, Prometheus, Helm, Argo, Flux, Envoy, Cilium and OpenTelemetry. Recent changes (DEP-44) include new graduations such as Knative, Crossplane, Kubeflow and Karmada, and archived projects such as Keptn; check the CNCF site rather than a static list.

Read the landscape as a **map of options**, not a checklist. Maturity is one signal when you must choose a tool; others are your team's skills, how long the project has been maintained, and whether you could replace it later. Each tool in the course appears because it solves a problem the lessons have introduced.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

**Example 1: a node is lost on a Saturday night.** A retail platform runs `orders-api` as six replicas across three nodes. A cloud provider's host fails and one node disappears. Without an orchestrator the team's pager rings and someone restarts containers by hand. With Kubernetes, the node controller marks the node `NotReady` after under a minute (the default grace period is configured in the controller manager), the pods on it are evicted after the tolerance period (five minutes by default), and the ReplicaSet controller creates replacements that the scheduler places on the surviving nodes. Customers see slightly reduced capacity for a few minutes. The on-call engineer reads the incident next morning in the events. The lesson: self-healing has a **time constant** and you must know it (the lab shortens it to 15 seconds to save you waiting).

**Example 2: "it works on my cluster".** A team develops against a three-node kind cluster that mirrors the production topology (control plane and workers, same Kubernetes minor) and runs the same manifests in CI. Because the cluster is created from a committed config file, a new colleague has a working environment in two minutes, and a failing CI job can be reproduced locally with the identical file.

**Example 3: choosing not to use Kubernetes.** A five-person team runs one internal tool that needs 0.5 vCPU. A cluster, even a managed one, would add upgrades, access control, a networking model and a monthly cost larger than the tool itself. They run it with Compose on a single VM behind a reverse proxy and write down the conditions (more than one host, multiple teams, need for rolling updates) that would make them revisit the decision.

## 7. Technical demonstration

Commands are for **Ubuntu 24.04 with Docker Engine** (a VM, WSL2 or native). Output blocks are *typical*, not captured from a specific run; names and ages will differ on your machine.

### 7.1 Install kind and kubectl

```bash
# kind v0.33.0 (a single static binary)
curl -fsSL -o ~/.local/bin/kind https://kind.sigs.k8s.io/dl/v0.33.0/kind-linux-amd64
chmod +x ~/.local/bin/kind
# kubectl v1.37.0 from the official download host
curl -fsSL -o ~/.local/bin/kubectl https://dl.k8s.io/release/v1.37.0/bin/linux/amd64/kubectl
chmod +x ~/.local/bin/kubectl
kind version
kubectl version --client
```

```text
kind v0.33.0 go1.xx linux/amd64
Client Version: v1.37.0
Kustomize Version: v5.x.x
```

Create `~/.local/bin` first if it does not exist (`mkdir -p ~/.local/bin`) and make sure it is on your `PATH`. Package-manager installs exist too: the Kubernetes project's apt repository is `pkgs.k8s.io`, with a separate repository per minor version (for example `https://pkgs.k8s.io/core:/stable:/v1.37/deb/`). The old `apt.kubernetes.io` and `yum.kubernetes.io` repositories were frozen and then removed in 2024 (DEP-45), so instructions that use them are out of date.

### 7.2 Create a three-node cluster

The lab provides `kind-config.yaml` (control-plane plus two workers, a host port mapping and a kubelet patch). Create the cluster from it:

```bash
kind create cluster --config kind-config.yaml
kubectl get nodes -o wide
```

```text
NAME                      STATUS   ROLES           AGE   VERSION   INTERNAL-IP   ...
c15-lab01-control-plane   Ready    control-plane   60s   v1.37.0   172.18.0.4    ...
c15-lab01-worker          Ready    <none>          45s   v1.37.0   172.18.0.2    ...
c15-lab01-worker2         Ready    <none>          45s   v1.37.0   172.18.0.3    ...
```

Notice: the nodes are Docker containers (`docker ps` lists them); their addresses are on the Docker `kind` network; the workers have no role label (`<none>`), which is normal.

### 7.3 Why the port mapping sits on the control-plane node

The mapping `hostPort: 18080 -> containerPort: 30080` forwards your laptop's port 18080 to port 30080 of that node container. A NodePort Service (C15-L09) opens its port on **every** node, so reaching it through any node works, and one mapping is enough. The mapping can be set only when the node container is created, which is why it lives in the cluster config and not in a later command.

### 7.4 Deploy and scale imperatively, then declaratively

```bash
kubectl create deployment web --image=nginx:1.30.6-alpine --replicas=3
kubectl get pods -o wide
```

```text
NAME                   READY   STATUS    RESTARTS   AGE   IP           NODE
web-6c5d9b7f4d-4kq2x   1/1     Running   0          9s    10.244.1.2   c15-lab01-worker
web-6c5d9b7f4d-p8wzn   1/1     Running   0          9s    10.244.2.2   c15-lab01-worker2
web-6c5d9b7f4d-xt7hv   1/1     Running   0          9s    10.244.2.3   c15-lab01-worker2
```

The command created one **Deployment** object (the thing you declared) and Kubernetes created a **ReplicaSet** and three **Pods** from it. A **Pod** is the smallest unit Kubernetes runs: one or more containers that share a network address and are always placed on the same node (C15-L04). None are on the control-plane node because that node carries a *taint* (a marker that repels pods unless they tolerate it, C15-L23).

Scale it:

```bash
kubectl scale deployment web --replicas=5
kubectl get pods -o wide
kubectl scale deployment web --replicas=3
```

You only changed the desired number; you did not say which containers to start or stop. Now do the same by writing the desired state in a file, which is how it is done outside demos. Get a starting manifest without creating anything:

```bash
kubectl create deployment web --image=nginx:1.30.6-alpine --replicas=3 --dry-run=client -o yaml
```

The lab's `web.yaml` extends such a manifest with a readiness probe, a Service and a short node-loss tolerance. Apply it with `kubectl apply -f web.yaml`. The same command applied a second time reports `unchanged`: that is idempotence in practice.

### 7.5 Break things and watch reconciliation

Terminal 2: `kubectl get pods -w` (the `-w` flag streams changes). Terminal 1:

```bash
kubectl delete pod web-6c5d9b7f4d-4kq2x
```

```text
web-6c5d9b7f4d-4kq2x   1/1   Terminating         0   2m
web-6c5d9b7f4d-9d2lr   0/1   Pending             0   0s
web-6c5d9b7f4d-9d2lr   0/1   ContainerCreating   0   0s
web-6c5d9b7f4d-9d2lr   1/1   Running             0   3s
```

You deleted a pod; the ReplicaSet controller saw two pods where its `spec` says three and created a replacement with a new name. Names are not stable and you must never depend on them (the next lessons give pods stable identity with Services and StatefulSets).

Now remove a whole machine:

```bash
docker stop c15-lab01-worker
kubectl get nodes -w
```

After under a minute that node turns `NotReady`. The pods on it are marked for eviction once their toleration for the `not-ready` taint expires (15 seconds in the lab manifest, 300 seconds by default) and replacements start on the other worker. Bring the machine back with `docker start c15-lab01-worker`; the node returns to `Ready`, and the old pods do not return because the replacements already satisfy the desired state.

### 7.6 Clean up

```bash
kind delete cluster --name c15-lab01
```

This removes the node containers, the kubeconfig context and all objects in a few seconds. Deleting and recreating clusters casually is the main advantage of kind: never fear breaking it.

## 8. Hands-on lab

**C15-LAB01: Your first multi-node cluster** (tier: local-k8s, free, about 60 to 90 minutes). Full instructions: `labs/LAB01_Your_First_Multi_Node_Cluster/README.md`.

You create a three-node kind cluster from `kind-config.yaml`, deploy NGINX with three replicas, delete a pod, stop a worker "machine" and start it again. Success: `kubectl get pods -o wide` shows three ready replicas on worker nodes after each disruption, and `bash check.sh` prints only `PASS` lines.

```bash
cd labs/LAB01_Your_First_Multi_Node_Cluster
bash setup.sh        # installs pinned kind and kubectl if missing; copies starter files to ~/c15-lab01
bash check.sh        # FAIL until you have created the cluster and deployed the workload
```

`bash solution.sh` performs the whole lab (use it after a real attempt) and `bash cleanup.sh` removes everything.

**In-browser practice.** A browser simulation (SIM-K8S) is planned for this lesson: you will break pods and nodes in a simulated cluster and watch the control loop restore desired state, with nothing to install. Until it is available, use the kind lab.

**Honest status.** The lab scripts have not been run end to end (authored without Docker). Manifests were validated against the Kubernetes 1.37 schemas, scripts were syntax-checked, and the versions and image digest were read from the official kind release.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `kind create cluster` fails with a Docker permission error | Your user cannot reach the Docker socket | Add the user to the `docker` group and log in again, or use `sudo` for a quick test |
| `kubectl` talks to the wrong cluster | Several contexts exist; the current one is not `kind-c15-lab01` | `kubectl config get-contexts`, then `kubectl config use-context kind-c15-lab01` (C15-L03 teaches this properly) |
| Pods `Pending` forever | No node can take them (for example a taint, or no worker nodes) | `kubectl describe pod <name>` and read the Events at the end |
| You edit a pod's YAML and nothing sticks, or the pod comes back | The pod is owned by a ReplicaSet; the controller reconciles to the *Deployment's* template | Edit the Deployment, not its pods |
| After `docker stop`, the pods "do not move" for minutes | The default toleration for an unreachable node is 300 seconds | Wait, or lower `tolerationSeconds` as the lab manifest does (carefully: short values cause needless evictions in real clusters) |
| `address already in use` on the host port | Another process uses 18080 | Change `hostPort`; recreate the cluster, because port mappings cannot be changed later |
| Cluster creation is very slow the first time | The node image (about 1 GB) is downloading | Wait; the next cluster reuses the image |
| "My kubectl is much older/newer than the cluster" warnings | Outside the one-minor skew | Install kubectl matching the cluster minor |
| Old tutorial commands fail | They assume Docker as the Kubernetes runtime (dockershim, removed in v1.24) or old repositories | Use containerd-based instructions and `pkgs.k8s.io` |

**What changed.** Older articles say "Kubernetes runs Docker containers" and install the Docker engine on every node. Since Kubernetes v1.24 the kubelet speaks only the Container Runtime Interface; Docker support (dockershim) was removed (DEP-02), and nodes use containerd or CRI-O. Images built with Docker still run unchanged because they follow the OCI standard (C12-L03). Also, `apt.kubernetes.io` and `k8s.gcr.io` are gone: use `pkgs.k8s.io` and `registry.k8s.io`.

## 10. Best practices

- **Declare, do not command.** Keep desired state in files under version control. Use imperative commands to explore and to generate a first manifest with `--dry-run=client -o yaml`.
- **Create clusters from a committed config file.** Reproducibility is the point of a local cluster.
- **Pin versions** of the node image (tag and digest), `kind` and `kubectl`, and record them in your notes.
- **Never depend on pod names or addresses.** Pods are cattle: they are replaced, not repaired.
- **Match `kubectl` to the cluster's minor version** and plan upgrades about once a year.
- **Learn upstream first**, then the delta of your distribution.
- **Ask whether you need a cluster at all.** Choose it for multi-host placement, self-healing and rolling updates, not for fashion.

## 11. Knowledge check

Answers are in `exercises/L01_answers.md`.

1. **(Multiple choice)** Which of these is a problem that appears with many hosts but not with one host running Compose? a) building images  b) deciding which host runs a new container  c) writing a Dockerfile  d) publishing a port
2. **(Multiple choice)** Which statement describes a *declarative* interaction? a) `kubectl delete pod web-1`  b) `kubectl apply -f web.yaml` where the file says `replicas: 3`  c) `kubectl exec -it web-1 -- sh`  d) `docker stop c15-lab01-worker`
3. **(Conceptual)** Explain what "level-triggered" means for a controller and why it makes Kubernetes tolerant of its own components restarting.
4. **(Scenario)** You delete a pod that belongs to a Deployment with three replicas, and a new pod with a different name appears three seconds later. Name the object whose controller created it, and say what the desired and observed state were at the moment of deletion.
5. **(Multiple choice)** In the kind cluster from the lab, what is a "node"? a) a virtual machine in VirtualBox  b) a Docker container running systemd, containerd and the kubelet  c) a pod  d) a process on your laptop
6. **(Interpretation)** The Kubernetes release page lists v1.34 with an end-of-life date of 2026-10-27 and v1.35 with 2027-02-28. Your cluster runs v1.34.12 on 2026-11-17. What is its status and what should you do?
7. **(Scenario)** Your kubectl is v1.37 and the cluster is v1.34. Is that supported by the skew policy? What about a kubelet at v1.34 under a v1.37 API server?
8. **(Practical)** Write the single command that prints the pods of the Deployment `web` together with the node each runs on, and the command that streams changes to the pod list.
9. **(Conceptual)** A colleague says "RKE1 is fine, we have always used it". Explain the status of RKE1 and name the replacements.
10. **(Scenario)** Give two reasons to choose Kubernetes for Brewbase and two reasons not to, for a company with one small server and five customers.

## 12. Practical assignment

**Scenario.** The Brewbase platform lead wants a reproducible local cluster that mirrors production's shape so that every developer can test their manifests, and a one-page note that explains to the team what the cluster does when things fail.

**Requirements.**

1. A `kind-config.yaml` of your own that creates a cluster named `c15-assign01` with one control-plane node and three workers, pinned to the Kubernetes version of your lab, with a host port mapping to a NodePort of your choice and one `kubeadmConfigPatches` entry whose effect you can show with a command.
2. A manifest `web.yaml` (a Deployment plus a NodePort Service) running 4 replicas of `nginx:1.30.6-alpine` with a readiness probe, applied declaratively.
3. A disruption log `disruptions.md` with three experiments (delete a pod; scale to 0 and back to 4; stop a worker), each recording the time the desired and observed state differed, which controller restored it and how you know.
4. A note `cluster-note.md` (about 300 words) with: the four problems of multi-host containers and which component addresses each; the current supported Kubernetes minors (from <https://kubernetes.io/releases/>, with the date you checked); and a recommendation on whether Brewbase for one small server should use Kubernetes.

**Acceptance criteria:** the cluster has four nodes and all are `Ready`; `kubectl get deploy web` shows `4/4`; `curl` to your host port returns `200`; `kubectl get nodes -o jsonpath` shows the patched kubelet setting; the three experiments each state a measured duration; the note names at least three components and the date of the version check.

Hints: `exercises/L01_hints.md`. Reference solution: `exercises/L01_solution.md`.

## 13. Lesson summary

- Containers on many hosts raise four problems that Compose does not solve: placement, self-healing, rolling updates and discovery. Kubernetes is an orchestrator that solves them.
- Kubernetes is **declarative**: you store desired state as objects, and **controllers** run reconciliation loops that compare it with observed state and act. They are **level-triggered** and communicate only through the API server.
- A cluster has a **control plane** (API server, etcd, scheduler, controller manager) and **worker nodes** (kubelet, container runtime, kube-proxy). You always talk to the API server.
- **kind** runs nodes as Docker containers and builds upstream clusters from a config file; k3d and minikube are alternatives.
- Kubernetes releases three minors a year and supports each for about 14 months; skew rules say how to mix versions. Distributions (upstream, k3s, RKE2, OpenShift, managed services) differ in how they install and operate it, not in the API.
- Self-healing has a time constant (node-loss tolerance defaults to five minutes). Do not rely on pod names or addresses.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes authors, kubernetes.io), <https://kubernetes.io/docs/home/>: the concepts section on cluster architecture and controllers complements this lesson.
- **kind (Kubernetes IN Docker)** (Kubernetes SIGs), <https://kind.sigs.k8s.io/>: configuration reference, node images and release notes.
- Next lesson: [C15-L02](L02_Cluster_Architecture_Control_Plane_And_Nodes.md) opens every control-plane component and traces a request.


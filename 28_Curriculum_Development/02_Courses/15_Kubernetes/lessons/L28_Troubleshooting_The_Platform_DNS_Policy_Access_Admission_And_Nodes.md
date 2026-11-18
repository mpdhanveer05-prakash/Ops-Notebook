---
id: C15-L28
course: C15
module: C15-M8
title: Troubleshooting the platform - DNS, policy, access, admission and nodes
level: advanced
type: hands-on
estimated_minutes: 165
prerequisites: [C15-L27]
environment: local-k8s
cost: "Free. A three-node kind cluster on Docker Engine; public busybox image only."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "kubectl v1.37.x", "docker exec and crictl on kind nodes", "Bash on Ubuntu 24.04"]
diagrams: []
labs: [C15-LAB28]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Troubleshooting the platform - DNS, policy, access, admission and nodes

## 1. Lesson introduction

Monday 09:00. Three things are reported within ten minutes: "the website cannot reach the API", "my pipeline cannot deploy", and "the new monitoring agents never started". Individually each looks like a workload problem. Checked one Pod at a time, nothing makes sense: the Pods are fine, the manifests are fine. The cause is not in the workloads. It is in the **platform** they all rely on: cluster DNS, the network, the identity and permission system, the admission chain, or the nodes themselves.

Platform faults have a recognisable shape: **many unrelated workloads fail at once**, the errors name infrastructure ("no such host", `Forbidden`, `failed calling webhook`, `NotReady`), and a fix in one place restores many things. This lesson extends the workload method of C15-L27 to those faults. You will learn the symptom patterns and the first commands for **DNS**, **network policy and CNI**, **kube-proxy**, **RBAC**, **admission** (Pod Security Admission and webhooks), **node conditions** and the **kubelet**, plus how **certificate expiry** and **control-plane static Pod mistakes** show up. You will also practise something just as important in a multi-fault incident: **prioritising**, **communicating** and **keeping a record**.

**The problem this lesson solves:** during an incident several platform faults can overlap. Engineers who work through them in a sensible order, with one voice coordinating, restore service faster than engineers who each chase their favourite symptom.

## 2. Prerequisites

- C15-L27: the workflow, statuses, events, `kubectl debug`.
- C15-L20 to C15-L22: RBAC, Pod Security Admission, admission policies, NetworkPolicy; C15-L09 and C15-L10: Services, EndpointSlices, CoreDNS, CNI; C15-L02: static Pods and the node components.
- C04-L23 (network troubleshooting) and C22-L08 (incident roles) are the owners of the deeper versions of two topics used here.

**Self-check:**

1. What does the name `orders-api.brewbase.svc.cluster.local` consist of? (Service, namespace, `svc`, cluster domain.)
2. Which component runs on each node and reports node conditions? (The kubelet.)
3. Where do control-plane components run on a kubeadm or kind cluster? (As static Pods defined by manifests in `/etc/kubernetes/manifests` on the control-plane node.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose cluster-wide faults in CoreDNS, the CNI, kube-proxy and NetworkPolicy from application symptoms.
2. Diagnose RBAC Forbidden errors, Pod Security Admission rejections and failing admission webhooks.
3. Diagnose NotReady nodes (kubelet down, container runtime failure, disk or memory pressure, expired certificates).
4. Prioritise and communicate during a multi-fault incident using a simple incident-command structure.

## 4. Conceptual explanation

### 4.1 Recognising a platform fault

Ask these scoping questions first (they extend step 1 of the workload method):

- **Is it one workload or many?** Several unrelated workloads failing together points to a shared dependency.
- **What do the errors say?** `no such host` or `Temporary failure in name resolution` (DNS); `i/o timeout` between Pods (network or policy); `Forbidden` (RBAC); `admission webhook ... denied` or `failed calling webhook` (admission); `NotReady` nodes or `Unknown` Pods (nodes); `x509: certificate has expired` (certificates).
- **What changed?** A new policy, a Helm upgrade of an add-on, a certificate date, a node reboot.
- **Does it affect new things only?** Failures when *creating* Pods or objects but not for running Pods point to admission or the scheduler; running Pods losing connectivity points to the network or DNS.

Then check the platform's own health in this order, because lower layers break higher ones: **nodes** (`kubectl get nodes`), **control-plane and add-on Pods** (`kubectl get pods -n kube-system`), **DNS**, **networking and policy**, **access and admission**.

### 4.2 DNS failures

Every Service name lookup goes to **CoreDNS**, a Deployment in `kube-system` behind the Service `kube-dns` (usually at the 10th address of the Service range). A Pod's `/etc/resolv.conf` points there, with `search` domains and `options ndots:5`. When DNS fails, almost everything fails with errors that look like application bugs.

Symptoms and causes:

| Symptom | Likely cause | First check |
|---|---|---|
| All lookups fail: `bad address`, `no such host`, `SERVFAIL` | CoreDNS not running (scaled to zero, crash-looping) | `kubectl -n kube-system get deploy,pods -l k8s-app=kube-dns` |
| CoreDNS Pods `CrashLoopBackOff` | Broken Corefile (syntax error, unknown plugin) or a forwarding loop | `kubectl -n kube-system logs deploy/coredns` ; `kubectl -n kube-system get cm coredns -o yaml` |
| Cluster names work, external names fail | Upstream resolver unreachable or `forward` misconfigured | From a Pod: `nslookup example.com`; check the `forward` line and the node's resolver |
| Intermittent slowness, many `NXDOMAIN` | `ndots:5` makes short names try several search domains first; heavy traffic | Use fully qualified names ending in a dot, or lower `ndots` in the Pod `dnsConfig`; check CoreDNS metrics |
| Lookups fail only from some namespaces or Pods | NetworkPolicy blocks egress to CoreDNS (C15-L22) | `kubectl get netpol -A`; test from a Pod in each |
| Lookups time out only for Pods on one node | CNI or kube-proxy problem on that node | Compare Pods on different nodes |

Test from inside the cluster, and test the server and the Service separately:

```bash
kubectl -n brewbase exec deploy/orders-api -- nslookup kubernetes.default.svc.cluster.local
kubectl -n brewbase exec deploy/orders-api -- cat /etc/resolv.conf
kubectl -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns
```

If the `kube-dns` EndpointSlice has no endpoints, no CoreDNS Pod is Ready: look at the Pods. If it has endpoints but queries fail, the problem is the path to them (policy, CNI, kube-proxy) or CoreDNS itself (read its logs). A broken Corefile is repaired by restoring the `coredns` ConfigMap and restarting the Deployment (`kubectl -n kube-system rollout restart deploy/coredns`); the `reload` plugin keeps the previous good configuration if a new one fails to parse while running, which is why bad edits often show up only after a restart.

### 4.3 Network, CNI and kube-proxy failures

- **CNI failures.** The CNI plugin Pods (Calico, Cilium, kindnet, Flannel) run as a DaemonSet in `kube-system` and configure each node. If they crash, new Pods on that node stay `ContainerCreating` with events like `failed to set up sandbox container ... network plugin ... failed`, and nodes may report `NetworkUnavailable` or `NotReady`. Check `kubectl -n kube-system get pods -o wide | grep -E 'calico|cilium|kindnet|flannel'` and their logs. A bad CNI upgrade is a classic cause of a cluster-wide outage.
- **MTU problems.** Overlay networks add headers, so the Pod interface needs a smaller MTU than the node. A wrong MTU lets small packets (DNS, TCP handshakes) through but breaks large transfers: connections hang after connecting, TLS handshakes stall, big responses never arrive. Test with `ping -M do -s SIZE` between Pods to find the largest packet that passes and compare with the interface MTUs.
- **kube-proxy.** kube-proxy (a DaemonSet) programs Service virtual IPs on each node (nftables or iptables rules; C15-L09). If it is down or crash-looping on a node, Services (ClusterIP) stop working **from that node's Pods** while direct Pod-IP traffic still works. Compare `curl PODIP:PORT` with `curl SERVICEIP:PORT` from the same Pod; if only the Service IP fails, suspect kube-proxy (or the Service has no endpoints). Some CNIs (Cilium) replace kube-proxy entirely; then look at the CNI.
- **NetworkPolicy.** Timeouts between specific Pods that worked before a policy was applied point to policy (C15-L22): list policies in both namespaces, check both the source's egress and the destination's ingress, and remember DNS egress.

A reliable technique is to **bisect the path**: Pod to its own IP, Pod to another Pod on the same node, on a different node, Pod to a Service IP, Pod to a name. The first step that fails shows which layer is broken.

### 4.4 RBAC: reading a 403

You met the format in C15-L20. In an incident the procedure is: **read the message** (who, verb, resource, namespace), **ask `can-i` as that identity** (`kubectl auth can-i VERB RESOURCE -n NS --as=system:serviceaccount:NS:SA`), **find the binding** (`kubectl get rolebinding,clusterrolebinding -A -o wide | grep SA`), and **add or restore exactly the missing rule**. Typical causes during incidents: a RoleBinding deleted by a clean-up or a GitOps prune, a ServiceAccount renamed, a binding to the wrong namespace, a Role edited to a smaller set. Also check that the identity is what you think: `kubectl auth whoami` for the caller, and the Pod's `serviceAccountName` for workloads.

### 4.5 Admission failures

Admission rejections have distinctive messages. Three cases:

- **Pod Security Admission.** `violates PodSecurity "restricted:latest": ...` on Pod creation, or `FailedCreate` events on a ReplicaSet or DaemonSet. Check the namespace labels (`kubectl get ns NAME --show-labels`). Typical cause: a label raised to `restricted` or `baseline` in a namespace whose workloads need `privileged` (node agents, CNI and storage drivers). Fix the label for that namespace, or fix the workload; do not weaken labels cluster-wide.
- **ValidatingAdmissionPolicy and policy engines.** The message names the policy and your custom text; fix the object or the policy (C15-L21, C21).
- **Webhooks.** Validating and mutating **admission webhooks** call a Service in the cluster. If the webhook's backend is deleted, crashing or unreachable, the API server's behaviour is controlled by its `failurePolicy`: with `Fail` (the safe default for security policies) **every matching request is rejected**, with `Ignore` the request goes through. The error reads `failed calling webhook "NAME": failed to call webhook: Post "https://SERVICE.NS.svc:443/...": ... service "SERVICE" not found` or `context deadline exceeded`. A broken webhook with `Fail` and a broad `rules` match can block **all deployments in the cluster**, even the repair of the webhook itself. List them with `kubectl get validatingwebhookconfigurations,mutatingwebhookconfigurations`, read `failurePolicy`, `timeoutSeconds`, `namespaceSelector`, `objectSelector` and `rules`. Containment, in order of preference: restore the backend; set `failurePolicy: Ignore` temporarily; delete the configuration, writing down what you removed. Prevention: exclude `kube-system` and the webhook's own namespace with `namespaceSelector`, run webhooks with several replicas and PodDisruptionBudgets, and prefer in-process ValidatingAdmissionPolicy where it is enough.

### 4.6 Nodes: conditions, kubelet and runtime

A node reports **conditions**: `Ready` (the kubelet is healthy and can run Pods), `MemoryPressure`, `DiskPressure`, `PIDPressure` and `NetworkUnavailable`. `kubectl describe node NAME` shows them with reasons and timestamps. A node that stops reporting becomes `Ready=Unknown`, shows as `NotReady`, gets the taints `node.kubernetes.io/unreachable` and `node.kubernetes.io/not-ready`, and after the default five minutes its Pods are evicted and recreated elsewhere (C15-L23).

| Observation | Meaning | Next step |
|---|---|---|
| `NotReady`, last heartbeat old | The kubelet stopped, crashed or cannot reach the API server (network, certificate, API outage) | On the node: `systemctl status kubelet`, `journalctl -u kubelet -n 100` |
| `Ready=False`, runtime errors | The container runtime (containerd) is down or unhealthy | `systemctl status containerd`, `crictl ps`, `journalctl -u containerd` |
| `MemoryPressure=True` | Node low on memory; the kubelet evicts Pods | `kubectl top node`, find the hungry Pods; QoS classes decide victims |
| `DiskPressure=True` | Root or image filesystem nearly full | `df -h`; image and log garbage collection; large `emptyDir` or logs |
| `PIDPressure=True` | Too many processes | Find the fork-heavy Pod; PID limits |
| `NetworkUnavailable=True` | CNI not configured | Check the CNI Pod on that node |

On a real node you SSH in and use `systemctl`, `journalctl` and `crictl`. On a **kind** node, which is a Docker container running systemd, use `docker exec`:

```bash
docker exec c15-lab28-worker2 systemctl status kubelet --no-pager
docker exec c15-lab28-worker2 journalctl -u kubelet -n 50 --no-pager
docker exec c15-lab28-worker2 crictl ps -a
docker exec c15-lab28-worker2 systemctl start kubelet
```

You can also reach a node without SSH from kubectl with `kubectl debug node/NAME -it --image=docker.io/library/busybox:1.36`, which mounts the node's filesystem under `/host` (read logs there; for `systemctl` you need `chroot /host` and a privileged debug Pod, which Pod Security may restrict).

### 4.7 Certificates and the control plane

kubeadm-created clusters use certificates with **one-year lifetimes** for the API server, kubelet client, controller-manager, scheduler and etcd (the CA is valid for ten years). Kubeadm renews them automatically during control-plane upgrades; a cluster that is never upgraded will see them **expire**. Symptoms when they do: `kubectl` fails with `x509: certificate has expired or is not yet valid`, control-plane components cannot talk to each other, kubelets cannot reach the API server and nodes go `NotReady`. Diagnose with `kubeadm certs check-expiration` on a control-plane node (and `openssl x509 -noout -dates -in FILE` for single files). Renewal is `kubeadm certs renew all` followed by restarting the static Pods (C15-L34 covers the procedure). `x509: certificate is not yet valid` points the other way: clock skew between machines; check time synchronisation.

**Control-plane failures on kind.** The API server, scheduler, controller-manager and etcd are static Pods; a broken manifest in `/etc/kubernetes/manifests` (a YAML error, a wrong flag, a missing volume) makes the kubelet unable to run that component. With the API server down, `kubectl` itself fails (`connection refused`), so you work from the node: `docker exec c15-lab28-control-plane crictl ps -a`, `crictl logs CONTAINERID`, and `journalctl -u kubelet` (the kubelet logs why it could not create the static Pod). Keep backups of manifests before editing, as in the encryption exercise of C15-L22. A scheduler failure shows as new Pods `Pending` with **no events at all** (nobody is scheduling); a controller-manager failure shows as Deployments not creating ReplicaSets and nodes never going `NotReady`.

### 4.8 Multi-fault incidents: prioritise, coordinate, record

When several faults coexist, **the order of repair matters**:

1. **Restore what unblocks others first.** DNS and the CNI break everything; nodes provide capacity; admission webhooks block all changes, including your fixes. Fix shared foundations before application symptoms.
2. **Then restore customer-facing impact**, ordered by user harm, not by how interesting the problem is.
3. **Contain before you cure** when speed matters: scale up, roll back, set a webhook to `Ignore`, cordon a bad node; cure the root cause afterwards.
4. **Make one change at a time and verify**, so you know which fix did what.

Use a light **incident-command structure** even with three people (the full practice is owned by C22-L08): one **incident commander** who decides priorities and does not type commands; one or two **operators** who investigate and change things and report findings aloud; and one **communicator** who posts updates to stakeholders at a fixed rhythm (for example every 15 minutes: what is broken, what we know, what we are doing, next update time). Keep a **timeline** as you go (time, observation, action, result); it becomes the postmortem draft. A blameless postmortem has: summary, impact, timeline, root causes, what went well, what went badly, and action items with owners.

## 5. Architecture and working principles

### 5.1 The dependency chain of the platform

Think of the platform as layers, each depending on those below. A fault low in the chain produces symptoms everywhere above:

| Layer | Components | If it fails, you see |
|---|---|---|
| Machines | Nodes, kubelet, container runtime, certificates, clock | `NotReady` nodes, `Unknown` Pods, x509 errors |
| Control plane | API server, etcd, scheduler, controller-manager | `kubectl` errors; nothing schedules; nothing reconciles |
| Network | CNI, kube-proxy, NetworkPolicy | `ContainerCreating` sandbox errors, timeouts, Services unreachable |
| Name resolution | CoreDNS | `no such host` for everything |
| Access and admission | RBAC, PSA, policies, webhooks | `Forbidden`, rejected Pods, `failed calling webhook` |
| Workloads | Deployments, Pods | Application symptoms |

Troubleshoot **from the bottom up** when the symptom is widespread, and **from the top down** when it is one workload. This is the same logic as the layered troubleshooting of C04-L23.

### 5.2 How a webhook failure blocks the cluster

For each matching request, the API server sends an AdmissionReview over HTTPS to the webhook's Service. The call must succeed within `timeoutSeconds` (default 10, maximum 30). If the Service does not exist, has no Ready endpoints, or the TLS check fails, the call errors. `failurePolicy: Fail` turns that error into a rejection of the original request; `Ignore` lets the request through. Because the rule matches resource types in all namespaces unless limited by `namespaceSelector`, a webhook whose backend runs *inside the cluster it guards* can create a deadlock: the backend Pod crashes, its replacement Pod creation is rejected by the webhook, and the backend can never return. That is why webhooks must exclude their own namespace.

### 5.3 What the node does when the kubelet stops

The kubelet sends heartbeats (node leases, every 10 seconds, and status updates). If the node controller sees no heartbeat for the **node monitor grace period** (40 seconds by default), it marks the node `Unknown` and adds the `unreachable` taints. Pods on it keep running if the node is healthy but cannot report, until the **eviction timeout** (the default toleration of 300 seconds). The control plane cannot tell a dead node from a network partition, so it waits, and Pods with a StatefulSet identity are not rescheduled until the old Pod is confirmed gone. This explains why a stopped kubelet causes a delayed, rolling set of symptoms rather than an instant outage.

## 6. Real-world engineering examples

1. **The add-on upgrade.** A CNI minor upgrade is rolled out to all nodes at once. The new DaemonSet Pods crash-loop on a configuration change; every new Pod on every node sticks in `ContainerCreating`, and existing Pods lose connectivity as nodes restart. The team rolls back the DaemonSet and now stages CNI upgrades node by node.
2. **The policy webhook nobody owned.** A policy tool's webhook (`failurePolicy: Fail`, all namespaces) loses its backend in a namespace clean-up. Within minutes no Pod anywhere can be created, including the webhook's own. The on-call engineer sets `failurePolicy: Ignore`, restores the backend and adds a namespace exclusion and a second replica.
3. **Expired certificates on a quiet cluster.** A small cluster has not been upgraded in over a year. One morning `kubectl` answers `x509: certificate has expired` and the nodes are `NotReady`. `kubeadm certs check-expiration` confirms it; renewal and restarting the control-plane static Pods restore service. A calendar reminder and an upgrade cadence are added.
4. **The game day.** A team schedules a game day: three faults injected into a staging cluster, one incident commander, one communicator, two operators. They find that nobody knew which team owned DNS, and write that down as the first action item.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

Linux (Ubuntu 24.04) with a three-node kind cluster (`c15-lab28-control-plane`, `c15-lab28-worker`, `c15-lab28-worker2`). Output is typical.

### 7.1 DNS: scaled to zero, then a broken Corefile

```bash
kubectl -n kube-system scale deploy coredns --replicas=0
kubectl -n brewbase exec deploy/orders-api -- nslookup kubernetes.default.svc.cluster.local
```

```text
;; connection timed out; no servers could be reached
command terminated with exit code 1
```

Scale it back to 2 and, if a bad Corefile is in the ConfigMap, the Pods crash:

```bash
kubectl -n kube-system scale deploy coredns --replicas=2
kubectl -n kube-system get pods -l k8s-app=kube-dns
kubectl -n kube-system logs deploy/coredns --tail=5
```

```text
coredns-xxxxx   0/1   CrashLoopBackOff   2 (20s ago)   40s
Listen: Unknown directive 'kubernetis'
```

The log names the exact bad directive. Restore the ConfigMap, `rollout restart`, and test the lookup again. Bisect the path if needed: `kubectl -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns`.

### 7.2 Admission: a webhook pointing at a deleted Service

```bash
kubectl get validatingwebhookconfigurations
kubectl -n brewbase run probe --image=docker.io/library/busybox:1.36 -- sleep 5
```

```text
Error from server (InternalError): Internal error occurred: failed calling webhook "policy-check.brewbase.dev": failed to call webhook: Post "https://policy-webhook.policy-system.svc:443/validate?timeout=5s": service "policy-webhook" not found
```

Read it left to right: which webhook (name), what it tried (the Service URL), why it failed (service not found). Then read its policy:

```bash
kubectl get validatingwebhookconfiguration policy-check.brewbase.dev -o jsonpath='{.webhooks[0].failurePolicy}{"\n"}{.webhooks[0].namespaceSelector}{"\n"}'
```

`Fail` with a selector that includes `brewbase` explains the block. Contain with `kubectl patch validatingwebhookconfiguration policy-check.brewbase.dev --type=json -p='[{"op":"replace","path":"/webhooks/0/failurePolicy","value":"Ignore"}]'` or delete it if its owner confirms it is obsolete, and write it down.

### 7.3 Admission: PSA and privileged agents

```bash
kubectl -n agents get ds node-agent
kubectl -n agents describe ds node-agent | grep -A2 FailedCreate
kubectl get ns agents --show-labels
```

```text
node-agent   2   0   0   0   0
Warning  FailedCreate  ...  Error creating: pods "node-agent-..." is forbidden: violates PodSecurity "restricted:latest": privileged (container "agent" must not set securityContext.privileged=true), ...
pod-security.kubernetes.io/enforce=restricted,...
```

`DESIRED 2, CURRENT 0` plus the label tells the story. Node agents need a `privileged` namespace: `kubectl label ns agents pod-security.kubernetes.io/enforce=privileged --overwrite`, then the DaemonSet creates its Pods without being touched.

### 7.4 RBAC: a missing binding

```bash
kubectl auth can-i patch deployments -n brewbase --as=system:serviceaccount:brewbase:ci-deployer
kubectl -n brewbase get rolebinding
```

`no`, and no binding for `ci-deployer`. Recreate it: `kubectl -n brewbase create rolebinding ci-deployer --role=deployer --serviceaccount=brewbase:ci-deployer`, and ask why it vanished (a GitOps prune, a clean-up script).

### 7.5 A node with a stopped kubelet

```bash
docker exec c15-lab28-worker2 systemctl stop kubelet
kubectl get nodes -w
```

```text
c15-lab28-worker2   Ready      <none>   30m   v1.37.0
c15-lab28-worker2   NotReady   <none>   31m   v1.37.0
```

After about 40 seconds the node is `NotReady`; `kubectl describe node c15-lab28-worker2` shows `Ready Unknown ... Kubelet stopped posting node status` and the unreachable taints. Fix: `docker exec c15-lab28-worker2 systemctl start kubelet`. On a real machine: `systemctl status kubelet` and `journalctl -u kubelet` to learn why it stopped (certificate, config, runtime).

## 8. Hands-on lab

**Lab C15-LAB28, Break the cluster: a bad Monday on the platform** (tier `local-k8s`, free, about 120 to 150 minutes, **broken start**). Folder: `labs/LAB28_Break_The_Cluster_A_Bad_Monday_On_The_Platform/`.

`setup.sh` creates a three-node kind cluster with a small Brewbase namespace and then injects five faults at once: CoreDNS scaled to zero with a broken Corefile, a validating admission webhook with `failurePolicy: Fail` that points at a deleted Service and blocks Pod creation in `brewbase`, the kubelet stopped on `worker2`, a CI ServiceAccount whose RoleBinding was deleted, and a `restricted` Pod Security label on a namespace whose privileged node agent cannot start. You act as incident commander and operator: scope the problem, decide the **priority order**, restore the platform one fault at a time, and write a **postmortem draft** (`~/c15-lab28/postmortem.md`) with summary, impact, timeline, causes, what went well or badly, and action items. `check.sh` fails after setup and passes when the health checks pass and the postmortem has its sections. `solution.sh` applies the reference fixes. The **SIM-K8S** simulation (coming on the website) offers DNS, policy, RBAC and admission diagnosis in the browser.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Chasing application Pods | The fault is in a shared platform layer | Check nodes, kube-system, DNS first |
| DNS test fails from a new Pod | The new Pod is blocked by the webhook | Test with `exec` into an existing Pod |
| Fixed CoreDNS but Pods still crash | Corefile still broken, or no restart | Restore the ConfigMap, `rollout restart deploy/coredns` |
| `kubectl delete` of the webhook is rejected | Webhook deployment blocks everything | The webhook configuration itself is not a Pod; it should be deletable; check RBAC |
| Node stays NotReady after `systemctl start kubelet` | Heartbeat takes a few seconds; or another fault | Wait 30 seconds; read `journalctl -u kubelet` |
| DaemonSet shows `0/2` after relabelling | Controller has not retried | Wait a minute or `kubectl rollout restart ds/node-agent` |
| RBAC fixed but CI still fails | Wrong namespace or subject namespace | Compare `can-i --as=system:serviceaccount:NS:SA` |
| Fixing in the wrong order wastes time | Faults depend on each other | Re-think the dependency chain (section 5.1) |
| Cannot reach the API server at all | Control plane or certificate fault | Work from the node with `crictl` and `journalctl` |
| No record of what you did | Not keeping a timeline | Keep a running log from minute one |

## 10. Best practices

- **Scope first**: one workload or many? What changed? Check the platform layers bottom-up when failures are broad.
- **Prioritise by dependency and impact**: DNS and CNI, then nodes, then admission, then access, then workloads, adjusting for customer harm.
- **Contain before curing** when users are affected, and record what you contained.
- **Change one thing at a time and verify** with the same evidence.
- **Give webhooks safe defaults**: exclude `kube-system` and their own namespace, run several replicas with a PDB, set sensible `timeoutSeconds`, and know their `failurePolicy`.
- **Keep node and control-plane access paths documented and tested**, including how to reach a node when the API server is down.
- **Monitor certificate expiry, DNS latency and errors, node conditions and add-on Pod health** (C15-L26, C25).
- **Use roles in an incident** (commander, operator, communicator), a timeline and a blameless postmortem (C22-L08).
- **Practise**: schedule game days so the first time you see these faults is not at 03:00.

## 11. Knowledge check

1. Several unrelated services report `Temporary failure in name resolution` at the same time. What do you check first, in order, and what single result would confirm the cause?
2. A new Pod cannot be created in one namespace: `failed calling webhook "x": ... service "y" not found`, while existing Pods are fine. Explain the cause, two ways to contain it, and two ways to prevent it.
3. A Pod on node A can reach another Pod's IP but not the Service IP. Which component do you suspect and how do you confirm?
4. `kubectl get nodes` shows a node `NotReady`. List four causes and the first command for each (on the node).
5. Explain how to tell a Pod Security Admission rejection from an RBAC denial from a webhook failure by reading the message.
6. After expired certificates, what are three symptoms, which command confirms the cause, and what is the repair?
7. What is `ndots:5` and how can it cause slow or failing lookups?
8. In a multi-fault incident with DNS down, a webhook blocking deployments, and a degraded node, which do you fix first and why? What should the incident commander do while the operators work?
9. Write the five headings of a short blameless postmortem and one example action item for the webhook scenario.

Answers are in `exercises/L28_answers.md`.

## 12. Practical assignment

Run the lab as a team of two (or alone, switching roles): one **commander and communicator**, one **operator**.

1. Before touching anything, the commander writes the scoping notes and the **priority order** with reasons.
2. The operator restores the five faults, reporting each finding and change aloud; the commander keeps the timeline and posts a status update after every fix (text is enough).
3. Write the postmortem draft (summary, impact, timeline, root causes, what went well and badly, action items with owners).
4. Propose three monitoring or policy changes that would have detected or prevented each fault earlier (for example an alert on CoreDNS replicas, a webhook exclusion, a CI check for RoleBindings).

Acceptance criteria: `check.sh` passes; the priority order puts the shared foundations first and gives a reason for each; the timeline has times, observations, actions and results; every root cause is stated precisely with the evidence; every action item has an owner and a date. Hints: `exercises/L28_hints.md`; reference solution: `exercises/L28_solution.md`.

## 13. Lesson summary

- Platform faults make many unrelated workloads fail together and show infrastructure-flavoured errors; scope, then check layers bottom-up.
- DNS: look at CoreDNS Pods, Corefile and the `kube-dns` EndpointSlice; `ndots:5`, policies and upstream resolvers cause the subtler cases.
- Network: bisect the path (Pod IP, same node, other node, Service IP, name); CNI Pods, MTU, kube-proxy and NetworkPolicy are the suspects.
- RBAC: read the 403, ask `can-i --as=system:serviceaccount:NS:SA`, restore exactly the missing binding.
- Admission: PSA labels block privileged agents; webhooks with `failurePolicy: Fail` and a dead backend block everything matching; contain with `Ignore` or removal and prevent with namespace exclusions and replicas.
- Nodes: conditions and the kubelet; `systemctl` and `journalctl` on the node (`docker exec` on kind); kubeadm certificates expire after one year; static Pod manifest errors break control-plane components.
- Prioritise by dependency and impact, contain before curing, use incident roles, keep a timeline and write a blameless postmortem. Next, C15-L29 begins GitOps, where many of these changes arrive through Git.

## 14. Further learning

- A visual guide on troubleshooting Kubernetes deployments (`learnk8s_troubleshooting`), https://learnkube.com/troubleshooting-deployments (LearnKube).
- Kubernetes documentation (`k8s_docs`): "Debugging DNS Resolution", "Troubleshooting kubeadm" and "Dynamic Admission Control", https://kubernetes.io/docs/home/ (Kubernetes project).
- Kubernetes Security Checklist (`k8s_security_checklist`): admission and Pod security items, https://kubernetes.io/docs/concepts/security/security-checklist/ (Kubernetes project).
- Optional: C22-L08 for incident management and postmortems, C04-L23 for network troubleshooting, and C15-L34 for certificate renewal.

---
id: C15-L34
course: C15
module: C15-M10
title: Upgrades, certificates and node maintenance
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L33, C15-L25]
environment: local-vm
cost: "Free. Reuses the three-VM kubeadm cluster from LAB33; public package repositories."
tools: ["kubeadm, kubelet, kubectl 1.36 to 1.37 from pkgs.k8s.io", "kubent or pluto (deprecated-API scanners)", "etcdctl (inside the etcd Pod)", "curl"]
diagrams: [C15-D26]
labs: [C15-LAB34]
deprecations: [DEP-45]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Upgrades, certificates and node maintenance

## 1. Lesson introduction

A Kubernetes minor version is supported for roughly a year. After that there are no security fixes, managed providers start charging extra or upgrade you without asking, and your add-ons stop supporting it. Every cluster you run therefore has a deadline, and the people who run clusters well treat the upgrade as a routine, rehearsed procedure rather than an event.

Two other deadlines hide inside every kubeadm cluster. The certificates that kubeadm created at `init` are valid for **one year**, and a cluster that is never upgraded stops working on the anniversary, usually at a bad hour, with errors about expired x509 certificates. And every node eventually needs maintenance (a kernel patch, a disk replacement) that must happen **without Brewbase customers noticing**.

This lesson teaches the routine: plan with the version skew policy, release notes and a deprecated-API scan; upgrade the control plane and then each node, one at a time, while a load loop proves nobody is failing; check and renew certificates; take an etcd snapshot first; and write it all down as a runbook that someone else can follow at 3 a.m.

**The problem this lesson solves:** unplanned upgrades, surprise certificate expiry and maintenance that causes downtime.

## 2. Prerequisites

- C15-L33: the kubeadm cluster you built (three VMs). This lesson upgrades it by one minor version, from 1.36 to 1.37.
- C15-L25: PodDisruptionBudgets and the eviction API, which make draining safe.
- C15-L12 (Services) and C15-L06 (Deployments): you need rolling updates and endpoints to reason about zero downtime.

**Self-check:**

1. What does `kubectl drain` do to the Pods on a node? (It cordons the node, then evicts Pods through the eviction API so controllers recreate them elsewhere, respecting PodDisruptionBudgets.)
2. What does a PDB with `minAvailable: 2` do to a drain of a node holding two of three replicas? (The eviction of the second Pod is refused until a replacement is ready elsewhere, so the drain waits.)
3. Where do the control-plane components of a kubeadm cluster run? (As static Pods defined in `/etc/kubernetes/manifests` on the control-plane node.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Plan an upgrade using the version skew policy, release notes and a deprecated-API scan.
2. Upgrade a kubeadm cluster by one minor version (control plane first, then nodes one at a time) without application downtime.
3. Check and renew control-plane certificates and rotate kubelet certificates.
4. Write an upgrade runbook with pre-checks, rollback limits and verification steps.

## 4. Conceptual explanation

### 4.1 The version skew policy

Kubernetes components talk to each other across versions, but only within limits. The limits, taken from the project's version skew policy (check the current page before an upgrade), are:

| Component | Allowed relative to the newest `kube-apiserver` |
|---|---|
| `kube-apiserver` instances in an HA cluster | Within **one** minor of each other |
| `kube-controller-manager`, `kube-scheduler`, cloud-controller-manager | Not newer than the API server; may be **one** minor older |
| `kubelet` | Not newer than the API server; may be up to **three** minors older |
| `kube-proxy` | Not newer than the API server; up to **three** minors older (and within three of the kubelet on the same node) |
| `kubectl` | Within **one** minor, older or newer |

Two consequences shape every upgrade:

- **Control plane first, always.** The API server is upgraded before anything that talks to it, because newer kubelets are not allowed.
- **One minor at a time.** You may not go from 1.35 to 1.37 in one step; kubeadm refuses, and the API server's stored data and API versions are only tested for sequential minors. The path from 1.34 to 1.37 is three upgrades.

The "three minors" allowance for kubelets exists so that you can upgrade the control plane promptly and nodes later, but nodes that sit three minors behind must be upgraded *before* the next control-plane upgrade. Treat it as slack in the schedule, not as a place to live.

### 4.2 Reading release notes and deprecations

Before every upgrade, read three things for each minor you cross:

1. The **release notes** for the minor, especially the *Urgent Upgrade Notes* and *Deprecation* sections.
2. The Kubernetes **deprecated API migration guide**, which lists API versions removed in each release (for example, which `v1beta1` kinds disappear).
3. The release notes of every **add-on** you run (CNI, ingress or Gateway controller, cert-manager, metrics-server, the CSI driver, operators) for the Kubernetes versions they support.

An API version that has been removed returns a 404, so any manifest, Helm chart, operator or script still using it breaks, often silently in a pipeline that applies it. Find users of deprecated APIs in two ways:

- **Ask the API server.** It counts requests to deprecated APIs: `kubectl get --raw /metrics | grep apiserver_requested_deprecated_apis`. Each series names the group, version, resource and the release in which it is removed. This shows who is *actually calling* a deprecated API now.
- **Scan manifests and releases.** **kubent** (kube-no-trouble) inspects live objects and Helm release data for APIs removed in a target version; **pluto** scans files, Helm charts and releases. Both take the target version: for example `kubent --target-version 1.37.0`. Use both in CI against your GitOps repository, not only against the running cluster, so removals are found before the cluster is upgraded.

Findings are not all equal. A removed API in a Helm chart you control is a pull request. A removed API used by a vendor operator means upgrading the operator first. A removed API only referenced in an old stored revision (a Helm release history entry) may be harmless but should be understood.

### 4.3 The upgrade plan and `kubeadm upgrade plan`

An upgrade has a fixed order for a kubeadm cluster:

1. **Prepare**: read notes, scan APIs, check add-on compatibility, snapshot etcd, confirm PDBs and spare capacity, announce the window.
2. **Upgrade the first control-plane node**: new repository, new kubeadm, `kubeadm upgrade plan`, `kubeadm upgrade apply`, then upgrade its kubelet and kubectl.
3. **Upgrade other control-plane nodes** (HA clusters): `kubeadm upgrade node`.
4. **Upgrade workers one at a time**: drain, upgrade kubeadm, `kubeadm upgrade node`, upgrade kubelet and kubectl, restart kubelet, uncordon.
5. **Upgrade add-ons** (CNI, CoreDNS if not handled by kubeadm, metrics-server, ingress/Gateway controller).
6. **Verify** and record.

**The package repository is per minor** (DEP-45: the legacy `apt.kubernetes.io` and `yum.kubernetes.io` repositories no longer exist). To move from 1.36 to 1.37 on Ubuntu, edit `/etc/apt/sources.list.d/kubernetes.list` so the URL ends in `v1.37/deb/`, then `apt-get update`. Find the target patch with `apt-cache madison kubeadm`. The packages are held (`apt-mark hold`); you `unhold`, install the new version, and `hold` again, so nothing upgrades by accident.

```bash
# on the first control-plane node
sudo sed -i 's#/v1.36/#/v1.37/#' /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update
apt-cache madison kubeadm | head -n 3
sudo apt-mark unhold kubeadm && sudo apt-get install -y kubeadm='1.37.1-*' && sudo apt-mark hold kubeadm
kubeadm version -o short
sudo kubeadm upgrade plan
sudo kubeadm upgrade apply v1.37.1
```

`kubeadm upgrade plan` shows the versions available, checks that the current cluster can be upgraded, lists which component versions change, and warns about manual steps (for example, add-ons it does not manage). `kubeadm upgrade apply`:

- runs preflight checks and verifies the target is exactly one minor ahead;
- backs up the current static Pod manifests and etcd data directory to `/etc/kubernetes/tmp/` (the directories named `kubeadm-backup-manifests-*` and `kubeadm-backup-etcd-*`);
- rewrites the static Pod manifests one component at a time with the new image tags (etcd, API server, controller manager, scheduler), waiting for each Pod to become healthy, with a rollback of its own if the new Pod does not come up;
- upgrades the CoreDNS and kube-proxy add-ons;
- **renews the cluster's certificates** (unless `--certificate-renewal=false`), which is why a cluster upgraded at least once a year never hits certificate expiry.

The API server is briefly unavailable while its Pod is replaced on a single control-plane node: workloads keep running (kubelets and kube-proxy work from cached state), but you cannot create or change objects for a short time. On HA clusters behind a load balancer the other API servers serve in the meantime.

### 4.4 Draining and upgrading nodes

`kubeadm upgrade apply` upgrades the control-plane *components*, not the kubelet. The kubelet is a package on each node, so it is upgraded separately: first drain the node, then upgrade packages, restart, and bring the node back.

```bash
# from a machine with admin kubectl
kubectl drain worker1 --ignore-daemonsets --delete-emptydir-data
# on worker1
sudo sed -i 's#/v1.36/#/v1.37/#' /etc/apt/sources.list.d/kubernetes.list && sudo apt-get update
sudo apt-mark unhold kubeadm kubelet kubectl
sudo apt-get install -y kubeadm='1.37.1-*' kubelet='1.37.1-*' kubectl='1.37.1-*'
sudo apt-mark hold kubeadm kubelet kubectl
sudo kubeadm upgrade node
sudo systemctl daemon-reload && sudo systemctl restart kubelet
# back on the admin machine
kubectl uncordon worker1
kubectl get nodes
```

`kubectl drain` first **cordons** the node (marks it unschedulable) and then **evicts** each Pod through the Eviction API. Eviction respects **PodDisruptionBudgets**: if evicting a Pod would drop an application below its `minAvailable` (or above `maxUnavailable`), the API server answers 429 and the drain retries until it is safe. The flags matter: `--ignore-daemonsets` (DaemonSet Pods cannot be evicted meaningfully), `--delete-emptydir-data` (Pods using `emptyDir` lose that data), and `--timeout` to stop waiting. A drain that never finishes usually means a PDB that can never be satisfied (one replica with `minAvailable: 1`) or a Pod without a controller (a bare Pod is deleted, not recreated; use `--force` only knowingly).

**Why zero downtime works.** With three Brewbase replicas and `minAvailable: 2`, draining a node evicts one Pod at a time; the Deployment creates a replacement on another node, its readiness probe passes, the EndpointSlice adds it, and only then can the next eviction proceed. kube-proxy on every node updates Service rules from EndpointSlices, so a client connecting through any node's NodePort or a ClusterIP is always routed to a Ready Pod. Zero downtime is a property of **the application's PDB, probes and replica count**, not of kubeadm. A single-replica workload will have downtime however carefully you drain.

```mermaid
%% C15-D26 Minor-version upgrade sequence for a kubeadm cluster
%% Used in: C15-L34. Alt text: A sequence from the operator through preparation, the first control plane node upgrade with kubeadm apply, then for each worker a drain, package upgrade, kubeadm upgrade node, kubelet restart and uncordon, followed by add-on upgrades and verification while a load loop runs.
sequenceDiagram
  participant Op as Operator
  participant CP as Control plane node
  participant API as API server / PDBs
  participant W as Worker node (one at a time)
  participant L as Load loop (Brewbase)
  Op->>CP: scan deprecated APIs, read notes, etcd snapshot
  Op->>L: start load loop (records any failure)
  Op->>CP: switch repo to v1.37, install kubeadm
  Op->>CP: kubeadm upgrade plan, then apply v1.37.x
  CP-->>CP: static pods replaced one by one, certs renewed
  Op->>CP: upgrade kubelet + kubectl, restart kubelet
  loop each worker
    Op->>API: kubectl drain worker (cordon + evict)
    API-->>W: evict pods; PDB refuses if availability would drop
    Op->>W: upgrade kubeadm, kubeadm upgrade node, kubelet + kubectl
    Op->>W: systemctl restart kubelet
    Op->>API: kubectl uncordon worker
  end
  Op->>CP: upgrade CNI, CoreDNS check, metrics-server
  Op->>L: stop loop: zero failed requests
  Op->>CP: verify versions, certificates, runbook updated
```

*Figure 34.1: The upgrade order: control plane first, workers one by one with drain and uncordon, add-ons, then verification while a load loop watches for failures.*

How to read the figure:

1. Preparation happens before any change: deprecated-API scan, release notes, an etcd snapshot (the only way back), and a load loop that records any failed request.
2. The control plane goes first. The new kubeadm plans and applies the upgrade; static Pods are replaced one at a time; certificates are renewed.
3. The kubelet and kubectl on the control-plane node are upgraded and the kubelet restarted.
4. Each worker is handled alone: drain (PDBs protect availability), package upgrade, `kubeadm upgrade node`, kubelet restart, uncordon.
5. Add-ons are upgraded according to their own documentation; then everything is verified.
6. The load loop result closes the loop: zero failures proves the zero-downtime claim.

*Alt text: Operator prepares, upgrades the control plane with kubeadm, then drains, upgrades and uncordons each worker in turn while a load loop runs, then upgrades add-ons and verifies.*

### 4.5 Add-on upgrades

kubeadm upgrades CoreDNS and kube-proxy. It does **not** upgrade the CNI, the metrics server, Gateway or ingress controllers, CSI drivers, operators or anything you installed with Helm or from manifests. Each of those has its own compatibility matrix with Kubernetes minors. Practical rules:

- Before the control-plane upgrade, confirm each add-on supports the **target** minor; upgrade the add-on first if it does not.
- Upgrade the CNI after the control plane (and before or while draining nodes) following its own procedure; a CNI is a DaemonSet and restarts node by node.
- Helm-managed add-ons: `helm repo update`, read the chart's upgrade notes, `helm diff upgrade` if you have the plugin, then `helm upgrade`. Remember Helm does **not** upgrade CRDs inside `crds/` (lesson C15-L32), so apply CRD updates separately.
- In a GitOps setup (C15-L29 and C15-L30) the add-on versions live in Git, so an add-on upgrade is a pull request; keep them in a separate Application or Kustomization so you can upgrade them independently.

### 4.6 Control-plane certificates

kubeadm issues certificates for the API server, its kubelet client, the front proxy, etcd (server, peer, health check and API-server client) and the kubeconfig files `admin.conf`, `controller-manager.conf`, `scheduler.conf` (and the embedded `super-admin.conf`). All leaf certificates last **one year**; the CAs (cluster, etcd, front-proxy) last ten years. The service-account signing key does not expire.

```bash
sudo kubeadm certs check-expiration
```

```text
CERTIFICATE                EXPIRES                  RESIDUAL TIME   CERTIFICATE AUTHORITY   EXTERNALLY MANAGED
admin.conf                 Nov 16, 2027 09:12 UTC   364d            ca                      no
apiserver                  Nov 16, 2027 09:12 UTC   364d            ca                      no
...
CERTIFICATE AUTHORITY   EXPIRES                  RESIDUAL TIME   EXTERNALLY MANAGED
ca                      Nov 14, 2036 09:12 UTC   9y              no
```

The numbers above are illustrative. Three ways to renew:

1. **Upgrade the cluster.** `kubeadm upgrade apply` and `kubeadm upgrade node` renew certificates automatically. A cluster upgraded every few months never expires.
2. **Renew explicitly:** `sudo kubeadm certs renew all` (or one name, such as `apiserver`) on **each control-plane node**. This rewrites the certificate files and kubeconfigs but does **not** restart the control-plane Pods, so the old certificates stay in memory. Restart them: move the manifests out of `/etc/kubernetes/manifests`, wait for the Pods to stop, and move them back (or `crictl stop` the containers; the kubelet recreates them). Then copy the new `admin.conf` to your `~/.kube/config`.
3. **Use an external CA**: certificates are "externally managed" and kubeadm will not renew them.

If `admin.conf` has already expired you cannot use `kubectl`, but you can run kubeadm commands on the node: the control-plane node also has `super-admin.conf` (a break-glass credential) from Kubernetes 1.29 on. Renewal does **not** touch the CAs; replacing a CA is a separate, larger procedure.

**Kubelet certificates.** Each kubelet holds a *client* certificate (to talk to the API server) and, optionally, a *serving* certificate (for the API server to talk to the kubelet, for `kubectl logs` and `exec`).

- **Client certificate rotation** is enabled in kubeadm clusters (`rotateCertificates: true`): the kubelet requests a new certificate from the CSR API before expiry, and the controller manager approves and signs it. The control plane's CA key is needed for that signing.
- **Serving certificate.** By default the kubelet generates a *self-signed* serving certificate that the API server does not verify. Setting `serverTLSBootstrap: true` in the `KubeletConfiguration` makes the kubelet request a properly signed serving certificate through a CSR of type `kubernetes.io/kubelet-serving`. These CSRs are **not auto-approved** for security reasons: an operator (or an approver controller) must run `kubectl get csr` and `kubectl certificate approve <name>`. Pending CSRs are a common cause of `kubectl logs` failing with x509 errors after enabling this. Adopt it deliberately, with an approval process.

### 4.7 Rollback, downgrades and the etcd snapshot

**Downgrades are not supported.** A new minor version may write data to etcd in a newer format (for example new API fields or storage versions) that an older API server cannot read. Rolling forward is the only supported direction. That is why the *plan* matters more than the rollback:

- Take an **etcd snapshot** before the upgrade (command in the lab and in lesson C15-L35). It is the safety net for "the control plane will not start after the upgrade": restore the snapshot with the *old* binaries.
- kubeadm keeps backups of the old static Pod manifests and etcd data directory under `/etc/kubernetes/tmp/` for the upgrade it just performed; it also rolls the *current component* back automatically if the new Pod does not become healthy during `upgrade apply`.
- Rolling back **nodes** is easier: you can reinstall the old kubelet on a worker (kubelets may be older than the API server) but you should treat that as a workaround, not a plan.
- For stateless workloads the practical fix is "build a new cluster at the old version and cut over with GitOps", which is why the GitOps repository and a cluster-build runbook are part of upgrade readiness.

### 4.8 Managed clusters and support windows (preview)

Managed services (EKS, AKS, GKE) upgrade the control plane for you, but you still decide *when*, and you still own node upgrades, add-ons and deprecated-API fixes. They also enforce **support windows**: for example, EKS supports a version for 14 months of standard support and then 12 months of extended support at an additional per-cluster-hour charge, and then upgrades the control plane for you whether you are ready or not. Lesson C15-L36 compares the providers; the point for this lesson is that "we will upgrade later" has a price and a deadline everywhere.

### 4.9 Writing an upgrade runbook

A runbook turns the above into steps another engineer can follow. A good one has these parts:

1. **Scope and window**: current and target version, nodes, expected impact, who approves, communication plan.
2. **Pre-checks** (each with a command and an expected result): all nodes Ready; no Pods in unexpected states; etcd healthy and snapshot taken and verified; backups of manifests; PDBs present for production workloads and satisfiable with a node missing; spare capacity for one node's Pods; deprecated-API scan clean; add-on compatibility confirmed; certificates valid for longer than the window; the new package version visible in the repository.
3. **Steps**, in order, copy-pasteable, with the node each runs on.
4. **Verification** after each node and at the end: `kubectl get nodes`, version columns, `kubectl get pods -A` for non-Running, application smoke test, the load loop result, `kubeadm certs check-expiration`.
5. **Rollback limits**: what you can undo (a single node's kubelet; the next node not yet started) and what you cannot (the control-plane minor), the snapshot location, and the decision point at which you stop and call for help.
6. **After**: record versions and date, update the schedule for the next minor, file follow-ups.

## 5. Architecture and working principles

### 5.1 Why the order is control plane, then nodes

The API server is the only component that reads and writes etcd and the only one every other component calls. Upgrading it first guarantees that every other component sees the *same or an older* API than itself, which is exactly the compatibility the skew policy tests. A kubelet newer than its API server may send fields the server does not understand. The same logic explains why you upgrade controller manager and scheduler (which are only allowed to be one minor *older* than the API server) right after it, and why `kubeadm upgrade apply` does all control-plane components together.

### 5.2 What `kubeadm upgrade node` does on a worker

It does not touch Pods. It downloads the cluster's `kubelet-config` ConfigMap and writes the node's `/var/lib/kubelet/config.yaml`, renews the kubelet's kubeconfig if needed, and on control-plane nodes also replaces the static Pod manifests. The kubelet *binary* comes from the package you just installed; restarting the service makes it use both. Before the restart the kubelet is still the old version, which is allowed because kubelets may be older than the API server.

### 5.3 How the load loop sees the world

The lab's loop sends a request to Brewbase every 200 ms to any reachable node's NodePort and logs success or failure. During a drain, requests keep succeeding because EndpointSlices are updated before Pods stop (the Pod receives SIGTERM and its readiness is removed while it finishes in-flight requests; this is why a `preStop` sleep and `terminationGracePeriodSeconds` matter for real services). The loop tries other nodes when one is unreachable, which models a load balancer with health checks.

## 6. Real-world engineering examples

These are illustrative scenarios, not claims about named companies.

**Example 1: the anniversary outage.** A cluster built a year ago and never upgraded starts rejecting every request at 02:14. The API server certificate expired. The on-call engineer runs `kubeadm certs renew all`, restarts the static Pods and replaces `admin.conf`. The postmortem adds a monitoring alert on certificate expiry (days remaining) and a quarterly upgrade cadence.

**Example 2: the removed API.** A Helm chart still uses `policy/v1beta1` `PodDisruptionBudget`; the target minor removed it. The scan found it in CI two weeks before the window, the chart was bumped, and the upgrade day was uneventful.

**Example 3: the drain that never finishes.** A drain hangs on a Deployment with one replica and a PDB `minAvailable: 1`. The PDB can never be satisfied while that Pod is evicted. The team changes the PDB for that service after raising replicas to two; "we scaled it to two for the maintenance window" becomes a standing rule.

**Example 4: version drift.** Over two years a cluster's kubelets drift: some at n-1, a forgotten pool at n-3. The control-plane upgrade is blocked because the old pool would be four minors behind. A catch-up plan upgrades that pool first, which could have been a five-minute routine each quarter.

## 7. Technical demonstration

Commands run on the LAB33 cluster (`cp1`, `worker1`, `worker2`, Kubernetes 1.36.5). Outputs show shape only.

**Step 1: scan for deprecated APIs.**

```bash
kubectl get --raw /metrics | grep apiserver_requested_deprecated_apis | head
kubent --target-version 1.37.0      # live objects and Helm releases
pluto detect-files -d ./manifests --target-versions k8s=v1.37.0
```

```text
(no deprecated API versions found)    # the expected result for the lab cluster
```

**Step 2: snapshot etcd** (the helper script runs `etcdctl` inside the etcd Pod).

```bash
sudo ./files/etcd-snapshot.sh /var/backups/etcd-pre-upgrade.db
```

```text
Snapshot saved to /var/backups/etcd-pre-upgrade.db (verified: hash, revision, total keys)
```

**Step 3: start the load loop** from your host, in its own terminal: `./files/load-loop.sh 192.168.56.11 192.168.56.12 192.168.56.13`.

**Step 4: upgrade `cp1`** with the commands of section 4.3, then its kubelet and kubectl. Check: `kubectl get nodes` shows `cp1 v1.37.1` and workers `v1.36.5`; `kubectl -n kube-system get pods` shows control-plane Pods with new tags.

**Step 5: upgrade each worker** with the commands of section 4.4. While `worker1` drains, watch `kubectl get pods -n brewbase -o wide -w` and the load loop counter.

**Step 6: certificates.**

```bash
sudo kubeadm certs check-expiration     # leaf certs were renewed by 'upgrade apply': about 364 days remain
sudo kubeadm certs renew apiserver      # an explicit single renewal, then restart that static Pod
```

**Step 7: verify** `kubectl get nodes -o wide`, run `./check.sh`, and stop the load loop (Ctrl+C prints totals).

## 8. Hands-on lab

**Lab C15-LAB34: Upgrade the kubeadm cluster with Brewbase running** (`labs/LAB34_Upgrade_The_Kubeadm_Cluster_With_Brewbase_Running/`, tier `local-vm`, free, 2 to 3 hours, **partial automation**).

You scan the LAB33 cluster for deprecated APIs, deploy a Brewbase stand-in with a PodDisruptionBudget, take an etcd snapshot, start a load loop, upgrade the cluster from 1.36 to 1.37 node by node, check and renew certificates and write a runbook. Success: all nodes report 1.37.x, the load loop shows no failed requests and a runbook is submitted. The scripts for each step (`files/*.sh`, `check.sh`) are runnable on the VMs; the lab is `partial` because it needs the hypervisor-built cluster from LAB33.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `kubeadm upgrade plan`: no upgrade available | Repository still points at the old minor | Edit `kubernetes.list` to the new minor; `apt-get update`; `apt-cache madison kubeadm` |
| `kubeadm upgrade apply` refuses: skipping minor versions | Target is more than one minor ahead | Upgrade through each minor |
| Package installs but `kubeadm version` is old | `apt-mark hold` blocked the upgrade | `apt-mark unhold`, install, `hold` again |
| Drain hangs | PDB cannot be satisfied; Pod without controller | Raise replicas or relax the PDB; handle bare Pods; use `--timeout` |
| Node `Ready,SchedulingDisabled` forever | Forgot `kubectl uncordon` | Uncordon |
| Node `NotReady` after upgrade | kubelet not restarted, config mismatch, CNI not updated | `journalctl -u kubelet -e`; `systemctl restart kubelet` |
| `kubectl` fails with x509 expired | Certificates expired | `kubeadm certs renew all`, restart static Pods, replace `~/.kube/config` |
| `kubectl logs` fails with x509 after `serverTLSBootstrap` | Pending kubelet-serving CSRs | `kubectl get csr`; approve after review |
| Control plane down after upgrade | New components failed | `crictl ps -a`, `crictl logs`; restore manifests from `/etc/kubernetes/tmp/kubeadm-backup-manifests-*`; as last resort restore the etcd snapshot (C15-L35) |
| Add-on crash-loops after the upgrade | Add-on does not support the new minor or uses a removed API | Read its release notes; upgrade the add-on |

## 10. Best practices

- Upgrade **regularly** (every minor or every second minor), never leaving a cluster on a version near its end of support.
- Never skip a minor; never rely on downgrading; **snapshot etcd first** and verify the snapshot.
- Scan for deprecated APIs in CI against Git as well as against the cluster.
- Give every production workload **at least two replicas, a PDB, readiness probes and a graceful shutdown**; otherwise maintenance is downtime.
- Upgrade one node at a time and verify after each; script the commands.
- Monitor **certificate expiry** (days remaining) and alert well before it; let upgrades renew certificates.
- Hold Kubernetes packages; change repositories deliberately.
- Keep add-ons within the supported matrix of the *target* version before you upgrade.
- Write and rehearse the runbook in a non-production cluster first; update it after every run.
- Keep spare capacity for draining one node at a time.

## 11. Knowledge check

1. A cluster is at 1.34. List the upgrade steps to reach 1.37 and say why you cannot go directly.
2. According to the skew policy, may a 1.37 API server have 1.34 kubelets? May a 1.36 kubelet talk to a 1.35 API server?
3. What command shows who is currently calling deprecated APIs, and which tools find removed APIs in manifests and Helm releases?
4. What does `kubeadm upgrade apply` back up, and what else does it do besides replacing the control-plane Pods?
5. List the exact ordered commands to upgrade one worker, from the admin machine and on the worker.
6. A drain of `worker1` has been waiting for ten minutes. Name two possible causes and how you check each.
7. Why does a Deployment with three replicas and `minAvailable: 2` allow zero-downtime maintenance, and what would break it?
8. When do kubeadm's certificates expire, and name three ways they get renewed.
9. After `kubeadm certs renew all` the API server still presents the old certificate. Why, and what do you do?
10. What changes when you set `serverTLSBootstrap: true`, and what operational task does it create?
11. Why are downgrades unsupported, and what is the safety net?
12. List the sections of a good upgrade runbook and give one pre-check and one rollback limit.

Answers are in `exercises/L34_answers.md`.

## 12. Practical assignment

**Brief.** Prepare the next upgrade (1.37 to 1.38 when it is released) as a reviewed document, and prove parts of it on the lab cluster.

1. Write `RUNBOOK_upgrade_1.37_to_1.38.md` with the six sections of 4.9 for the LAB33 cluster. Use placeholders for versions that do not exist yet; include actual commands.
2. Include a **skew table** specific to your cluster: for each component and node, current version, target version, and the allowed range at each stage of the upgrade.
3. Demonstrate three pre-checks on the real cluster with evidence: PDB coverage (`kubectl get pdb -A` and a note on workloads without one), certificate residual time, and an etcd snapshot verified with `etcdutl snapshot status`.
4. Perform a **certificate renewal drill** on `cp1`: renew `apiserver` only, restart its static Pod, show the new expiry with `openssl x509 -enddate -noout -in /etc/kubernetes/pki/apiserver.crt`, and confirm `kubectl get nodes` still works.
5. Add an **alert specification** (as a PromQL expression or description) for certificate expiry within 30 days and for nodes more than one minor behind the API server.

**Acceptance criteria**

- The runbook has all six sections with copy-pasteable commands and states that downgrades are unsupported and the snapshot is the safety net.
- The skew table is correct for the policy in 4.1.
- Evidence for three pre-checks and the certificate drill is attached.
- The alert specification names the metric or command used (for example `apiserver_client_certificate_expiration_seconds` and `kube_node_info` kubelet version).

Hints: `exercises/L34_hints.md`. Reference solution: `exercises/L34_solution.md`.

## 13. Lesson summary

- Skew policy: control plane first; controller manager and scheduler may be one minor older; kubelets and kube-proxy up to three; kubectl within one; one minor at a time.
- Read release notes and scan for removed APIs (API server metrics, kubent, pluto) before every upgrade.
- kubeadm upgrade: switch the pkgs.k8s.io repository, `kubeadm upgrade plan` and `apply` on the first control plane, `upgrade node` elsewhere, drain and upgrade each worker, uncordon.
- Zero downtime comes from replicas, PDBs, probes and graceful shutdown.
- Certificates last a year; upgrades renew them; `kubeadm certs check-expiration` and `renew` handle the rest, followed by restarting static Pods; kubelet serving CSRs need approval when `serverTLSBootstrap` is on.
- No downgrades: snapshot etcd first; have a runbook with rollback limits.
- Managed clusters add support windows and extra costs for staying behind.

## 14. Further learning

Optional, free resources:

- **Kubernetes documentation** (Kubernetes project, CNCF): https://kubernetes.io/docs/home/ . Read "Upgrading kubeadm clusters", "Certificate management with kubeadm" and the version skew policy.
- **Kubernetes Failure Stories** (community): https://k8s.af/ . Several upgrade and certificate-expiry incidents.
- **Kubernetes The Hard Way** (Kelsey Hightower): https://github.com/kelseyhightower/kubernetes-the-hard-way . Shows every certificate this lesson renews.

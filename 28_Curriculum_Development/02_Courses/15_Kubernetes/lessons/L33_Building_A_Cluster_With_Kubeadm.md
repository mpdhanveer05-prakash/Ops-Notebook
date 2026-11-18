---
id: C15-L33
course: C15
module: C15-M10
title: Building a cluster with kubeadm
level: advanced
type: hands-on
estimated_minutes: 180
prerequisites: [C15-L28]
environment: local-vm
cost: "Free. Three Ubuntu Server 24.04 VMs on your own machine (2 vCPU and 2 to 4 GB RAM each); public package repositories."
tools: ["Ubuntu Server 24.04 LTS x3 (Multipass, VirtualBox or Hyper-V)", "containerd 2.x", "kubeadm, kubelet, kubectl 1.36 from pkgs.k8s.io", "Calico or Cilium", "bash"]
diagrams: [C15-D25]
labs: [C15-LAB33]
deprecations: [DEP-45, DEP-46, DEP-06, DEP-50, DEP-49]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Building a cluster with kubeadm

## 1. Lesson introduction

For thirty-two lessons the cluster was a gift: `kind create cluster` produced one, and when it broke you deleted it. Real platform engineers inherit clusters whose control plane runs on machines somebody built, whose certificates expire on a specific date, and whose upgrade is a task on the on-call calendar. When the API server stops answering, nothing in `kubectl` helps; you need a shell on the control-plane node and a clear picture of what is running there.

The way to get that picture is to build a cluster yourself, one component at a time. **kubeadm** is the official tool for that: it takes three prepared Linux machines and turns them into a conformant cluster, using the same static Pods, certificates and bootstrap tokens that production clusters use. It is also the foundation of many installers and of the CKA exam, so understanding what it does pays off even if you will later use managed Kubernetes.

In this lesson you prepare nodes correctly (the part that causes most failed installs), install containerd 2.x and the Kubernetes packages from the current repository, write a kubeadm configuration file, bootstrap a control plane, join workers, install a network plugin, and verify the cluster with smoke tests. You also learn how a highly available control plane differs and what the load balancer in front of the API server must do.

**The problem this lesson solves:** you cannot operate, upgrade or repair what you have never built, and "it worked on kind" does not prepare you for kernel settings, cgroup drivers and certificate files on a real node.

## 2. Prerequisites

- C15-L28: troubleshooting at the node level (kubelet logs, `crictl`), which you will use when an install step fails.
- [C02-L11](../../02_Linux_Administration/lessons/) and [C02-L16](../../02_Linux_Administration/lessons/): systemd services, `journalctl`, packages and apt repositories.
- C15-L02: the control-plane and node components and what each does.
- Three VMs as described in the environment section. If you have 8 GB of RAM, run one control plane and one worker (two VMs); the third VM is needed only for the "two workers" success criterion.

**Self-check:**

1. Which component on a node starts and supervises Pods? (The kubelet, using a container runtime through the CRI.)
2. What does `systemctl status kubelet` showing "activating (auto-restart)" before `kubeadm init` suggest? (Normal: the kubelet waits for its configuration, which kubeadm writes.)
3. What is a static Pod? (A Pod the kubelet runs directly from a manifest file on disk, without the API server's involvement.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Prepare Linux nodes for Kubernetes: cgroup v2, swap policy, kernel modules, sysctls, and containerd 2.x with the systemd cgroup driver.
2. Install kubeadm, kubelet and kubectl from pkgs.k8s.io and bootstrap a control plane and workers with a kubeadm configuration file.
3. Install a CNI and verify the cluster with conformance-style smoke tests.
4. Compare stacked and external etcd high-availability topologies and the load balancer the API server needs.

## 4. Conceptual explanation

### 4.1 What kubeadm does and does not do

kubeadm automates the *bootstrap*: it creates the certificate authority and certificates, writes kubeconfig files, writes static Pod manifests for the control-plane components, starts a single-member etcd (or joins one), installs CoreDNS and kube-proxy, and creates bootstrap tokens so other nodes can join. It does **not** provision machines, install a container runtime, install a network plugin, set up storage or an ingress/Gateway controller, or manage the cluster's life afterward beyond upgrades and certificate renewal. Those remain your tasks, which is why this lesson has a section for each.

### 4.2 Node prerequisites

Every machine (control plane and worker) must satisfy these before kubeadm runs. kubeadm's `preflight` checks catch many, but understanding them lets you fix them quickly.

| Requirement | Why | How to check or set |
|---|---|---|
| Unique hostname, MAC address and `product_uuid` per node | The node identity and some network plugins rely on them; cloned VMs often share them | `hostname`, `ip link`, `sudo cat /sys/class/dmi/id/product_uuid` |
| Full connectivity between nodes; required ports open | Components talk over fixed ports | Control plane: 6443 (API server), 2379-2380 (etcd), 10250 (kubelet), 10257 (controller manager), 10259 (scheduler). Workers: 10250 (kubelet), 10256 (kube-proxy health), 30000-32767 (NodePort Services) |
| **cgroup v2** | Kubernetes has deprecated cgroup v1 (DEP-06): the kubelet refuses to run on cgroup v1 by default from v1.35 and removal is planned later | `stat -fc %T /sys/fs/cgroup` prints `cgroup2fs` on v2. Ubuntu 24.04 uses v2 by default |
| **Swap policy** | By default the kubelet will not start on a node with swap enabled (`failSwapOn: true`). Swap support exists (`memorySwap.swapBehavior`, default `NoSwap`) but is an advanced, explicit choice | `swapon --show`; `sudo swapoff -a` and remove the swap line from `/etc/fstab` |
| Kernel modules `overlay` and `br_netfilter` | `overlay` is the container filesystem; `br_netfilter` makes bridged Pod traffic visible to packet filtering | `lsmod`; persist in `/etc/modules-load.d/k8s.conf` |
| `net.ipv4.ip_forward = 1` | The node must route packets between Pods and the network | `sysctl net.ipv4.ip_forward`; persist in `/etc/sysctl.d/k8s.conf` |
| `net.bridge.bridge-nf-call-iptables = 1` (and `-ip6tables`) | Bridged traffic must pass through iptables/nftables rules that Services use | Same file, after loading `br_netfilter` |
| A container runtime with CRI support | The kubelet cannot run containers itself | containerd, section 4.3 |
| Time synchronisation | Certificates have validity periods and etcd is sensitive to clock skew | `timedatectl status` shows `System clock synchronized: yes` |
| Unique, stable IP address for the control plane | The API server certificate and every kubeconfig embed it | Use a static address or DHCP reservation |

Network design decision: the **Pod CIDR** (for example `10.244.0.0/16`) and **Service CIDR** (default `10.96.0.0/12`) must not overlap each other or the VM network. A VirtualBox host-only network commonly uses `192.168.56.0/24`; the defaults above do not overlap it. Choose the Pod CIDR before `kubeadm init`; changing it later is painful.

### 4.2.1 What changed

Older guides tell you to `apt-get install docker.io`, use `k8s.gcr.io` images, add the repository `apt.kubernetes.io` and set `cgroup-driver=cgroupfs`. All of that is obsolete: dockershim was removed in 1.24, `k8s.gcr.io` was frozen in April 2023 in favour of `registry.k8s.io` (DEP-46), and the legacy `apt.kubernetes.io` and `yum.kubernetes.io` repositories were removed in March 2024 in favour of `pkgs.k8s.io` (DEP-45). containerd 1.x was supported only up to Kubernetes 1.35, so a 1.36 or newer cluster needs **containerd 2.x** (DEP-50). The IPVS mode of kube-proxy is deprecated (DEP-49): use iptables or, better for new clusters, nftables.

### 4.3 containerd 2.x

containerd is the container runtime most clusters use. Install a 2.x release (the lab uses the `containerd.io` package from Docker's apt repository, which tracks containerd 2.x; a manual download from the containerd project plus `runc` is equally valid). Then configure two things in `/etc/containerd/config.toml`:

1. **The systemd cgroup driver.** The kubelet and the runtime must agree on who manages cgroups. On a systemd machine both must use `systemd`. In containerd 2.x's configuration (version 3 format) the setting lives under the runc runtime options:

```toml
[plugins.'io.containerd.cri.v1.runtime'.containerd.runtimes.runc.options]
  SystemdCgroup = true
```

   Generate the default file with `containerd config default | sudo tee /etc/containerd/config.toml` and change `SystemdCgroup = false` to `true`. A mismatch is a classic failure: the node comes up, then Pods restart in a loop or the kubelet reports the cgroup driver does not match.

2. **The sandbox (pause) image.** Each Pod has a tiny "pause" container that holds its namespaces. Make sure containerd pulls it from `registry.k8s.io`, and that the version matches what kubeadm expects: run `kubeadm config images list` after installing kubeadm and look for the `pause` line. In containerd 2.x the setting is `sandbox` under `[plugins.'io.containerd.cri.v1.images'.pinned_images]`.

Restart containerd (`sudo systemctl restart containerd`) and enable it. Verify with `sudo ctr version` or `sudo crictl info`. `crictl` (from the `cri-tools` package, installed with kubeadm's dependencies) is the debugging tool for runtime-level problems; point it at the socket with `/etc/crictl.yaml`:

```yaml
runtime-endpoint: unix:///run/containerd/containerd.sock
```

The kubelet's own cgroup driver defaults to `systemd` in recent kubeadm versions, but writing it in the kubeadm configuration makes it explicit and survives changes.

### 4.4 Installing the Kubernetes packages from pkgs.k8s.io

Since 2024 the Kubernetes project hosts one package repository **per minor version** at `pkgs.k8s.io`. The path contains the minor version, so choosing a version is choosing a repository. For 1.36 on Ubuntu:

```bash
sudo mkdir -p -m 755 /etc/apt/keyrings
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.36/deb/Release.key \
  | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.36/deb/ /' \
  | sudo tee /etc/apt/sources.list.d/kubernetes.list
sudo apt-get update
sudo apt-get install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl
```

The **hold** matters: an unattended `apt upgrade` that bumps the kubelet on one node would create exactly the skew problems lesson C15-L34 warns about. You will unhold deliberately when upgrading. Because the repository is per minor, moving to 1.37 means *changing the URL*, which is a feature: a minor upgrade is always a conscious step.

### 4.5 The kubeadm configuration file

You can pass dozens of flags to `kubeadm init`, but a **configuration file** is reviewable, repeatable and can live in Git. The current API version is `kubeadm.k8s.io/v1beta4` (older `v1beta3` files still work but are deprecated; `kubeadm config migrate` converts). One YAML file holds several documents:

```yaml
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
localAPIEndpoint:
  advertiseAddress: 192.168.56.11        # this node's address that others use
  bindPort: 6443
nodeRegistration:
  name: cp1
  criSocket: unix:///run/containerd/containerd.sock
---
apiVersion: kubeadm.k8s.io/v1beta4
kind: ClusterConfiguration
clusterName: brewbase-lab
kubernetesVersion: v1.36.5               # exact patch you installed; record it
controlPlaneEndpoint: "192.168.56.11:6443"   # a stable name or load balancer for HA; here the single node
networking:
  podSubnet: 10.244.0.0/16
  serviceSubnet: 10.96.0.0/12
---
apiVersion: kubelet.config.k8s.io/v1beta1
kind: KubeletConfiguration
cgroupDriver: systemd
---
apiVersion: kubeproxy.config.k8s.io/v1alpha1
kind: KubeProxyConfiguration
mode: nftables
```

- `InitConfiguration` holds **node-local** settings: which address to advertise, the node's name and its CRI socket.
- `ClusterConfiguration` holds **cluster-wide** settings: version, networking CIDRs, the `controlPlaneEndpoint`, certificate SANs and component flags. kubeadm stores it in the `kubeadm-config` ConfigMap in `kube-system`, which later upgrades read.
- `KubeletConfiguration` and `KubeProxyConfiguration` configure those components cluster-wide. In `KubeProxyConfiguration`, `mode: nftables` selects the nftables data plane, which became generally available in Kubernetes 1.33 and needs a kernel of 5.13 or newer (Ubuntu 24.04 has 6.8). IPVS is deprecated (DEP-49). iptables mode remains the default if you set nothing.
- Always set `controlPlaneEndpoint` even for a single control plane, if you ever want to add control-plane nodes: it is baked into certificates and kubeconfigs, and changing it afterward is difficult.

Dry-run first: `sudo kubeadm init --config kubeadm-init.yaml --dry-run` prints what would be done and checks preflight without changing anything.

### 4.6 `kubeadm init`, step by step

`sudo kubeadm init --config kubeadm-init.yaml` runs a sequence of **phases**, each of which you can also run alone (`kubeadm init phase <name>`), which is how you learn what each does and how some repairs are done:

| Phase | What it does |
|---|---|
| `preflight` | Checks kernel, ports, swap, runtime, and so on |
| `certs` | Creates the cluster CA and the leaf certificates under `/etc/kubernetes/pki` (API server, kubelet client, front proxy, service-account key pair, etcd CA and certificates) |
| `kubeconfig` | Writes `admin.conf`, `kubelet.conf`, `controller-manager.conf`, `scheduler.conf` in `/etc/kubernetes` |
| `etcd` | Writes the static Pod manifest for a local etcd |
| `control-plane` | Writes static Pod manifests for `kube-apiserver`, `kube-controller-manager`, `kube-scheduler` into `/etc/kubernetes/manifests` |
| `kubelet-start` | Writes the kubelet configuration and starts the kubelet, which launches the static Pods |
| `upload-config` | Stores the cluster configuration in ConfigMaps |
| `mark-control-plane` | Labels and taints the node (`node-role.kubernetes.io/control-plane:NoSchedule`) |
| `bootstrap-token` | Creates the token and RBAC that workers use to join |
| `addon` | Installs CoreDNS and kube-proxy |

At the end it prints how to configure `kubectl`:

```bash
mkdir -p $HOME/.kube
sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
```

`admin.conf` is the cluster-admin credential (a client certificate in the `kubeadm:cluster-admins` group, valid for one year, renewed on upgrade). Treat it like a root password: copying it to a laptop gives that laptop full control. In production, give people individual identities (lesson C15-L20) and keep `admin.conf` for break-glass use.

Right after `init` the node is `NotReady`: there is no network plugin yet, so CoreDNS Pods stay `Pending`. That is expected; section 4.8 fixes it.

### 4.7 Joining nodes: tokens and discovery

A worker must prove it is joining the right cluster (it cannot yet trust the control plane) and the cluster must know the worker is allowed (it has no credentials). kubeadm solves both with a **bootstrap token** and a **CA certificate hash**:

```bash
sudo kubeadm join 192.168.56.11:6443 --token abcdef.0123456789abcdef \
  --discovery-token-ca-cert-hash sha256:<hash>
```

- The token (`<6 chars>.<16 chars>`) authenticates the node to the API server for the short bootstrap exchange. By default it expires after 24 hours. Create a new one with `kubeadm token create --print-join-command` on the control plane. Tokens are stored as Secrets in `kube-system` and listed by `kubeadm token list`.
- The **discovery hash** pins the cluster CA's public key, so the joining node can verify the API server it contacts is the genuine one before sending anything secret. Compute it yourself with `openssl x509 -pubkey -in /etc/kubernetes/pki/ca.crt | openssl rsa -pubin -outform der 2>/dev/null | openssl dgst -sha256 -hex | sed 's/^.* //'`. Skipping verification (`--discovery-token-unsafe-skip-ca-verification`) works and removes that protection.

After a successful join the kubelet requests a signed client certificate through the CSR API (which kubeadm's bootstrap RBAC auto-approves) and the node appears as `NotReady`, then `Ready` once the network plugin runs on it. A join can also use a configuration file (`JoinConfiguration`) to set the node name and CRI socket. Additional **control-plane** nodes join with `--control-plane` and a `--certificate-key` obtained from `kubeadm init --upload-certs` (or `kubeadm init phase upload-certs --upload-certs`), which distributes the control-plane certificates encrypted and for only two hours.

### 4.8 Installing a CNI

Kubernetes defines the Pod network contract but ships no implementation. Until a **CNI plugin** is installed, Pods cannot get addresses and nodes stay `NotReady`. You met CNI internals in C15-L10. Two common choices:

- **Calico**: routing-based networking with strong NetworkPolicy support; installed by applying its operator and custom resources (or one manifest). Set its Pod CIDR to match `podSubnet`.
- **Cilium**: eBPF-based networking and policy with optional kube-proxy replacement; installed with the `cilium` CLI or Helm.

Both publish their own versioned install instructions and compatibility tables against Kubernetes minors; **look up the current release on the project's site and record it** in your lab notes rather than copying a version from a tutorial. (Weave Net is archived; do not follow guides that use it, DEP-08.) After applying the CNI, watch `kubectl get pods -n kube-system -w` until the CNI Pods and CoreDNS are `Running` and `kubectl get nodes` shows `Ready`.

### 4.9 High-availability topologies

One control-plane node is a single point of failure: lose the machine and the API server and etcd are gone (the workloads keep running, but nothing can change). A highly available control plane has **at least three** control-plane nodes, because etcd needs a **quorum** (a majority, `floor(n/2)+1`) to accept writes: 3 members tolerate 1 failure, 5 tolerate 2, and 2 members tolerate none (quorum is still 2). Two designs exist:

**Stacked etcd.** Each control-plane node runs the API server, controller manager, scheduler **and** a local etcd member. Simple to build (kubeadm does it by default), fewer machines (three), but a node failure removes a control-plane replica *and* an etcd member together, so failures are coupled.

**External etcd.** etcd runs on its own machines (three more), and the control-plane nodes talk to it over TLS. More machines to operate, but failure domains are separate and etcd can be sized and backed up independently. Choose it when etcd load or recovery independence justifies the cost.

In both designs clients must reach *some* healthy API server through one stable address. The `controlPlaneEndpoint` points at a **load balancer** that forwards TCP port 6443 to all control-plane API servers, with a health check on the API server's `/livez` or `/readyz` (TCP-level forwarding is typical; the API server terminates TLS). Options: a cloud load balancer, HAProxy with keepalived and a floating IP, or kube-vip (running as a static Pod). The load balancer is itself a component that must be redundant, or you have moved the single point of failure. The kubeadm `ClusterConfiguration` includes the endpoint, so every node, kubelet and `admin.conf` uses it.

```mermaid
%% C15-D25 kubeadm cluster topology - stacked etcd and HA endpoint
%% Used in: C15-L33. Alt text: A client and the worker kubelets reach a load balancer at the control-plane endpoint on port 6443; behind it three control-plane nodes each run an API server, controller manager, scheduler and a stacked etcd member, with etcd members forming a quorum; three worker nodes run kubelet, containerd and kube-proxy with a CNI. A dashed box shows the external etcd alternative.
flowchart TB
  user["kubectl / CI / kubelets"] --> lb["Load balancer<br/>controlPlaneEndpoint :6443<br/>health check /readyz"]
  subgraph cp["Control plane (stacked etcd)"]
    cp1["cp1<br/>kube-apiserver<br/>controller-manager<br/>scheduler<br/>etcd member"]
    cp2["cp2<br/>kube-apiserver<br/>controller-manager<br/>scheduler<br/>etcd member"]
    cp3["cp3<br/>kube-apiserver<br/>controller-manager<br/>scheduler<br/>etcd member"]
  end
  lb --> cp1
  lb --> cp2
  lb --> cp3
  cp1 <-->|"raft, quorum 2 of 3"| cp2
  cp2 <-->|"raft"| cp3
  cp1 <-->|"raft"| cp3
  subgraph wk["Workers"]
    w1["worker1<br/>kubelet, containerd,<br/>kube-proxy, CNI"]
    w2["worker2<br/>kubelet, containerd,<br/>kube-proxy, CNI"]
  end
  w1 --> lb
  w2 --> lb
  ext["Alternative: external etcd<br/>3 separate etcd nodes,<br/>API servers connect over TLS"]
  cp -.->|"instead of stacked"| ext
```

*Figure 33.1: A stacked-etcd HA control plane behind a load balancer; the dashed box shows the external-etcd alternative.*

How to read the figure:

1. Everything that talks to the cluster (kubectl, CI, kubelets, kube-proxy) uses the `controlPlaneEndpoint`, which is the load balancer, never an individual node.
2. The load balancer forwards TCP 6443 to whichever control-plane nodes pass the health check.
3. Each control-plane node runs the four control-plane programs as static Pods; the kubelet restarts them if they die.
4. The three etcd members replicate by the Raft protocol; a write needs 2 of 3 to acknowledge, so one node can be lost.
5. Workers run the kubelet, containerd, kube-proxy and the CNI agent, and report to the API through the same endpoint.
6. With external etcd (dashed) the etcd members move to their own machines, separating failure domains at the cost of more machines.

*Alt text: Clients and workers connect through a load balancer on port 6443 to three control-plane nodes, each running the API server, controller manager, scheduler and a stacked etcd member that form a quorum; the external-etcd alternative is shown dashed.*

### 4.10 Smoke tests: is the cluster actually working?

"All nodes Ready" is necessary, not sufficient. Four quick tests cover the common silent failures:

1. **DNS:** a Pod resolves `kubernetes.default.svc.cluster.local` and an external name (CoreDNS, the CNI and the node's resolver).
2. **Cross-node Pod traffic:** two Pods on **different nodes** can reach each other by Pod IP (the CNI's overlay or routes, the firewall and MTU).
3. **Service:** a ClusterIP Service in front of a Deployment answers from a client Pod (kube-proxy rules, EndpointSlices).
4. **Storage:** a PersistentVolumeClaim binds and a Pod can write to it. A fresh kubeadm cluster has **no default StorageClass**, so a PVC stays `Pending` until you install a provisioner or, as the lab does, create a static `hostPath` PersistentVolume.

The lab's `check.sh` runs these. A failing cross-node test with a working same-node test almost always means the CNI is mis-set (wrong Pod CIDR, blocked UDP 8472 or 4789 for VXLAN, or an MTU problem on the VM network).

## 5. Architecture and working principles

### 5.1 Why static Pods matter

The kubelet watches `/etc/kubernetes/manifests`. Every YAML file there is run as a Pod, restarted if it dies, and mirrored into the API as a read-only "mirror Pod" named `<component>-<nodename>`. This solves the chicken-and-egg problem: the API server cannot schedule itself, so the kubelet runs it. It also defines how you **repair** a control plane: edit or restore a file in that directory and the kubelet reconciles within seconds; delete the mirror Pod and nothing changes, because the file is the source of truth. Lesson C15-L35 depends on this.

### 5.2 Where the certificates live and what they protect

```text
/etc/kubernetes/
  admin.conf  kubelet.conf  controller-manager.conf  scheduler.conf    # kubeconfigs with embedded client certificates
  manifests/  etcd.yaml  kube-apiserver.yaml  kube-controller-manager.yaml  kube-scheduler.yaml
  pki/
    ca.crt ca.key                      # the cluster CA (10-year validity by default)
    apiserver.crt/.key                 # serving certificate (SANs: node names, IPs, controlPlaneEndpoint)
    apiserver-kubelet-client.crt/.key  # API server to kubelet
    front-proxy-ca.* front-proxy-client.*
    sa.key sa.pub                      # service-account token signing keys
    etcd/ ca.* server.* peer.* healthcheck-client.* apiserver-etcd-client.*
```

Leaf certificates are valid for **one year** and `kubeadm upgrade` renews them; a cluster that is never upgraded stops working a year after creation. C15-L34 covers checking and renewing. `ca.key` is the most sensitive file: anyone who holds it can mint credentials for the cluster, so on HA clusters it is copied between control-plane nodes only deliberately.

### 5.3 Capacity for the lab

Control-plane node: 2 vCPU and 2 GB RAM is the practical minimum for kubeadm's preflight check (it requires at least 2 CPUs and about 1.7 GB of RAM available). Workers need less. Three VMs at 2 vCPU and 2 GB each use 6 GB of RAM and 6 vCPUs; with 4 GB for the control plane use 8 GB. With 16 GB of host RAM and a browser open, keep the VMs at 2 GB each and use `kubectl` from the control plane node or your host.

## 6. Real-world engineering examples

These are illustrative scenarios, not claims about named companies.

**Example 1: the cgroup mismatch.** A new worker joins, shows `Ready`, then its Pods restart every minute. The kubelet is using the systemd cgroup driver while containerd's config still says `SystemdCgroup = false`. One line fixes it; the postmortem adds a check to the node-prep script that fails if the two disagree.

**Example 2: the expired token.** A node is added to an autoscaling group with a join command baked into its image. The token expired a day later; new nodes fail to join at 3 a.m. The fix is a join mechanism that mints a token at join time (or a longer-lived token under strict controls), not a bigger TTL pasted into a script.

**Example 3: the cloned VMs.** Two worker VMs were cloned from a template and have the same `product_uuid`. The second node fails to register (or overwrites the first), and the network plugin misbehaves. Unique identity is part of node prep.

**Example 4: a load balancer for the API.** A team runs three control-plane nodes but points every kubeconfig at the first node's IP. When it reboots for kernel patching, all tooling fails although two API servers were healthy. The `controlPlaneEndpoint` should have been a stable name backed by a load balancer from day one.

## 7. Technical demonstration

All commands are for **Ubuntu Server 24.04** on each VM unless stated. Outputs show shape only; versions will differ.

**Step 1: node preparation** (every node; `files/prep-node.sh` does this).

```bash
sudo swapoff -a && sudo sed -i '/\sswap\s/ s/^/#/' /etc/fstab
printf 'overlay\nbr_netfilter\n' | sudo tee /etc/modules-load.d/k8s.conf
sudo modprobe overlay && sudo modprobe br_netfilter
printf 'net.bridge.bridge-nf-call-iptables=1\nnet.bridge.bridge-nf-call-ip6tables=1\nnet.ipv4.ip_forward=1\n' | sudo tee /etc/sysctl.d/k8s.conf
sudo sysctl --system
stat -fc %T /sys/fs/cgroup
```

```text
cgroup2fs
```

**Step 2: containerd 2.x with the systemd driver.**

```bash
sudo apt-get install -y containerd.io      # from Docker's apt repository (set up first)
containerd --version
sudo mkdir -p /etc/containerd && containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
sudo systemctl enable --now containerd && sudo systemctl restart containerd
```

```text
containerd containerd.io 2.x.y ...
```

**Step 3: Kubernetes packages** (the commands of section 4.4), then `kubeadm version -o short` and `kubeadm config images list`.

**Step 4: initialise the control plane** on `cp1`.

```bash
sudo kubeadm init --config kubeadm-init.yaml --dry-run | tail -n 5      # rehearse
sudo kubeadm init --config kubeadm-init.yaml | tee kubeadm-init.out
```

```text
Your Kubernetes control-plane has initialized successfully!
...
kubeadm join 192.168.56.11:6443 --token ... --discovery-token-ca-cert-hash sha256:...
```

**Step 5: CNI, then join the workers.**

```bash
kubectl get nodes          # cp1 NotReady until the CNI runs
# apply the CNI manifest or chart for the version you looked up, then:
kubectl get pods -n kube-system -w
sudo kubeadm join 192.168.56.11:6443 --token <token> --discovery-token-ca-cert-hash sha256:<hash>    # on each worker
kubectl get nodes -o wide
```

```text
NAME      STATUS   ROLES           AGE   VERSION   INTERNAL-IP
cp1       Ready    control-plane   6m    v1.36.5   192.168.56.11
worker1   Ready    <none>          2m    v1.36.5   192.168.56.12
worker2   Ready    <none>          2m    v1.36.5   192.168.56.13
```

**Step 6: inspect what kubeadm built.**

```bash
sudo ls /etc/kubernetes/manifests /etc/kubernetes/pki
sudo crictl ps --name kube-apiserver
sudo kubeadm certs check-expiration | head -n 12
kubectl -n kube-system get cm kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' | head -n 12
```

**Step 7: smoke tests** with `./check.sh` from the lab (DNS, cross-node Pod traffic, Service, PVC).

## 8. Hands-on lab

**Lab C15-LAB33: Three VMs, one cluster** (`labs/LAB33_Three_VMs_One_Cluster/`, tier `local-vm`, free, 2.5 to 3.5 hours).

You prepare three Ubuntu 24.04 VMs, install containerd 2.x and Kubernetes 1.36 packages from pkgs.k8s.io, bootstrap with a kubeadm configuration file, join two workers, install a CNI and run the smoke tests. Success: all nodes `Ready`, the smoke-test script passes, and you have written down every version you used. **Automation: `partial`.** Creating the VMs needs a hypervisor and is manual; the lab ships the node-preparation script, the kubeadm configuration and the smoke tests (`check.sh`) so that everything after the VMs exist can be scripted; CI does not run it. A record of VM versions goes into your lab notes.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Preflight: `running with swap on is not supported` | Swap still enabled | `swapoff -a`, comment the line in `/etc/fstab`, reboot test |
| Preflight: `bridge-nf-call-iptables does not exist` | `br_netfilter` not loaded | `modprobe br_netfilter`; persist in `/etc/modules-load.d` |
| Preflight: `/proc/sys/net/ipv4/ip_forward contents are not set to 1` | sysctl not applied | `sysctl --system` |
| `kubeadm init` times out waiting for the control plane | The kubelet cannot start static Pods: cgroup driver mismatch, wrong sandbox image, runtime down | `journalctl -u kubelet -e`; `sudo crictl ps -a`; check containerd `SystemdCgroup` |
| `Unable to pull image ... k8s.gcr.io` | Old documentation or config | Images come from `registry.k8s.io` (DEP-46) |
| `E: The repository 'https://apt.kubernetes.io ...' does not have a Release file` | Legacy repository (removed 2024) | Use `pkgs.k8s.io` for your minor (DEP-45) |
| Node `NotReady`, CoreDNS `Pending` | No CNI yet | Install the CNI; check Pod CIDR matches |
| Worker join: `couldn't validate the identity of the API server` | Wrong discovery hash or CA mismatch | Recompute the hash from `/etc/kubernetes/pki/ca.crt` |
| Worker join: `token ... is invalid` | Token expired (24 h default) | `kubeadm token create --print-join-command` |
| Pods on different nodes cannot talk | CNI misconfigured, UDP 8472 or 4789 blocked, MTU | `kubectl -n kube-system logs` of CNI Pods; open firewall ports |
| `kubectl` says `connection refused` on port 6443 | API server not running or kubeconfig wrong | `sudo crictl ps -a | grep apiserver`; `sudo crictl logs <id>` |
| PVC stays `Pending` | No default StorageClass in a fresh kubeadm cluster | Install a provisioner or create a static PV |
| Kubelet refuses to start on cgroup v1 | Kubernetes 1.35+ default | Use a cgroup v2 image (Ubuntu 24.04) |

## 10. Best practices

- Use a **kubeadm configuration file** under version control, with `controlPlaneEndpoint` set from day one.
- Pin and **hold** package versions; record kubeadm, kubelet, containerd, runc and CNI versions for every cluster.
- Make node preparation a **script or image** (Packer, cloud-init, Ansible from C14), not a wiki page, so every node is identical.
- Use `registry.k8s.io` and `pkgs.k8s.io` only; mirror them if nodes have no internet.
- For production run three or more control-plane nodes behind a redundant load balancer, spread across failure domains, and back up etcd (C15-L35).
- Protect `/etc/kubernetes/pki/ca.key` and `admin.conf`; give humans individual identities.
- Install the CNI immediately after `init` and confirm with the smoke tests, not just `Ready`.
- Keep the control plane tainted; do not run workloads there except in labs.
- Use `kubeadm init --dry-run` and `kubeadm config images pull` to rehearse and to warm image caches.
- Write down the upgrade path before you need it (C15-L34).

## 11. Knowledge check

1. Which of these must be true on a node before `kubeadm init`: (a) swap off or explicitly allowed, (b) cgroup v2, (c) `overlay` and `br_netfilter` loaded, (d) Docker Engine installed, (e) `ip_forward=1`?
2. What are the two settings that must agree between the kubelet and containerd, and what happens if they do not?
3. Why is the Kubernetes package repository per minor version, and what does `apt-mark hold` protect against?
4. In a kubeadm config file, what is the difference between `InitConfiguration` and `ClusterConfiguration`? Give one field from each.
5. Predict: right after `kubeadm init` completes, what does `kubectl get nodes` show and why?
6. A worker's join fails with a certificate validation error. Name the flag involved, and how do you compute its value on the control plane?
7. How long does a bootstrap token last by default, and how do you create a replacement?
8. Compare stacked and external etcd: one advantage and one cost of each.
9. A three-member etcd cluster loses one member. Can it still accept writes? What about a two-member cluster that loses one? Give the quorum arithmetic.
10. What must the load balancer in front of the API servers do, and which kubeadm setting tells the cluster about it?
11. Your pods on the same node can talk, but pods on different nodes cannot. Which smoke test shows this and which layer do you investigate first?
12. Why does a fresh kubeadm cluster have a Pending PVC, and what are two ways to fix it?

Answers are in `exercises/L33_answers.md`.

## 12. Practical assignment

**Brief.** Document and prove a reproducible build for the Brewbase lab cluster, and then design its HA successor.

1. Create a Git-style folder with: `prep-node.sh` (your final version), `kubeadm-init.yaml`, `kubeadm-join.yaml` (a `JoinConfiguration` for workers that sets the node name and CRI socket), and a `VERSIONS.md` recording the OS image, kernel, containerd, runc, kubeadm, kubelet, kubectl, CNI and the exact Kubernetes patch.
2. Rebuild one worker from scratch (`kubeadm reset`, re-run prep, join with a freshly created token) using only your files and show that it returns to `Ready`.
3. Add a fourth smoke test of your choice to `check.sh` (for example a NodePort reachability test from the control-plane node), and show it pass and (by breaking something deliberately) fail.
4. Produce a one-page **HA design** for 3 control-plane nodes: topology (stacked or external, with a justification), the load balancer choice and its health check, the `controlPlaneEndpoint`, the ports to open between node groups, the certificate SANs required, and what must change in your current `kubeadm-init.yaml` before you could add control-plane nodes.
5. Compute the etcd failure tolerance for 3, 5 and 7 members and state which you would choose for Brewbase and why.

**Acceptance criteria**

- The worker rebuild succeeds from the files alone; `VERSIONS.md` is complete; no version is guessed.
- The smoke tests include your fourth test, with evidence of a pass and a controlled failure.
- The HA design names `controlPlaneEndpoint` and the SANs, explains why a load balancer is redundant too, and gives correct quorum numbers (3: tolerates 1, 5: tolerates 2, 7: tolerates 3).

Hints: `exercises/L33_hints.md`. Reference solution: `exercises/L33_solution.md`.

## 13. Lesson summary

- kubeadm bootstraps a cluster from prepared machines; it does not install the runtime, the CNI or storage.
- Node preparation: unique identity, open ports, cgroup v2, swap off, `overlay` and `br_netfilter`, `ip_forward`, containerd 2.x with `SystemdCgroup = true`, synchronised time.
- Packages come from `pkgs.k8s.io` per minor version and images from `registry.k8s.io`; hold the packages.
- A kubeadm config file (`v1beta4`) makes the build repeatable; set `controlPlaneEndpoint` early; choose `nftables` for kube-proxy on new clusters.
- `kubeadm init` runs phases that create certificates, kubeconfigs and static Pod manifests; join uses a token and a CA hash.
- Install a CNI right away; verify with DNS, cross-node, Service and PVC smoke tests.
- HA needs three or more control-plane nodes (etcd quorum), a redundant load balancer and either stacked or external etcd.

## 14. Further learning

Optional, free resources:

- **Kubernetes documentation** (Kubernetes project, CNCF): https://kubernetes.io/docs/home/ . See "Creating a cluster with kubeadm" and "Installing kubeadm".
- **Kubernetes The Hard Way** (Kelsey Hightower): https://github.com/kelseyhightower/kubernetes-the-hard-way . Builds every certificate and component by hand; read it after this lesson.
- **kind (Kubernetes IN Docker)** (Kubernetes SIG Testing): https://kind.sigs.k8s.io/ . Itself built on kubeadm; its configuration shows kubeadm patches in practice.

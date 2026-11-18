---
id: C15-L10
course: C15
module: C15-M3
title: The pod network - CNI plugins under the hood
level: advanced
type: mixed
estimated_minutes: 135
prerequisites: [C15-L09, C12-L11]
environment: local-k8s
cost: "Free. A three-node kind cluster on Docker Engine; the lab downloads kind, kubectl, Helm and the Cilium chart."
tools: ["kind v0.33.0 (Kubernetes v1.37 node image)", "kubectl", "Helm 4", "Cilium 1.20 (Helm chart)", "tcpdump on the kind nodes", "ip (iproute2)"]
diagrams: [C15-D08]
labs: [C15-LAB10]
deprecations: [DEP-08]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# The pod network - CNI plugins under the hood

## 1. Lesson introduction

A new Brewbase cluster comes up, the control plane answers `kubectl get nodes`, and every node says `NotReady`. The CoreDNS pods are `Pending`. Nothing is wrong with the machines, the kubelets are running and the container runtime is healthy. What is missing is a pod network: no component has yet given any pod an IP address or a route to the pods on other nodes, and the kubelet refuses to call a node ready until something has.

Most engineers meet the pod network only when it fails. A pod on node A cannot reach a pod on node B, but pods on the same node can talk. Large responses hang while small ones work. A NetworkPolicy you wrote is silently ignored, because the networking plugin you installed does not implement policy. Each of these is a statement about one specific layer of the pod network, and you cannot reason about it without knowing what the layers are.

In C15-L09 you used Services, which are virtual addresses that sit on top of the pod network. This lesson goes one level down. You learn the three rules every Kubernetes network must satisfy, how a **CNI plugin** satisfies them on each node, and how a packet really travels from one pod to another: through a virtual cable, across a bridge or an eBPF program, over routes or an overlay tunnel, and out the other side. Then you do it yourself: you create a cluster with **no** network plugin, watch it stay broken, install Cilium, and follow a packet between two nodes with `tcpdump` and Hubble.

**The problem this lesson solves:** treating the pod network as magic, so that "pods cannot talk" is a mystery instead of a short list of places to look.

## 2. Prerequisites

- [C15-L09](L09_Services_EndpointSlices_And_Cluster_DNS.md): Services, EndpointSlices and cluster DNS (Services are built on pod IPs).
- [C12-L11](../../12_Docker/lessons/L11_Container_Networking_Port_Publishing_And_Service_Discovery.md): network namespaces, veth pairs and the Docker bridge on one host. The pod network is the same idea stretched across machines.
- [C04-L07](../../04_Networking/lessons/L07_Routing_And_The_Path_A_Packet_Takes.md) and [C04-L09](../../04_Networking/lessons/L09_NAT_Port_Forwarding_And_Connection_Tracking.md): routing tables, next hops, NAT and connection tracking. This lesson uses them and does not re-teach them.

**Self-check:**

1. A host has the route `10.244.2.0/24 via 172.18.0.4 dev eth0`. Where does a packet for `10.244.2.7` go? (To the host `172.18.0.4`, which must forward it.)
2. What does NAT change in a packet, and why is it a problem when two sides must see each other's real addresses? (It rewrites addresses or ports; the receiver sees the translator's address, not the sender's.)
3. What is a veth pair? (Two virtual interfaces connected like a cable: what enters one end leaves the other, and each end can live in a different network namespace.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. State the Kubernetes network model requirements and explain how a CNI plugin satisfies them.
2. Trace a packet between pods on the same node and on different nodes through veth pairs, bridges or eBPF, and routes or overlays.
3. Install a cluster with the default CNI disabled and add Cilium, then verify pod connectivity and NetworkPolicy support.
4. Compare overlay and native routing, and iptables-based and eBPF-based data planes, for performance and operability.

## 4. Conceptual explanation

### 4.1 The network model: three promises

Kubernetes does not build a network. It defines what the network must look like and leaves the building to a plugin. The model is short:

1. **Every pod gets its own IP address.** The containers of one pod share it (they share a network namespace, which you saw in C15-L04), but no two pods share an address.
2. **Any pod can reach any other pod directly, on any node, without NAT.** The destination sees the real source pod IP. The source sends to the destination pod IP, and that is the address that arrives.
3. **Agents on a node, such as the kubelet, can reach every pod on that node.** That is how the kubelet runs health probes.

Everything else in Kubernetes networking depends on these promises. A Service's virtual IP is translated to a pod IP, and the translated packet must then be deliverable (promise 2). A NetworkPolicy allows or denies traffic *by pod identity*, which only makes sense if the policy engine sees real pod IPs (promise 2 again). A readiness probe is sent from the node to the pod (promise 3).

Two things the model does **not** say matter just as much. It does not say how the packets move: routes, tunnels, a cloud's virtual network and eBPF programs are all acceptable. And it does not say anything about reaching the pod from *outside* the cluster, or about the pod reaching the internet: that is usually solved with NAT at the node edge (masquerading) and by Services and Gateways, covered in L09 and L11.

Compare the Docker model from C12-L11. On a single Docker host, containers get private addresses on a bridge and reach the outside through NAT; two hosts cannot reach each other's containers by container IP. Kubernetes asked for something stronger: a flat address space for pods, so that applications can use IPs without knowing which machine they run on.

### 4.2 Where the addresses come from: three different ranges

Three address ranges appear in every cluster, and mixing them up is a common source of confusion.

| Range | Used for | Who allocates | Example in the lab |
|---|---|---|---|
| **Node network** | The machines themselves (their primary interface) | Your infrastructure: DHCP, a cloud VPC, or the kind Docker network | `172.18.0.0/16` (kind's Docker network; the exact subnet can differ) |
| **Pod CIDR** (`--cluster-cidr`) | Pod IPs | The control plane carves one block per node; the CNI's IPAM hands out addresses within the node's block | `10.244.0.0/16`, one `/24` per node |
| **Service CIDR** (`--service-cluster-ip-range`) | Service virtual IPs | The API server | `10.96.0.0/12` |

The key facts. The **pod CIDR** is split into per-node ranges by the node IPAM allocator in kube-controller-manager. The default per-node mask for IPv4 is `/24`, so a `/16` cluster CIDR gives 2^(24-16) = 256 node ranges, each with 256 addresses (254 usable for pods in the simple case). Kubernetes' default limit of 110 pods per node fits comfortably inside a `/24`. The assigned range is visible as `.spec.podCIDR` on each Node object. Some CNIs (Cilium in cluster-pool mode, Calico's own IPAM) manage their own ranges instead and ignore this field; Cilium in the lab uses the Kubernetes-assigned ranges (`ipam.mode=kubernetes`).

The **service CIDR** is different in kind: no interface anywhere owns a Service IP. It exists only as a match in packet-rewrite rules (kube-proxy's iptables or nftables, or Cilium's eBPF maps). If you `ping` a ClusterIP you usually get no answer, because nothing is listening on that address; the rules rewrite packets that go to a *port* of a Service.

The ranges must not overlap with each other or with networks the pods need to reach (a corporate network that uses `10.0.0.0/8` plus a pod CIDR of `10.244.0.0/16` is a recipe for unreachable hosts). Choose them before building the cluster, because changing them later is a rebuild.

Worked check, so you can do it for any cluster: a pod CIDR of `10.244.0.0/16` and node mask `/24`: 256 nodes at most. A pod CIDR of `10.244.0.0/20`: 2^(24-20) = 16 nodes. An address plan that gives a 50-node cluster a `/20` pod CIDR fails at node 17, when the 17th node has no range and stays without pod networking.

### 4.3 What a CNI plugin is

**CNI** is the Container Network Interface, a small specification from the CNCF. The container runtime, not Kubernetes itself, uses it. The sequence when a pod starts is:

1. The kubelet asks the runtime (containerd) to create a **pod sandbox**. The runtime creates a new network namespace, and a tiny "pause" container holds it open for the pod's whole life.
2. The runtime reads the CNI configuration from `/etc/cni/net.d` on the node. If several files exist, the first one in lexical order is used. If the directory is empty, the runtime reports that the network is not ready, and the kubelet marks the node `NotReady` with the reason that the CNI plugin is not initialised. That is the cluster you create in the lab.
3. The runtime runs the **plugin binary** named in that configuration, from `/opt/cni/bin`, as an ordinary executable. It passes the operation as an environment variable (`CNI_COMMAND=ADD`), the namespace path (`CNI_NETNS`), the container id and the interface name (`CNI_IFNAME`, normally `eth0`), and the JSON configuration on standard input.
4. The plugin creates a veth pair, puts one end in the pod's namespace as `eth0`, assigns an IP address (asking an **IPAM plugin** for one), adds routes, and prints a JSON result with the IPs to standard output.
5. When the pod is deleted the runtime runs the plugin again with `CNI_COMMAND=DEL`, and the plugin releases the address and removes the interfaces.

There are two more commands in the specification: `CHECK` (verify the setup is still right) and `VERSION`. Notice what is *not* in this list: the plugin binary does not stay running. Real CNI implementations therefore have two parts: a short-lived **binary** that handles ADD/DEL on request, and a long-running **agent** (usually a DaemonSet) that does the heavy work: watching the API, building routes and tunnels, programming policy, running a BGP session or loading eBPF programs. In the lab you will see both: the binary configuration written to `/etc/cni/net.d`, and the `cilium` DaemonSet pods in `kube-system`.

An **IPAM** (IP address management) plugin chooses the address. The simplest, `host-local`, takes addresses from the node's pod CIDR and records them as files on disk. Cluster-aware IPAM keeps allocations in the Kubernetes API or in cloud networking instead.

CNI plugins can also be **chained**: the first plugin sets up connectivity, the next adds port mapping or bandwidth limits.

**What changed.** Older tutorials install Weave Net as the default teaching CNI. Weaveworks shut down in early 2024 and the Weave Net repository was archived (DEP-08); do not choose it for new clusters. Flannel, Calico and Cilium are maintained and are the three you should know by name. kind's own default, `kindnet`, is a minimal CNI built for test clusters.

## 5. Architecture and working principles

### 5.1 Same node: veth pair, then either a bridge or a program

Every pod's `eth0` is one end of a veth pair. The other end stays in the node's root network namespace, with a name that depends on the plugin (`veth...` for Flannel and the reference bridge plugin, `lxc...` for Cilium, `cali...` for Calico). You can find it: inside the pod, `ip link` shows `eth0@if17`; the number after `if` is the interface index of the peer, and on the node `ip link` lists the interface with index 17.

What connects the host ends to each other differs by plugin family:

- **Bridge model** (Flannel's default, the `bridge` reference plugin, Docker's own network): all host-side veth ends are attached to a Linux bridge such as `cni0`, which acts as an L2 switch and holds the node's pod gateway IP. Pod-to-pod traffic on one node is switched by the bridge.
- **Routed model** (Calico): there is no bridge. Each pod has a /32 route on the node pointing at its veth end (`10.244.1.5 dev cali1a2b3c scope link`), and the pod's default route points at a link-local address that the host answers with proxy ARP. Same-node traffic is routed by the node's kernel from one veth to another.
- **eBPF model** (Cilium): a small program attached to the `tc` hook of each host-side veth end looks up the destination in an eBPF map (a kernel hash table of endpoints) and redirects the packet straight to the destination pod's veth, or to the tunnel or physical interface, without passing through a bridge or most of the node's network stack.

All three satisfy the model; they differ in how much work the kernel does per packet, how policy is enforced and which tools you use to look.

### 5.2 Different nodes: native routing or an overlay

The node's routing decision has to answer "where does `10.244.2.9` go?" when it is not local. There are two answers.

**Native (direct) routing.** The node has a route for each other node's pod CIDR whose next hop is that node's real IP: `10.244.2.0/24 via 172.18.0.4`. The packet is sent as is, with pod IPs visible on the wire. For this to work the underlay must carry those routes: either all nodes share one L2 segment and can reach each other directly (the next hop is on-link), or the nodes run a routing protocol so that routers learn the pod ranges. Calico commonly uses **BGP** to advertise them; Cilium can route natively when the underlay allows it; cloud CNIs program the cloud's route tables or give pods real VPC addresses. Benefit: no wrapping, no extra MTU loss, and real pod IPs visible to the network and to flow logs. Cost: you need control of, or cooperation from, the network.

**Overlay.** The underlay is not told about pod ranges at all. Each node's CNI wraps the pod's packet inside an ordinary packet between node IPs, sends it, and the receiving node unwraps it. Common encapsulations are **VXLAN** (UDP, standard port 4789; Cilium uses port 8472 by default on Linux), **Geneve** (UDP 6081) and IP-in-IP. The underlay sees only UDP between two node IPs, which any network will carry. Benefit: works anywhere nodes can reach each other. Cost: extra header bytes on every packet, extra CPU for wrapping, and harder visibility from the underlay.

The overhead is not theoretical. VXLAN adds an outer IPv4 header (20 bytes), an outer UDP header (8), the VXLAN header (8), and it carries the inner Ethernet header (14): 20 + 8 + 8 + 14 = 50 bytes. On a node link with an MTU of 1500, the pod interface must have an MTU of at most 1500 - 50 = 1450, otherwise a full-size packet from the pod no longer fits after wrapping. CNIs set the pod MTU from the node MTU and the encapsulation, but the problem returns when the underlay has a *smaller* MTU than expected (a VPN, a cloud link at 1450, a nested overlay). The symptom is distinctive: connections open (small packets), small responses work, and large responses or file transfers hang. Check with `ip link show` on the node and in the pod, and with `ping -M do -s <size>` (do not fragment) between pods: the largest ICMP payload that passes is the path MTU minus 28 bytes (20 IP + 8 ICMP). This is path MTU discovery from C04 applied to pods.

| | Native routing | Overlay (VXLAN or Geneve) |
|---|---|---|
| Underlay requirement | Must route or learn pod CIDRs (L2 adjacency or BGP) | Only node-to-node IP reachability |
| Header cost | None | About 50 bytes per packet (VXLAN) |
| CPU cost | Lowest | Wrapping and unwrapping on every packet (NIC offload reduces it) |
| Visibility from the network | Real pod IPs | Only node-to-node UDP |
| Typical use | Cloud and data centre with control of the network; BGP fabrics | Laptops, mixed networks, "just works" installs |

### 5.3 Walking one packet through the overlay

The diagram follows a request from `client` on node A to `server` on node B in the lab's overlay.

```mermaid
%% C15-D08 Cross-node pod traffic with a CNI overlay
%% Used in: C15-L10. Alt text: Two nodes, each with a pod whose eth0 connects through a veth pair to the node's network stack; a packet from the pod on node A is routed to the tunnel device, wrapped in a UDP packet addressed to node B's real IP, carried over the node network, unwrapped on node B and delivered through its veth pair to the destination pod.
flowchart LR
    subgraph A["Node A (172.18.0.3), pod CIDR 10.244.1.0/24"]
        pa["client pod 10.244.1.5: eth0"]
        la["veth pair, host end lxcA"]
        ra["routing: 10.244.2.0/24 via tunnel device"]
        ta["tunnel device cilium_vxlan: wraps in UDP 8472"]
        ea["node eth0 172.18.0.3"]
        pa -->|"1 inner packet src 10.244.1.5 dst 10.244.2.9"| la
        la -->|"2"| ra
        ra -->|"3"| ta
        ta -->|"4 outer packet src 172.18.0.3 dst 172.18.0.4"| ea
    end
    subgraph NET["Node network (underlay)"]
        sw["Docker bridge, switch or cloud VPC: knows only node IPs"]
    end
    subgraph B["Node B (172.18.0.4), pod CIDR 10.244.2.0/24"]
        eb["node eth0 172.18.0.4"]
        tb["tunnel device cilium_vxlan: unwraps"]
        rb["routing: 10.244.2.9 is local"]
        lb["veth pair, host end lxcB"]
        pb["server pod 10.244.2.9: eth0"]
        eb -->|"6 outer packet arrives"| tb
        tb -->|"7 inner packet"| rb
        rb -->|"8"| lb
        lb -->|"9 delivered with the original source IP"| pb
    end
    ea -->|"5 carried as ordinary UDP between two nodes"| sw
    sw --> eb
```

*Figure C15-D08: a pod-to-pod packet crossing nodes through a VXLAN overlay. The addresses are examples; your lab prints different ones.*

1. The client pod sends a packet from its own IP to the server pod's IP. It leaves `eth0` and appears on the host end of the veth pair.
2. On node A the packet enters the node's networking (or the eBPF program on that interface).
3. A route or an eBPF lookup says the destination belongs to node B's pod CIDR and the path is the tunnel device.
4. The tunnel device wraps the whole packet in a UDP datagram from node A's IP to node B's IP.
5. The node network forwards that datagram like any other traffic between two hosts. It never sees the pod IPs.
6. Node B receives the datagram on its normal interface and hands it to its tunnel device.
7. The tunnel device unwraps it and passes the original packet on.
8. Node B's routing or eBPF lookup finds that the destination is a local pod.
9. The packet is delivered through the veth pair into the server pod's `eth0`, with the client's real pod IP as the source: the model's second promise.

*Alt text: Two nodes with a pod each; the packet travels pod, veth, route, tunnel, node interface, node network, node interface, tunnel, route, veth, pod; it is wrapped on node A and unwrapped on node B.*

### 5.4 The CNI field

| Plugin | Data plane and routing | NetworkPolicy | Notes |
|---|---|---|---|
| **kindnet** | Simple routes; built for kind | Check the kind documentation for your version | Convenient test default, not for production |
| **Flannel** | VXLAN by default (host-gw option); bridge `cni0` and a `flannel.1` device | **No**: needs a separate policy engine | Smallest to understand; a cluster with Flannel alone silently ignores NetworkPolicy objects |
| **Calico** | Routed model with BGP, or IP-in-IP or VXLAN; the Felix agent programs iptables, nftables or an eBPF data plane | Yes, plus its own richer policy API | Strong on BGP fabrics and policy |
| **Cilium** | eBPF; VXLAN or Geneve overlay, or native routing; can replace kube-proxy | Yes, identity-based; L7 rules in some modes | Hubble flow visibility; the lab choice |
| **Cloud CNIs** | Pods get addresses from the cloud network (AWS VPC CNI, Azure CNI, GKE) | Varies | Provisioning is taught in C17-C19; the model is the same |
| **Weave Net** | Archived (DEP-08) | | Do not choose for new clusters |

The practical lesson in the policy column: **a CNI that does not implement NetworkPolicy accepts the objects and does nothing with them.** You will see enforcement work in the lab, and C15-L22 builds default-deny policies on top of it.

### 5.5 iptables data plane versus eBPF data plane

Services need a second mechanism on top of pod routing: something that rewrites "Service IP and port" to "pod IP and port". The traditional implementation is **kube-proxy** programming the kernel's netfilter. In iptables mode it writes chains of rules and picks a backend with a probability match; lookups walk rules sequentially, so cost grows with the number of Services and endpoints, and each change rewrites rule sets. kube-proxy also has an nftables mode (generally available since v1.33) that uses sets and maps and scales better; the IPVS mode is deprecated (DEP-49).

An **eBPF** data plane, as in Cilium, replaces those chains with hash-table lookups in eBPF maps attached at hooks such as the socket layer or `tc`. With *kube-proxy replacement* enabled, Cilium translates Services itself, even at connect time for traffic from pods, so the DNAT never appears in the packet path. The gains are lower per-packet cost at large scale and rich flow visibility (**Hubble** reports each flow with source and destination *pod* identities and the policy verdict). The costs are real: it needs a recent kernel, it brings a different toolset (`cilium`, `bpftool`, `hubble` instead of `iptables-save`), and a CNI bug takes down the node's networking. Neither choice is better in general; choose by scale, kernel, team skills and the features you need (policy depth, observability).

In the lab, kube-proxy keeps handling Services (the kind default) and Cilium provides the pod network, policy and Hubble: the smallest change that shows you the eBPF side without turning the exercise into a migration.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named organisations.

**The half-working cluster.** A team builds a cluster with kubeadm and forgets to install a CNI. The control plane is healthy, `kubectl get nodes` shows `NotReady`, and CoreDNS is `Pending`. The fix is not a restart: it is installing a CNI whose pod CIDR matches the `--pod-network-cidr` given at cluster creation. A mismatch is the second classic failure: pods get addresses from a range the controller never assigned to the nodes, and some nodes never become ready.

**"Policies are ignored."** A platform team writes default-deny NetworkPolicies on a cluster whose CNI is Flannel. The API accepts every object, `kubectl get networkpolicy` lists them, and traffic flows exactly as before. The post-incident rule: write one test per cluster that proves a deny policy actually denies (you do that in the lab), and record in the cluster build notes which component enforces policy.

**Large responses hang.** After migrating nodes into a network with an MTU of 1400 (a VPN underlay), a service returns small JSON fine but stalls on 200 KB responses. Overlay encapsulation made packets too large for the path, and the "fragmentation needed" messages were dropped by a firewall. The fix is to lower the pod MTU for that CNI (about 50 bytes below the underlay MTU for VXLAN) and to allow ICMP type 3 code 4 across the path.

**Pod-to-pod works, node-to-pod does not.** A health check from the node to a pod fails after enabling a host firewall. Promise 3 of the model (node agents reach local pods) was broken by a firewall rule that matched the CNI interface. The remedy is to allow traffic on the CNI's interfaces rather than loosening anything else.

**Choosing for Brewbase.** The Brewbase platform team runs three clusters: laptops (kind, overlay, Cilium, so every developer sees Hubble flows), a data-centre cluster whose network team can peer with BGP (Calico with native routing, lowest overhead), and a managed cloud cluster (the provider's CNI, because pods then get routable VPC addresses). Same Kubernetes model, three data planes: the engineers' mental model is the same, only the "where to look" differs.

## 7. Technical demonstration

These commands run on Linux against the lab cluster (cluster name `c15-lab10`; kind nodes are Docker containers called `c15-lab10-control-plane`, `c15-lab10-worker` and `c15-lab10-worker2`). Outputs depend on your cluster, so the blocks show the *shape* with `<placeholders>`, not captured output.

### 7.1 A cluster with no CNI

```bash
kubectl get nodes
kubectl describe node c15-lab10-worker | grep -A2 -i "Ready "
kubectl -n kube-system get pods -l k8s-app=kube-dns
```

```text
NAME                       STATUS     ROLES           AGE   VERSION
c15-lab10-control-plane    NotReady   control-plane   <age> <version>
c15-lab10-worker           NotReady   <none>          <age> <version>
c15-lab10-worker2          NotReady   <none>          <age> <version>
```

The `Ready` condition's message says the container runtime network is not ready because the CNI plugin is not initialised, and the CoreDNS pods stay `Pending`. Also look at the node's CNI configuration directory:

```bash
docker exec c15-lab10-worker ls /etc/cni/net.d /opt/cni/bin
```

The directory `/etc/cni/net.d` is empty. The binaries in `/opt/cni/bin` (the reference plugins such as `bridge`, `host-local`, `loopback`, `portmap`) exist, but nothing tells the runtime which to use: the missing piece is the *configuration*, which a CNI agent writes when it starts.

### 7.2 Install Cilium and watch the nodes become ready

```bash
helm repo add cilium https://helm.cilium.io
helm repo update
helm install cilium cilium/cilium --version 1.20.4 --namespace kube-system \
  --set image.pullPolicy=IfNotPresent \
  --set ipam.mode=kubernetes \
  --set routingMode=tunnel --set tunnelProtocol=vxlan \
  --set hubble.enabled=true
kubectl -n kube-system rollout status daemonset/cilium --timeout=300s
kubectl get nodes
```

The flags: `ipam.mode=kubernetes` means "use the pod CIDR Kubernetes assigned to each node"; `routingMode=tunnel` with `tunnelProtocol=vxlan` selects the overlay; `hubble.enabled=true` turns on flow visibility inside each agent. Within a minute or two the nodes become `Ready` and CoreDNS starts. Now the configuration exists:

```bash
docker exec c15-lab10-worker sh -c 'ls /etc/cni/net.d; ip -br link'
kubectl get nodes -o custom-columns=NAME:.metadata.name,POD_CIDR:.spec.podCIDR
```

```text
<a file whose name contains "cilium">
lo ...  eth0 ...  cilium_host ...  cilium_net ...  cilium_vxlan ...  lxc<hash> ...
NAME                      POD_CIDR
c15-lab10-control-plane   10.244.<n>.0/24
c15-lab10-worker          10.244.<n>.0/24
c15-lab10-worker2         10.244.<n>.0/24
```

`cilium_vxlan` is the tunnel device; `cilium_host` is the node's gateway into the pod range; `lxc...` interfaces are the host ends of pod veth pairs (only for pods running on that node).

### 7.3 Two pods on different nodes

```bash
kubectl run server --image=hashicorp/http-echo:1.0 \
  --overrides='{"spec":{"nodeSelector":{"kubernetes.io/hostname":"c15-lab10-worker2"}}}' \
  -- -listen=:8080 -text=hello-from-server
kubectl run client --image=curlimages/curl:8.11.1 \
  --overrides='{"spec":{"nodeSelector":{"kubernetes.io/hostname":"c15-lab10-worker"}}}' \
  --command -- sleep 3600
kubectl wait --for=condition=Ready pod/server pod/client --timeout=120s
SERVER_IP=$(kubectl get pod server -o jsonpath='{.status.podIP}')
kubectl exec client -- curl -s "http://$SERVER_IP:8080"
```

```text
hello-from-server
```

`nodeSelector` on the hostname label forces the two pods onto different nodes, so the request must cross the overlay. Find the veth end and the pod's view:

```bash
kubectl exec client -- ip -br addr
kubectl exec client -- ip route
docker exec c15-lab10-worker ip route
docker exec c15-lab10-worker ip neigh
```

In the pod you see one `eth0` with an address inside the node's pod range, and a default route via an address in that range. On the node, routes for the *other* nodes' pod ranges point at `cilium_host` through the tunnel device, and local pod addresses appear as routes towards `lxc...`. (Cilium programs the actual forwarding decision in eBPF maps; the routes are how the kernel hands packets to Cilium's devices.) `ip neigh` shows the neighbour (ARP) cache: the node-to-node entries for the underlay addresses.

### 7.4 Capture the encapsulated packet on the node

kind node images do not ship `tcpdump`, so install it once on each worker (the nodes are Debian-based containers with internet access in the lab):

```bash
for n in c15-lab10-worker c15-lab10-worker2; do
  docker exec "$n" sh -c 'apt-get update -qq && apt-get install -y -qq tcpdump >/dev/null'
done
docker exec c15-lab10-worker timeout 20 tcpdump -ni eth0 -c 6 udp port 8472 &
sleep 2
kubectl exec client -- curl -s "http://$SERVER_IP:8080" >/dev/null
wait
```

```text
IP <node-A-IP>.<port> > <node-B-IP>.8472: OTV, flags [I] (0x08), vni 1
IP <inner-client-IP>.<port> > <inner-server-IP>.8080: Flags [S], ...
```

(tcpdump may label port 8472 traffic `OTV` because that is the port registered to a different protocol; the packet format is VXLAN, and the label differs between tcpdump versions.) On the node's real interface you see only UDP between two node IPs on port 8472; tcpdump decodes the VXLAN header and prints the inner pod-to-pod TCP handshake inside it (`Flags [S]` is the SYN). Now capture on the tunnel device instead:

```bash
docker exec c15-lab10-worker timeout 20 tcpdump -ni cilium_vxlan -c 6 tcp port 8080
```

There you see the unwrapped pod packets, with the client's real pod IP as the source. Capturing at several points ("before wrap", "on the wire", "after unwrap") is the method: the point where a packet *stops* appearing is the hop that failed.

### 7.5 Hubble: the same flow from the CNI's point of view

Each Cilium agent pod carries a `hubble` command. Run it in the agent on the client's node:

```bash
AGENT=$(kubectl -n kube-system get pod -l k8s-app=cilium \
  --field-selector spec.nodeName=c15-lab10-worker -o name)
kubectl -n kube-system exec "$AGENT" -c cilium-agent -- hubble observe --from-pod default/client --last 10
```

```text
<time> default/client:<port> (ID:<n>) -> default/server:8080 (ID:<n>) to-overlay FORWARDED (TCP Flags: SYN)
<time> default/client:<port> (ID:<n>) <- default/server:8080 (ID:<n>) to-endpoint FORWARDED (TCP Flags: SYN, ACK)
...
```

Hubble names the source and destination **pods and security identities**, the verdict (`FORWARDED`, `DROPPED`) and the observation point (`to-overlay`, `to-endpoint`). The exact column layout depends on the version; the information is what matters. A dropped flow shows the reason, which makes Hubble the first tool to reach for when a policy "does nothing" or "blocks everything".

### 7.6 Prove that policy is enforced

```bash
kubectl apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-all-to-server
spec:
  podSelector:
    matchLabels:
      run: server
  policyTypes: [Ingress]
YAML
kubectl exec client -- curl -s -m 3 "http://$SERVER_IP:8080" || echo "blocked"
kubectl delete networkpolicy deny-all-to-server
kubectl exec client -- curl -s -m 3 "http://$SERVER_IP:8080"
```

An empty `ingress` list with `policyTypes: [Ingress]` selects the server pod and allows nothing in. With a policy-enforcing CNI the first `curl` times out (`blocked`); after deletion, it works. With a CNI that ignores policy, the first request would succeed. (`kubectl run` labels the pod `run=server`.)

### 7.7 Common errors in this demonstration

| Symptom | Cause | Fix |
|---|---|---|
| `helm install` times out; Cilium pods `Init:0/6` or `ImagePullBackOff` | Nodes cannot pull images (rate limits, no internet) | Check `kubectl -n kube-system describe pod`; retry later or preload images with `kind load docker-image` |
| Nodes stay `NotReady` after Cilium is `Running` | Agent not yet healthy, or a kernel feature is missing | `kubectl -n kube-system logs ds/cilium -c cilium-agent \| tail`; kind needs a kernel with eBPF support (any current Linux host) |
| `tcpdump: command not found` | Node image has no tcpdump | Install it inside the node as shown |
| `curl` from the client hangs | Policy, wrong IP, or pod not on a different node | `kubectl get pods -o wide`; `hubble observe --verdict DROPPED` |

## 8. Hands-on lab

**C15-LAB10: Swap the CNI and follow a packet** (local-k8s, free, about 60-75 minutes). The lab folder is `labs/LAB10_Swap_The_CNI_And_Follow_A_Packet/`.

You will:

1. Create a three-node kind cluster with the default CNI disabled and confirm that every node is `NotReady` and CoreDNS is `Pending`.
2. Install Cilium 1.20 with Helm and wait for the nodes to become `Ready`.
3. Start a `server` pod and a `client` pod on different nodes and make a request between them.
4. Capture the request on the underlay (`eth0`, UDP port 8472), on the tunnel device (`cilium_vxlan`) and in Hubble.
5. Write `packet-path.md`: the annotated path from the client pod to the server pod with every hop named (pod `eth0`, host veth end, tunnel device, node `eth0`, node network, and the same hops back on the other node) and the real addresses you saw.
6. Prove NetworkPolicy enforcement with a deny policy.

`setup.sh` builds the broken-by-design starting cluster; `check.sh` validates your result; `solution.sh` performs the whole lab and writes a reference `packet-path.md`; `cleanup.sh` deletes the cluster. The lab needs Docker Engine on a Linux machine (or an Ubuntu 24.04 VM) with internet access and about 6 GB of free RAM. The scripts were authored on a machine without Docker and have not been run end to end; see the lab README.

The website will offer **SIM-K8S** in-browser simulations for the cluster-level parts of this course. When the CNI simulation is available, use it to replay the packet path without a cluster; it does not replace the packet capture, which is the point of this lesson.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | How to check and fix |
|---|---|---|
| Nodes `NotReady` on a new cluster | No CNI configuration on the nodes | `kubectl describe node` (message mentions the CNI), `ls /etc/cni/net.d` on the node; install a CNI |
| CNI installed but its pod CIDR differs from the cluster's | The CNI uses its own range, or `--pod-network-cidr` was set differently | Compare `kubectl get node -o jsonpath='{.items[*].spec.podCIDR}'` with the CNI's configured range |
| Two CNIs installed | Both write config into `/etc/cni/net.d`; the lexically first file wins | One CNI per cluster; remove the leftover file and DaemonSet |
| NetworkPolicy "does nothing" | The CNI does not implement policy (Flannel alone) | Test with a deny policy; use a policy-capable CNI or add one |
| Large transfers hang, small ones work | Pod MTU too large for the underlay path after encapsulation | Compare MTUs; test with `ping -M do -s`; fix the CNI MTU; allow ICMP "fragmentation needed" |
| Pods on the same node talk, cross-node does not | Overlay port blocked between nodes, or routes missing | Capture on node `eth0` for UDP 8472; allow it in node firewalls and security groups |
| Node reaches no pods after a firewall change | The firewall blocks the CNI interfaces | Allow traffic on `cilium_host` and `lxc*` (or the plugin's interfaces) |
| Reading `iptables-save` to find a Cilium problem | The eBPF data plane does not use those rules for pod traffic | Use `cilium status`, `hubble observe`, `bpftool` |
| Treating the Service IP as a pingable host | It exists only in translation rules | Test with the Service port using `curl`, not `ping` |

A short order of checks for "pod A cannot reach pod B": (1) both have IPs and are `Running`; (2) same node? If yes, look at the veth, policy and the local data plane; (3) different nodes? Capture on the source node's `eth0` for the encapsulation; (4) does it arrive on node B's `eth0`? If not, the underlay or a node firewall is at fault; (5) does it reach B's tunnel device and veth? If yes but the pod does not answer, look at policy and the pod itself. C15-L12 turns this into a full outside-in method, and C15-L28 covers platform-level CNI faults.

## 10. Best practices

- Choose the CNI **before** you build the cluster and record why: policy support, data plane, kernel requirements, upgrade path, who supports it.
- Plan address ranges up front: non-overlapping node, pod and service ranges, sized for growth (use the 2^(node-mask - cluster-mask) calculation).
- Prefer a policy-capable CNI. Test enforcement as part of cluster acceptance, not by assuming.
- Keep the CNI's version in step with the Kubernetes version; read its upgrade notes. A CNI upgrade is a node-networking change.
- Pin chart and image versions in automation; do not install "latest" into a cluster you must reproduce.
- Document where to look: the three captures (pod side, tunnel device, underlay) and the flow tool for your CNI belong in the runbook.
- Do not adopt archived projects (Weave Net, DEP-08) for new clusters; plan migrations away from them.
- Allow the overlay port between nodes in firewalls and cloud security groups, and allow ICMP "fragmentation needed".

## 11. Knowledge check

1. Which of the following is **not** one of the three requirements of the Kubernetes network model? (a) every pod has its own IP; (b) pods reach all other pods without NAT; (c) every pod gets a public internet address; (d) node agents can reach pods on their node.
2. A new kubeadm cluster has healthy control-plane pods but all nodes are `NotReady` with a message that the CNI plugin is not initialised, and CoreDNS is `Pending`. What is missing and what do you do?
3. A cluster is created with pod CIDR `10.244.0.0/20` and the default per-node mask `/24`. How many nodes can receive a pod range? What happens to the next node?
4. The underlay MTU is 1500 and the CNI uses VXLAN. What is the largest sensible pod MTU, and how did you calculate it? What if the underlay is 1400?
5. (Scenario) After a cluster build, `kubectl get networkpolicy` lists your deny rules, but a test pod still reaches the protected pod. The cluster runs Flannel only. Explain, and give two ways to fix it.
6. (Read the capture) On a node's `eth0` you capture `UDP <nodeA>.<p> > <nodeB>.8472` with a VXLAN header and an inner `10.244.1.5.<p> > 10.244.2.9.8080 Flags [S]`. Name the data-plane type, the two things the underlay network can see, and the one thing it cannot.
7. Compare overlay and native routing: give one reason to choose each.
8. How do you find which host-side veth interface belongs to a given pod? Write the two commands (one inside the pod, one on the node).
9. Why does `ping <ClusterIP>` usually fail even though `curl <ClusterIP>:<port>` works?
10. Where, in the lab, would you look first to find out *why* a flow was dropped, and what does the output tell you that `tcpdump` cannot?

Answers are in `exercises/L10_answers.md`.

## 12. Practical assignment

**Scenario.** Brewbase's platform team will adopt a CNI for its shared development clusters. You must prove, on a disposable kind cluster, that you can build the pod network from nothing and explain it.

**Task.** Complete C15-LAB10, then deliver `packet-path.md` containing:

1. The cluster's three address ranges (node network, pod CIDR per node, service CIDR) as you observed them.
2. The annotated packet path from the client pod to the server pod with **every hop named**, using the real addresses and interface names from your own captures (at least: pod `eth0`, host veth end, routing or eBPF decision, tunnel device, node `eth0`, and the same hops back up on the destination node).
3. The command you ran and the evidence line for each capture point (pod side, tunnel device, underlay).
4. The result of the deny-policy test and what it proves about the CNI.
5. Five sentences recommending overlay or native routing for a cluster on a network you do not control, with the MTU number you would set.

**Acceptance criteria** (`check.sh` verifies the technical ones): all three nodes `Ready`; a cross-node request succeeds; `cilium_vxlan` exists on the workers; kindnet is not running; a deny policy blocks traffic and its removal restores it; `packet-path.md` mentions both pod IPs, both node IPs and the tunnel device. Hints are in `exercises/L10_hints.md` and a reference solution is in `exercises/L10_solution.md`.

## 13. Lesson summary

- The model: every pod has an IP, pods reach pods without NAT, and node agents reach their pods. How packets move is left to the plugin.
- Three address ranges: node network, pod CIDR (one block per node), and service CIDR (virtual, exists only in translation rules).
- CNI: the runtime calls a plugin binary (ADD, DEL, CHECK) with configuration from `/etc/cni/net.d`; an agent DaemonSet does the long-running work. No configuration means `NotReady` nodes.
- A pod's `eth0` is one end of a veth pair. On the same node a bridge, routes or eBPF connect the pairs; across nodes packets are routed natively or wrapped in an overlay.
- VXLAN costs about 50 bytes per packet, so a 1500-byte link gives a 1450-byte pod MTU; MTU faults show as "small works, large hangs".
- Flannel alone ignores NetworkPolicy; Calico and Cilium enforce it. Weave Net is archived.
- Trace by capturing at several points; the point where packets stop is the failed hop. Hubble shows flows with pod identities and drop reasons.

## 14. Further learning

Optional.

- **Cilium documentation** (Cilium project, CNCF graduated): https://docs.cilium.io/en/stable/ - read the pages on routing modes, IPAM and Hubble.
- **Kubernetes documentation** (Kubernetes project): https://kubernetes.io/docs/home/ - the Cluster Networking and Network Plugins concepts pages state the model precisely.
- **kind** (Kubernetes SIG Testing): https://kind.sigs.k8s.io/ - the configuration page documents `disableDefaultCNI`, `podSubnet` and `serviceSubnet`.

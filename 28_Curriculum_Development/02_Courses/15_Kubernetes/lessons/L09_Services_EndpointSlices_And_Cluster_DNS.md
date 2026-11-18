---
id: C15-L09
course: C15
module: C15-M3
title: Services, EndpointSlices and cluster DNS
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C15-L04]
environment: local-k8s
cost: "Free"
tools: ["kubectl 1.32+", "kind 0.27+"]
diagrams: []
labs: [C15-LAB09]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Services, EndpointSlices and cluster DNS

## 1. Lesson introduction

A pod has an IP address. It is also temporary: when it restarts, its replacement gets a different IP. When a Deployment scales from one replica to ten, ten pods each have different IPs. When a readiness probe fails, the pod should stop receiving traffic. Nothing in the core pod model handles any of this. Services do.

A Service gives a group of pods a single stable virtual address. It watches pod readiness and updates the routing rules as pods come and go. It can expose those pods inside the cluster, on every node's port, through a cloud load balancer, or via a DNS alias to an external name. All of this happens without changing any pod.

Cluster DNS completes the picture. Instead of remembering `10.96.42.7`, any pod in the cluster can say `brewbase-web.brewbase.svc.cluster.local` and reach the Service, wherever it moves, and regardless of which namespace is making the request.

By the end of this lesson you will understand how traffic actually moves: how kube-proxy translates a Service's virtual IP into pod IPs via iptables or nftables rules, how EndpointSlices track healthy pods, and how CoreDNS resolves names from inside a pod.

**The problem this lesson solves:** hard-coding pod IPs in configuration, writing `localhost` where a Service name belongs, and being confused when DNS works from one namespace but not another.

## 2. Prerequisites

- [C15-L04](L04_Pods_The_Unit_Of_Scheduling.md): pod readiness probes and labels. Services select pods by label and route traffic only to ready ones.
- Basic understanding of TCP/IP: IP addresses, ports, and what a network packet contains.

**Self-check:**

1. A pod has `readinessProbe` configured and fails it. What is its Ready condition? (`False`)
2. A Deployment has `replicas: 3` and uses `app: api` labels. What do all three pods have in common? (They share the same label selector.)
3. What is the difference between a container port and a host port? (A container port is documented metadata; a host port binds that port on the node's IP.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Expose workloads with ClusterIP, NodePort, LoadBalancer, headless and ExternalName Services and choose between them for a given scenario.
2. Explain how selectors, readiness and EndpointSlices determine which pods receive traffic from a Service.
3. Explain how kube-proxy implements Services in iptables and nftables modes.
4. Resolve Services and pods through CoreDNS and explain search domains and ndots.

## 4. Conceptual explanation

### 4.1 What a Service is

A Service is a Kubernetes API object that defines three things: which pods to route to (a label selector), which port to listen on (a virtual port on the Service's cluster IP), and how to route (the Service type). The API server assigns a stable virtual IP, called the ClusterIP, from the service CIDR range. That IP never changes for the lifetime of the Service.

The ClusterIP itself is not reachable on any real interface. It is a fiction maintained by kube-proxy: on every node, kube-proxy programs rules that intercept packets destined for the ClusterIP and NAT them to one of the healthy pod IPs before they leave the node's routing stack.

```
Client pod ──► ClusterIP:port ──► kube-proxy rule ──► pod A IP:targetPort
                                                   └──► pod B IP:targetPort
                                                   └──► pod C IP:targetPort
```

### 4.2 Service types

| Type | Who can reach it | Use case |
|---|---|---|
| **ClusterIP** (default) | Pods inside the cluster only | Internal services: databases, caches, internal APIs |
| **NodePort** | Any host that can reach a cluster node on the node's port (30000–32767) | Development, on-prem without a cloud LB |
| **LoadBalancer** | Any host with network access to the cloud LB's external IP | Production ingress point; delegates to a cloud-provider controller |
| **ExternalName** | Pods inside the cluster (returns a CNAME) | Aliases an external DNS name inside the cluster (e.g., migrating from an RDS hostname) |
| **Headless** (ClusterIP: None) | Pods inside the cluster (returns A records per pod) | StatefulSets, service discovery where clients need real pod IPs |

**port vs targetPort vs nodePort:**

- `port`: the port on the Service's ClusterIP (what clients connect to).
- `targetPort`: the port on the pod the traffic is forwarded to. Can be a name matching a named container port.
- `nodePort`: the port allocated on every node's IP for a NodePort or LoadBalancer Service (auto-assigned in 30000–32767 or set manually).

**Named ports** let you change the pod's container port without updating the Service: use the same name in both `targetPort` and the container's `ports[].name`.

### 4.3 EndpointSlices

When you create a Service with a selector, the endpoint controller continuously reconciles an EndpointSlice object for that Service. EndpointSlices replaced the older Endpoints API (deprecated in 1.33): where Endpoints stored all pod IPs in one object (causing large update storms for big Deployments), EndpointSlices split the backing pods into chunks of at most 100 addresses each.

Each address in an EndpointSlice has a `conditions.ready` field. kube-proxy reads this field and only programs rules for ready endpoints. A pod that fails its readiness probe is removed from EndpointSlices within seconds; a pod that is in the `Terminating` state is kept in the EndpointSlice but marked not ready, so it drains cleanly.

```
kubectl get endpointslices -n brewbase -l kubernetes.io/service-name=brewbase-web
```

### 4.4 kube-proxy modes

**iptables mode (the long-standing default):** kube-proxy writes an iptables DNAT rule for each Service in the PREROUTING and OUTPUT chains. When a packet arrives for the ClusterIP, the rule rewrites the destination to a randomly selected ready pod IP. The kernel's connection-tracking module (conntrack) ensures subsequent packets for the same connection hit the same pod. iptables rules are O(n) to evaluate across n Services.

**nftables mode (default in Kubernetes 1.31+):** kube-proxy uses nftables sets and maps, which are hash-based and O(1) for lookup. The semantics are the same; nftables is faster and more maintainable for large clusters.

**eBPF replacements (overview):** Cilium (covered in L10) and other CNIs can replace kube-proxy entirely using eBPF programs attached in the kernel. They bypass the iptables/nftables layers altogether, reducing latency and improving scalability. When Cilium's kube-proxy replacement is active, `kube-proxy` does not run.

**sessionAffinity, internalTrafficPolicy, externalTrafficPolicy:**

- `sessionAffinity: ClientIP` pins a client's connections to the same pod for `timeoutSeconds`.
- `internalTrafficPolicy: Local` routes in-cluster traffic only to pods on the same node (saves a network hop).
- `externalTrafficPolicy: Local` for NodePort/LoadBalancer: the node forwards to local pods only, preserving the client's real source IP (but traffic is not balanced evenly if pods are unevenly distributed).
- `trafficDistribution: PreferClose` (1.31 alpha): prefer topologically close endpoints; not a strict guarantee.

### 4.5 CoreDNS and cluster DNS

CoreDNS is a Deployment in the `kube-system` namespace exposed as a ClusterIP Service (`kube-dns`). Every pod's `/etc/resolv.conf` is written by the kubelet at pod start to point at this Service IP.

**DNS name formats:**

| Record | Resolves to | Example |
|---|---|---|
| `<service>.<namespace>.svc.cluster.local` | Service ClusterIP (or pod IPs for headless) | `brewbase-web.brewbase.svc.cluster.local` |
| `<service>.<namespace>` | (via search list) Same Service | Shorter form from pods in same namespace |
| `<service>` | (via search list) Same Service if same namespace | Shortest form |
| `<pod-ip>.<namespace>.pod.cluster.local` | Pod IP | `10-244-1-5.brewbase.pod.cluster.local` |

**Search domains and ndots:**

A pod's `/etc/resolv.conf` has:
```
search brewbase.svc.cluster.local svc.cluster.local cluster.local
options ndots:5
```

`ndots:5` means: if the name has fewer than 5 dots, try each search domain before treating the name as absolute. `brew-db` has zero dots, so it tries `brew-db.brewbase.svc.cluster.local` first, which works inside the same namespace. `api.example.com` has two dots, so it tries `api.example.com.brewbase.svc.cluster.local` first (which fails), then `api.example.com.svc.cluster.local`, then `api.example.com.cluster.local`, then finally `api.example.com`. This causes unexpected latency for external DNS lookups from inside pods.

**Headless Services and StatefulSets:**

A headless Service (`clusterIP: None`) does not get a ClusterIP. Instead, CoreDNS creates an A record per ready pod, returning a set of real pod IPs. StatefulSets create pods with stable DNS names: `<pod>.<service>.<ns>.svc.cluster.local` resolves to that specific pod's IP, enabling peer discovery.

### Key terms

| Term | Definition |
|---|---|
| **ClusterIP** | Virtual IP assigned to a Service, stable for the Service's lifetime |
| **EndpointSlice** | API object tracking the ready pod IPs and ports backing a Service |
| **kube-proxy** | Node-level agent that programs iptables/nftables to implement Service routing |
| **CoreDNS** | Cluster DNS server; resolves Service names and pod names to IPs |
| **headless Service** | Service with `clusterIP: None`; CoreDNS returns per-pod A records |
| **ndots** | Resolver threshold; if a name has fewer dots, search domains are tried first |
| **sessionAffinity** | Pin connections from one client IP to one pod |
| **externalTrafficPolicy** | Whether NodePort/LB traffic is forwarded across nodes or kept local |

## 5. Architecture and working principles

```mermaid
%% C15-D07 Service to EndpointSlice to pod with kube-proxy rules
sequenceDiagram
    participant P as Client Pod
    participant KP as kube-proxy (nftables)
    participant E as EndpointSlice controller
    participant D as CoreDNS
    participant T as Target Pod

    P->>D: DNS: brewbase-web.brewbase.svc.cluster.local
    D-->>P: 10.96.42.7 (ClusterIP)
    P->>KP: TCP SYN to 10.96.42.7:80
    KP-->>P: DNAT → 10.244.1.5:8080 (ready pod)
    P->>T: TCP SYN to 10.244.1.5:8080
    T-->>P: SYN-ACK
    Note over E,KP: When pod fails readiness,<br/>E removes it from EndpointSlice;<br/>KP removes the DNAT rule.
```

## 6. Real-world engineering examples

**Example 1 – Database headless Service for PostgreSQL:**

A PostgreSQL primary/replica setup uses a headless Service so application pods can resolve the primary's IP directly (the application driver does its own connection balancing and needs real IPs, not a virtual one that might route to a replica).

**Example 2 – externalTrafficPolicy: Local to preserve client IPs:**

An API behind a LoadBalancer Service must log real client IPs for security auditing. Setting `externalTrafficPolicy: Local` stops the cloud load balancer's traffic from being re-NATted at the node. The load balancer health-checks each node and only sends traffic to nodes that have a ready pod, so the node never drops traffic because there is no local pod.

**Example 3 – ExternalName for gradual migration:**

A legacy application connects to `mysql.brewbase.svc.cluster.local`. During a database migration, an ExternalName Service is created pointing to `mysql-new.example.com`. No application configuration changes; CoreDNS returns the new CNAME transparently.

## 7. Technical demonstration

**Create a ClusterIP Service:**

```bash
kubectl create deployment brewbase-web --image=nginx:1.27 -n brewbase --replicas=3
kubectl expose deployment brewbase-web --port=80 --target-port=80 -n brewbase
```

**Inspect the Service and its EndpointSlice:**

```bash
kubectl get svc brewbase-web -n brewbase -o wide
# NAME            TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)   AGE   SELECTOR
# brewbase-web    ClusterIP   10.96.42.7     <none>        80/TCP    10s   app=brewbase-web

kubectl get endpointslices -n brewbase -l kubernetes.io/service-name=brewbase-web
# NAME                   ADDRESSTYPE   PORTS   ENDPOINTS                            AGE
# brewbase-web-xk7q2    IPv4          80      10.244.0.5,10.244.1.3,10.244.2.1    12s
```

**Scale and watch EndpointSlice update:**

```bash
kubectl scale deployment brewbase-web --replicas=1 -n brewbase
kubectl get endpointslices -n brewbase -l kubernetes.io/service-name=brewbase-web -w
# brewbase-web-xk7q2    IPv4   80   10.244.0.5   30s
```

**Resolve from inside a debug pod:**

```bash
kubectl run -it --rm debug --image=nicolaka/netshoot -n brewbase -- bash
# Inside the pod:
dig brewbase-web.brewbase.svc.cluster.local +short
# 10.96.42.7
dig brewbase-web +short
# 10.96.42.7   (resolved via search domain)
cat /etc/resolv.conf
# search brewbase.svc.cluster.local svc.cluster.local cluster.local
# nameserver 10.96.0.10
# options ndots:5
```

**Inspect nftables rules (on a kind node):**

```bash
docker exec kind-worker nft list table ip kube-proxy
# ... shows maps from service VIPs to pod IPs
```

**Create a NodePort Service:**

```bash
kubectl expose deployment brewbase-web --port=80 --target-port=80 --type=NodePort -n brewbase --name=brewbase-web-np
kubectl get svc brewbase-web-np -n brewbase
# NAME                TYPE       CLUSTER-IP    EXTERNAL-IP   PORT(S)        AGE
# brewbase-web-np     NodePort   10.96.55.1    <none>        80:31245/TCP   5s
# Reachable at <any-node-IP>:31245
```

**Create a headless Service:**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: brewbase-web-headless
  namespace: brewbase
spec:
  clusterIP: None
  selector:
    app: brewbase-web
  ports:
  - port: 80
    targetPort: 80
```

```bash
kubectl apply -f headless.yaml
# From inside a pod:
dig brewbase-web-headless.brewbase.svc.cluster.local +short
# 10.244.0.5   (returns actual pod IPs, not a ClusterIP)
```

## 8. Hands-on lab

**C15-LAB09: Give Brewbase stable names**

In this lab you create Services for each Brewbase component, observe EndpointSlice updates as pods scale and fail readiness, expose the web tier via a LoadBalancer Service using cloud-provider-kind, inspect the nftables rules kube-proxy writes, and resolve all names with `dig` from a netshoot pod.

**Success criteria:** the full Brewbase order flow works across Services with no pod IPs hard-coded, and you can explain each DNS lookup the application makes.

See [labs/LAB09_Give_Brewbase_Stable_Names/README.md](../labs/LAB09_Give_Brewbase_Stable_Names/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `curl <ClusterIP>` works from inside a pod but not from the node | ClusterIP is only translated by kube-proxy on nodes that are running it; test from inside a pod | Test from a pod; verify kube-proxy is running with `kubectl get pods -n kube-system -l k8s-app=kube-proxy` |
| `Connection refused` even though the Service exists | targetPort does not match the container's actual listening port | Check `kubectl get endpoints -n <ns>` for addresses; check container port with `kubectl exec -- ss -tlnp` |
| DNS returns no address | Pod is in a different namespace and using short name | Use FQDN or add the target namespace search domain; check `/etc/resolv.conf` |
| DNS lookup for external domain is slow (~5 s) | ndots:5 causes the resolver to try cluster search domains before going external | Append a dot to make the name absolute: `api.example.com.`; or set `dnsConfig.options ndots:1` on pods |
| Readiness probe passes but pod is not in EndpointSlice | Service selector does not match pod labels | Compare `kubectl get svc -o yaml` selector with `kubectl get pod --show-labels` |
| `externalTrafficPolicy: Local` drops traffic | No pod is running on the node receiving traffic | Set proper pod anti-affinity or use `externalTrafficPolicy: Cluster` if real IP preservation is not required |
| LoadBalancer Service stays `<pending>` | No cloud-provider or load balancer controller installed | In kind, install cloud-provider-kind; in production clusters, ensure the cloud controller manager is running |

## 10. Best practices

1. **Always use Services for pod-to-pod communication**, never hard-code pod IPs in ConfigMaps or env vars.
2. **Use named ports** in both Services and container specs; this lets you change the port number without updating both objects.
3. **Set `externalTrafficPolicy: Local` only when real client IP preservation is required** and you can guarantee even pod distribution, or pair it with PodTopologySpread constraints.
4. **Avoid very short names across namespaces** when ndots latency matters; use FQDNs for cross-namespace calls in performance-sensitive paths.
5. **Watch EndpointSlice age when debugging traffic issues** before looking at anything else; an empty EndpointSlice means the Service has no ready pods, not that routing is broken.
6. **Use headless Services for StatefulSet peer discovery** and for clients (like PostgreSQL drivers) that need to manage their own connection pool across real pod IPs.
7. **Prefer nftables mode** for new clusters (default from 1.31); verify kube-proxy config: `kubectl get configmap kube-proxy-config -n kube-system -o yaml | grep mode`.
8. **Do not delete Services in production without replacing them first**; the ClusterIP is not reusable, and DNS caches in pods may hold the old address for the TTL period (default 30s in CoreDNS).

## 11. Knowledge check

1. A Service has `port: 443` and `targetPort: 8443`. A client connects to the Service. Which port receives the connection on the pod? (`8443`)

2. You create a Service with no selector. What is the effect on its EndpointSlice? (No EndpointSlice is created automatically; you must create an EndpointSlice manually to route traffic anywhere.)

3. A pod makes a DNS query for `postgres`. The pod's namespace is `brewbase`. In what order does the resolver try names with `ndots:5`? (`postgres.brewbase.svc.cluster.local` → `postgres.svc.cluster.local` → `postgres.cluster.local` → `postgres`)

4. What is the difference between a ClusterIP Service and a headless Service in terms of what CoreDNS returns? (ClusterIP Service: a single A record for the virtual IP. Headless: one A record per ready pod IP.)

5. You set `externalTrafficPolicy: Local` on a LoadBalancer Service. A node has no ready pods for that Service. What happens to traffic the cloud LB routes to that node? (The node drops it. The cloud LB should health-check and avoid routing there, but during transitions packets can be dropped.)

6. kube-proxy uses nftables mode. You delete a pod. How quickly are the nftables rules updated? (kube-proxy watches EndpointSlice objects and updates rules within seconds of the EndpointSlice controller marking the pod not-ready, which happens after the readiness probe fails or the pod enters Terminating.)

7. An ExternalName Service points to `db.example.com`. A pod queries `my-db.brewbase.svc.cluster.local`. What does CoreDNS return? (A CNAME record pointing to `db.example.com`; the resolver then resolves that name externally.)

8. What does `sessionAffinity: ClientIP` guarantee? (Connections from the same client IP are always forwarded to the same pod, within the affinity timeout. It does not guarantee stickiness across pod restarts.)

## 12. Practical assignment

Deploy a three-tier version of Brewbase (web, API, database) in a `brewbase` namespace. Each tier must have its own Service. The database tier must use a headless Service. The web tier must be exposed as a LoadBalancer Service using cloud-provider-kind.

Requirements:
- Verify EndpointSlice membership with `kubectl get endpointslices`.
- Scale the API Deployment to zero and confirm the API Service has no ready endpoints.
- From a netshoot pod, resolve all three Service names by their short name, full namespace-qualified name, and FQDN. Record the actual DNS responses.
- Identify the nftables map entry for the web Service's ClusterIP.
- Write a short paragraph explaining what would happen to in-flight connections if you deleted and recreated the web Service.

## 13. Lesson summary

A Service provides a stable virtual IP for a dynamic group of pods. The control-plane endpoint controller tracks pod readiness via EndpointSlices. kube-proxy programs iptables or nftables rules on every node so that packets destined for the ClusterIP are DNAT-ed to a ready pod. Five Service types cover the main exposure patterns: ClusterIP (internal), NodePort (node-level), LoadBalancer (cloud), ExternalName (DNS alias) and headless (direct pod IPs). CoreDNS resolves `<service>.<namespace>.svc.cluster.local` names from every pod, using a search list that makes short names work within the same namespace. The `ndots:5` default causes external lookups to try cluster domains first; use FQDNs or lower ndots for external calls in latency-sensitive paths.

## 14. Further learning

- Kubernetes documentation: [Services](https://kubernetes.io/docs/concepts/services-networking/service/) and [DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/)
- KEP-752: EndpointSlices (explains the transition from the Endpoints API)
- [CoreDNS Kubernetes plugin documentation](https://coredns.io/plugins/kubernetes/)
- Next lesson: [C15-L10 – The pod network: CNI plugins under the hood](L10_The_Pod_Network_CNI_Plugins_Under_The_Hood.md) (how packets actually move between pods)
- [C15-L11 – Gateway API: getting traffic into the cluster](L11_Gateway_API_Getting_Traffic_Into_The_Cluster.md)

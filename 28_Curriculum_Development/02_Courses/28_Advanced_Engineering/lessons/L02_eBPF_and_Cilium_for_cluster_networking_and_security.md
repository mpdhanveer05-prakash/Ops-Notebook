---
id: C28-L02
title: "eBPF and Cilium for cluster networking and security"
course: C28
module: C28-M1
lesson_number: 2
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 170
---

## 1. Lesson introduction

The traditional Kubernetes networking stack — iptables, kube-proxy, IPVS — was designed in an era when clusters had dozens of nodes and hundreds of services. At thousands of services per cluster, iptables rule evaluation becomes a performance bottleneck: each packet must traverse every iptables rule, a linear scan that grows with the number of services. eBPF (extended Berkeley Packet Filter) replaces this linear scan with a constant-time lookup in kernel hash maps. Cilium, a CNCF graduated project, uses eBPF to implement the Kubernetes CNI, replace kube-proxy entirely, enforce network policies at L3/L4/L7, and provide deep flow observability through Hubble — without touching the application code.

## 2. Prerequisites

- C28-L01: Operating Kubernetes as a fleet
- C04-L10: Linux networking fundamentals (iptables, namespaces, veth pairs)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain eBPF programs, maps, the verifier, and the main kernel hook points
2. Deploy Cilium as the CNI with kube-proxy replacement on a kind cluster
3. Write identity-based and L7-aware network policies and observe flows with Hubble
4. Diagnose policy drops (including DNS) from Hubble flow logs and fix them

## 4. Conceptual explanation

### eBPF fundamentals

eBPF is a Linux kernel technology that allows safe, sandboxed programs to run in kernel space without modifying kernel source code or loading kernel modules.

**Key concepts:**

**Programs:** eBPF programs are small C-like functions compiled to eBPF bytecode. They attach to kernel hook points and run when that hook fires.

**Maps:** eBPF maps are key-value stores shared between eBPF programs and userspace. A packet forwarding table in Cilium is an eBPF map — constant-time O(1) lookup versus O(n) iptables scan.

**Verifier:** Before an eBPF program runs, the kernel verifier checks that it terminates (no infinite loops), accesses only allowed memory, and handles all error paths. This makes eBPF safe — a buggy eBPF program is rejected, not loaded.

**JIT:** The kernel just-in-time compiles verified eBPF bytecode to native machine code for the host CPU architecture.

**CO-RE (Compile Once – Run Everywhere):** eBPF programs compiled with CO-RE support can run across different kernel versions without recompilation, by using kernel BTF (BPF Type Format) to adjust struct offsets at load time.

**Main kernel hook points used by Cilium:**

| Hook point | Where | What Cilium does there |
|---|---|---|
| XDP (eXpress Data Path) | Before the kernel network stack | Drop DDoS traffic at wire speed before any processing |
| tc (traffic control) | On network interfaces (tc ingress/egress) | Enforce network policy, NAT, load balancing |
| Socket operations | When a socket connects | Accelerate same-node pod-to-pod via socket redirection |
| kprobes/tracepoints | At arbitrary kernel functions | Hubble flow observation |

### Cilium architecture

```
┌─────────────────────────────────────────────────────────────┐
│ Kubernetes node                                              │
│  ┌────────────┐  ┌────────────┐  ┌────────────────────────┐ │
│  │  Pod A     │  │  Pod B     │  │ cilium-agent (DaemonSet)│ │
│  │            │  │            │  │  - Programs eBPF maps   │ │
│  │  veth0     │  │  veth0     │  │  - Writes policy into   │ │
│  └──────┬─────┘  └──────┬─────┘  │    eBPF maps            │ │
│         │               │        └────────────┬────────────┘ │
│    ┌────▼───────────────▼────┐               │               │
│    │  Linux bridge / eBPF    │◄──────────────┘               │
│    │  (tc eBPF programs)     │                               │
│    └────────────────────────┘                                │
└─────────────────────────────────────────────────────────────┘
```

**Components:**
- `cilium-agent` (DaemonSet): Runs on every node. Watches Kubernetes resources, computes policies, writes eBPF maps.
- `cilium-operator` (Deployment): Runs once per cluster. Manages IP address allocation, cluster-wide resources.
- **Hubble**: Cilium's observability layer. `hubble-relay` aggregates flows from all nodes; `hubble-ui` provides a service map.

**Identity-based policy (not network-location trust)**

Traditional network policies use IP addresses (CIDR-based). Cilium uses **security identities** — a numeric label derived from pod labels. The identity 1234 means "any pod with labels `{app=orders-api, env=production}`". When Pod A sends traffic to Pod B, Cilium's eBPF program checks the identity of the sender, not its IP address. This means policies survive pod restarts (IP changes) without any policy update.

### Installing Cilium with kube-proxy replacement

```bash
# Install Cilium on a kind cluster without a default CNI (not executed — reference)
# kind create cluster --name cilium-lab --config - <<EOF
# kind: Cluster
# apiVersion: kind.x-k8s.io/v1alpha4
# networking:
#   disableDefaultCNI: true  # Required for Cilium
#   kubeProxyMode: "none"    # Required for kube-proxy replacement
# nodes:
#   - role: control-plane
#   - role: worker
#   - role: worker
# EOF

# Install Cilium via Helm
# helm repo add cilium https://helm.cilium.io/
# helm install cilium cilium/cilium \
#   --namespace kube-system \
#   --set kubeProxyReplacement=true \
#   --set k8sServiceHost=kind-cilium-lab-control-plane \
#   --set k8sServicePort=6443 \
#   --set hubble.relay.enabled=true \
#   --set hubble.ui.enabled=true

# Verify Cilium is healthy
# cilium status --wait
# Expected: All agents OK, Hubble relay connected

# Verify kube-proxy replacement
# kubectl -n kube-system exec -it ds/cilium -- cilium-dbg status | grep -i kubeproxy
# Expected: KubeProxyReplacement: True
```

### Writing Cilium network policies

**L3/L4 policy: allow orders-api to reach postgres**

```yaml
# Standard Kubernetes NetworkPolicy (Cilium enforces these)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: orders-api-to-postgres
  namespace: orders
spec:
  podSelector:
    matchLabels:
      app: postgres
  policyTypes:
    - Ingress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app: orders-api
      ports:
        - protocol: TCP
          port: 5432
```

**L7 HTTP policy (CiliumNetworkPolicy): allow only POST /reservations**

```yaml
# CiliumNetworkPolicy: enforce L7 HTTP method and path
apiVersion: "cilium.io/v2"
kind: CiliumNetworkPolicy
metadata:
  name: worker-to-inventory-api
  namespace: orders
spec:
  endpointSelector:
    matchLabels:
      app: inventory-api
  ingress:
    - fromEndpoints:
        - matchLabels:
            app: worker
      toPorts:
        - ports:
            - port: "8080"
              protocol: TCP
          rules:
            http:
              - method: "POST"
                path: "/reservations"
              - method: "GET"
                path: "/health"
```

**L7 DNS policy: allow only specific DNS names**

```yaml
# CiliumNetworkPolicy: DNS-aware egress policy
apiVersion: "cilium.io/v2"
kind: CiliumNetworkPolicy
metadata:
  name: orders-api-egress-dns
  namespace: orders
spec:
  endpointSelector:
    matchLabels:
      app: orders-api
  egress:
    # Allow DNS resolution
    - toEndpoints:
        - matchLabels:
            "k8s:io.kubernetes.pod.namespace": kube-system
            "k8s:k8s-app": kube-dns
      toPorts:
        - ports:
            - port: "53"
              protocol: ANY
          rules:
            dns:
              - matchPattern: "*.orders.svc.cluster.local"
              - matchPattern: "*.kube-system.svc.cluster.local"
    # Allow egress to matched DNS names only
    - toFQDNs:
        - matchPattern: "kafka.orders.svc.cluster.local"
      toPorts:
        - ports:
            - port: "9092"
```

### Diagnosing policy drops with Hubble

```bash
# Install Hubble CLI (not executed — reference)
# HUBBLE_VERSION=$(curl -s https://raw.githubusercontent.com/cilium/hubble/main/stable.txt)
# curl -L --remote-name-all https://github.com/cilium/hubble/releases/download/$HUBBLE_VERSION/hubble-linux-amd64.tar.gz
# tar xzf hubble-linux-amd64.tar.gz
# mv hubble /usr/local/bin/

# Port-forward Hubble relay
# kubectl port-forward -n kube-system svc/hubble-relay 4245:80 &
# hubble observe --follow

# Filter for policy drops only
# hubble observe --follow --verdict DROPPED

# Filter for a specific source pod
# hubble observe --follow --from-pod orders/orders-api-7d8b4f5c9-xk2zp

# Filter for DNS drops
# hubble observe --follow --verdict DROPPED --protocol DNS

# Common Hubble output for a policy drop:
# Sep  1 10:15:32.123: orders/orders-api-7d8b4f5c9-xk2zp:52312 (ID:1234)
#   <> kube-system/kube-dns-5c469957b4-2nqfh:53 (ID:5678)
#   DROPPED (Policy denied (L3-L4))

# The fix: check that the DNS egress rule allows kube-dns pods
# and that the policy selector matches the pod's actual labels
```

**Common troubleshooting patterns:**

| Symptom | Hubble observation | Root cause | Fix |
|---|---|---|---|
| Pod cannot resolve DNS | DROPPED from pod to kube-dns:53 | Missing DNS egress policy | Add egress rule for kube-dns namespace |
| Pod cannot reach Kafka | DROPPED from pod to kafka:9092 | FQDN policy not matching actual hostname | Verify `matchPattern` matches the full FQDN |
| L7 policy drops all traffic | DROPPED at L7 | Missing health check endpoint in HTTP policy | Add `GET /health` to the HTTP rules |
| Hubble shows no flows | Hubble relay disconnected | cilium-agent not running on all nodes | `kubectl rollout restart ds/cilium` |

## 5. Architecture and working principles

```mermaid
graph TD
    POD_A["Pod A (orders-api)\nIdentity 1234"]
    POD_B["Pod B (postgres)\nIdentity 5678"]
    EBPF["eBPF program\n(tc hook on veth)"]
    POLICY_MAP["eBPF policy map\n{1234 → 5678: allow port 5432}"]
    HUBBLE["Hubble\n(flow observation)"]

    POD_A -->|"TCP SYN to :5432"| EBPF
    EBPF -->|"lookup sender identity"| POLICY_MAP
    POLICY_MAP -->|"allow"| POD_B
    EBPF -->|"emit flow event"| HUBBLE
```

## 6. Lab: C28-LAB02 — The policy that broke DNS

**Objective:** Starting from a broken environment (Cilium installed with an incorrect zero-trust policy set), diagnose DNS and RabbitMQ flow drops using Hubble, fix the policies, and add an L7 HTTP rule.

```bash
# Starting environment (not executed — reference)
# A kind cluster has Cilium and Hubble installed.
# Brewbase is deployed and all pods are Running.
# A zero-trust policy set has been applied that denies everything by default.
# Orders service is failing with "connection refused" to kafka:9092
# Worker is failing with "i/o timeout" — DNS resolution failing

# Diagnostic steps:
# 1. Check which pods are failing
# kubectl get pods -n orders
# kubectl logs -n orders orders-api-xxx --tail=20

# 2. Observe Hubble flow drops
# hubble observe --follow --verdict DROPPED -n orders

# 3. Find DNS drops
# hubble observe --follow --verdict DROPPED --protocol DNS
# → Expect to see: orders-api DROPPED to kube-dns:53

# 4. Find kafka drops
# hubble observe --follow --verdict DROPPED --from-label app=orders-api
# → Expect to see: orders-api DROPPED to kafka:9092

# 5. Fix the DNS policy by adding:
# kubectl apply -f policies/allow-dns-egress.yaml

# 6. Fix the Kafka policy by adding:
# kubectl apply -f policies/allow-orders-to-kafka.yaml

# 7. Add L7 HTTP policy for worker → inventory-api
# kubectl apply -f policies/worker-inventory-l7.yaml

# 8. Verify all flows are now allowed
# hubble observe --follow -n orders
# → All flows should show FORWARDED

# 9. Test that the L7 policy blocks non-POST methods
# kubectl exec -n orders deploy/orders-api -- curl -X DELETE http://inventory-api:8080/reservations/1
# → Expected: 403 Forbidden (blocked by L7 policy)
```

**Success criteria:** Hubble shows no DROPPED flows for Brewbase components. Orders can be created end-to-end. `curl -X DELETE` to inventory-api/reservations is blocked with 403.

## 7. Real-world engineering examples

**Datadog:** Datadog uses Cilium as the CNI for their cloud environments, replacing iptables-based kube-proxy. At their scale (10,000+ services), iptables rule evaluation became a measurable bottleneck during service mesh health checks. With Cilium's eBPF-based kube-proxy replacement, service IP lookup is a hash map operation — constant time regardless of the number of services. Their measured improvement: 60% reduction in network-related CPU overhead at high service count.

**Adobe:** Adobe uses Cilium's L7 HTTP policies to enforce API-level zero-trust: no service can call another service's internal endpoints. Every service-to-service call goes through Hubble for observability. When an incident occurs involving unexpected cross-service traffic (a misconfigured service calling another's admin endpoint), Hubble flow logs provide immediate forensic evidence.

**Indian fintech (hypothetical):** An RBI-regulated payment processor needed to prove to auditors that their payment processing pods never communicate directly with their marketing analytics pods — required by their data-separation policy. With traditional iptables, this required maintaining hundreds of CIDR rules that changed every pod restart. With Cilium's identity-based policies, the rule is `from: matchLabels: {team: payments} to: matchLabels: {team: payments}` — it survives all pod restarts and IP changes automatically.

## 8. Knowledge check

1. eBPF's verifier provides safety by:

   a) Running eBPF programs in a sandboxed virtual machine that isolates them from kernel memory
   b) Statically analysing each eBPF program before it loads to verify it terminates, never accesses out-of-bounds memory, and handles all error paths — this analysis rejects malformed or malicious programs before they run; the verifier proves properties by exhaustive path analysis (bounded by the loop unrolling requirement: eBPF cannot have unbounded loops); a program that the verifier rejects never runs in the kernel; this is what makes eBPF safe to use by unprivileged operators without risking kernel panics — the worst outcome of a bad eBPF program is a "rejected by verifier" error, not a kernel crash
   c) Signing each eBPF program with a cryptographic key before it is loaded
   d) Intercepting all system calls made by the eBPF program and validating each one

2. Cilium uses security identities (rather than IP addresses) for policy enforcement because:

   a) IP addresses in Kubernetes are too long (IPv6) for eBPF maps to store efficiently
   b) Pod IP addresses change on every pod restart; basing policy on IPs would require a policy update every time a pod is rescheduled; Cilium derives a numeric identity from the pod's labels (e.g., identity 1234 = any pod with labels `{app=orders-api, env=production}`); when a pod restarts on a different node with a different IP, its identity stays 1234 because its labels are unchanged; the eBPF policy map (identity → allowed identities) requires no update; this identity-based approach is also more expressive — policy says "allow pods labelled orders-api to reach pods labelled postgres on port 5432", which is a business intent, not a network address
   c) eBPF maps cannot hold IP addresses as keys; they must use 32-bit integers
   d) IP-based policies require kernel module installation, while identity-based policies do not

3. The correct way to diagnose a Kubernetes DNS resolution failure caused by a Cilium network policy is:

   a) Run `kubectl exec -- nslookup` and add `-v9` verbose flag to see which DNS server was queried
   b) Run `hubble observe --follow --verdict DROPPED --protocol DNS` — this shows all DNS packets that Cilium dropped; a DNS resolution failure caused by policy shows as a DROPPED flow from the failing pod to `kube-system/kube-dns:53`; the fix is to add an egress policy that explicitly allows the failing pod to send UDP/TCP port 53 to pods with label `k8s:k8s-app=kube-dns` in the `kube-system` namespace; this is the most common first-day Cilium mistake: a "default deny all egress" policy blocks DNS, which breaks name resolution for all services
   c) Check the CoreDNS ConfigMap for a misconfigured upstream resolver
   d) Run `kubectl get networkpolicies -A` to list all policies and look for one that restricts DNS

4. Cilium's kube-proxy replacement improves performance at large service count because:

   a) Cilium uses a faster network driver (DPDK) instead of the Linux kernel network stack
   b) kube-proxy implements Service IP load balancing via iptables rules — one rule chain per Service/Endpoint combination; with 10,000 services and 5 endpoints each, every packet traverses up to 50,000 iptables rules in a linear scan; Cilium replaces this with an eBPF map lookup — the destination IP is a key in a hash map, and the lookup is O(1) regardless of the number of services; at 10,000 services, the difference between O(n) iptables and O(1) eBPF is a measured reduction in packet processing latency and CPU overhead; Cilium also optimises same-node pod-to-pod traffic via socket redirection, bypassing the network stack entirely for intra-node communication
   c) Cilium runs in DPDK (kernel bypass) mode, avoiding all Linux kernel network processing
   d) Cilium caches iptables rules in memory for faster lookup instead of re-evaluating the full chain

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Install Cilium on a kind cluster with `disableDefaultCNI: true` and `kubeProxyMode: none`. Verify with `cilium status --wait` that all agents are healthy. Verify kube-proxy replacement is active. Install Hubble and open the Hubble UI to observe cluster flows.
2. Deploy Brewbase to the cluster. Write a default-deny CiliumNetworkPolicy for the `orders` namespace. Observe in Hubble that all intra-namespace traffic is now dropped. Add specific allow policies: (a) orders-api → postgres:5432; (b) orders-api → kafka:9092; (c) all pods → kube-dns:53; (d) worker → inventory-api POST /reservations and GET /health. Verify Hubble shows FORWARDED for all these flows.
3. Inject a fault: add a pod to the `orders` namespace with the label `app=attacker`. Attempt to call `DELETE http://inventory-api:8080/reservations/1` from the attacker pod. Observe in Hubble that the L7 policy blocks the DELETE. Write a brief (200 words) explaining how identity-based L7 policy enforcement is stronger than IP-based policy for this scenario.

## 10. Lesson summary

eBPF is a Linux kernel technology enabling safe, sandboxed programs to run in kernel space. The verifier statically checks all programs before loading; maps provide constant-time key-value storage. Cilium uses eBPF to replace kube-proxy (O(1) Service IP lookup vs O(n) iptables scan), enforce L3/L4/L7 network policies using security identities (not IP addresses), and observe flows with Hubble. Installing Cilium requires a cluster with no default CNI (`disableDefaultCNI: true`) and kube-proxy mode disabled. The most common first-day Cilium mistake: a default-deny policy blocks DNS (kube-dns port 53) — always add an explicit DNS egress policy. Diagnose policy drops with `hubble observe --follow --verdict DROPPED`.

## 11. Further learning

- [Cilium documentation](https://docs.cilium.io/)
- [Hubble documentation](https://docs.cilium.io/en/stable/observability/hubble/)
- [eBPF.io: Learning eBPF](https://ebpf.io/get-started/)
- [CiliumNetworkPolicy specification](https://docs.cilium.io/en/stable/security/policy/)
- [Cilium kube-proxy replacement](https://docs.cilium.io/en/stable/network/kubernetes/kubeproxy-free/)

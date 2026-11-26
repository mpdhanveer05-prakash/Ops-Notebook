---
id: C26-L14
title: "Service mesh concepts and Istio"
course: C26
module: C26-M4
lesson_number: 14
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 130
---

## 1. Lesson introduction

A service mesh adds a networking layer to every service in a cluster: mutual TLS authentication (mTLS) encrypts and authenticates all service-to-service traffic; traffic management policies control how traffic flows between services; observability telemetry (metrics, traces, logs) is collected automatically without changing application code. This lesson teaches the core service mesh concepts through Istio — the most widely deployed service mesh — using Istio's ambient mode, which removes the sidecar proxy requirement that made earlier Istio versions expensive to operate.

## 2. Prerequisites

- C26-L06: API gateways, rate limiting and edge traffic
- C15-L13: Kubernetes network policies and service accounts

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain what a service mesh provides beyond Kubernetes networking and why it matters
2. Describe Istio ambient mode: ztunnel (L4), waypoint (L7), and when each is needed
3. Configure PeerAuthentication (mTLS) and AuthorizationPolicy for zero-trust networking
4. Identify when to adopt a service mesh and what it cannot replace

## 4. Conceptual explanation

### What Kubernetes networking does not provide

Kubernetes provides:
- Pod-to-pod connectivity (via CNI plugins: Cilium, Calico)
- Service discovery (kube-dns, ClusterIP)
- NetworkPolicy for IP-level L3/L4 traffic control

Kubernetes does not provide:
- **mTLS** — traffic between pods is unencrypted by default; any pod in the cluster can send traffic to any other pod
- **Traffic management** — weighted routing, canary deployments, retries, timeouts at the HTTP level are not part of Kubernetes core
- **Observability** — `GET /api/v1/orders` is not visible to Kubernetes; the network layer sees TCP bytes, not HTTP requests
- **Identity-based authorization** — NetworkPolicy operates on IPs and ports, not on service identity

A service mesh provides all of these.

### Istio architecture: sidecar vs. ambient mode

**Sidecar mode (Istio classic):** An Envoy proxy is injected as a sidecar container into every pod. The sidecar intercepts all inbound and outbound traffic. This is powerful but expensive: each pod carries an extra container (~50MB), the sidecar adds ~1ms latency, and misconfigured sidecar injection can break pods.

**Ambient mode (Istio 1.22+, stable):** Istio ambient mode removes the per-pod sidecar. Instead:

- **ztunnel** (node-level L4 proxy): One `ztunnel` DaemonSet pod per node handles mTLS encryption/authentication for all pods on that node. All pods automatically get mTLS (encrypted, authenticated) traffic — no sidecar needed.
- **waypoint proxy** (namespace-level L7 proxy): An optional per-namespace (or per-service) Envoy proxy for L7 features: HTTP traffic management, retries, timeouts, header manipulation. Deployed only for namespaces that need L7 features.

```
Traffic flow in ambient mode:

Pod A → ztunnel (node A, L4 mTLS) → ztunnel (node B, L4 mTLS) → Pod B
                                         ↕ (if L7 needed)
                                    waypoint proxy (namespace B)
```

This means: get mTLS for free (ztunnel) with zero application or pod changes; add L7 features (retries, canary, header routing) only where needed via waypoint.

### Enabling Istio ambient mode

```bash
# Install Istio with ambient profile (not executed — lab reference)
# istioctl install --set profile=ambient

# Enable ambient mode for the brewbase namespace (no pod restarts needed)
# kubectl label namespace brewbase istio.io/dataplane-mode=ambient

# Check ztunnel is running (one per node)
# kubectl get pods -n istio-system -l app=ztunnel

# Deploy a waypoint for L7 features (optional — only if needed)
# istioctl waypoint apply -n brewbase
```

After labelling the namespace, all pods in `brewbase` get mTLS automatically — traffic between `orders-api` and `inventory-api` is encrypted and authenticated. No application changes.

### PeerAuthentication — requiring mTLS

```yaml
# Require mTLS for all traffic in the brewbase namespace
apiVersion: security.istio.io/v1
kind: PeerAuthentication
metadata:
  name: default
  namespace: brewbase
spec:
  mtls:
    mode: STRICT         # reject plaintext traffic; only mTLS allowed
```

STRICT mTLS means: any service attempting to connect to `orders-api` without a valid Istio-issued certificate will be rejected. This includes services from outside the mesh (no certificate) and misconfigured services.

### AuthorizationPolicy — zero-trust networking

NetworkPolicy allows/denies by IP and port. AuthorizationPolicy allows/denies by identity — the service account of the caller — and by HTTP attributes (method, path, headers):

```yaml
# Allow only inventory-api to call orders-api
apiVersion: security.istio.io/v1
kind: AuthorizationPolicy
metadata:
  name: orders-api-access
  namespace: brewbase
spec:
  selector:
    matchLabels:
      app: orders-api
  action: ALLOW
  rules:
    - from:
        - source:
            principals:
              - "cluster.local/ns/brewbase/sa/inventory-api"   # inventory-api's service account
              - "cluster.local/ns/brewbase/sa/payments-api"
      to:
        - operation:
            methods: ["GET", "POST"]
            paths: ["/api/v1/orders/*"]
```

This policy says: only pods with the `inventory-api` or `payments-api` service account may call `GET/POST /api/v1/orders/*` on `orders-api`. All other traffic is denied (Istio deny-by-default when any `ALLOW` policy exists for a workload).

### Traffic management (with waypoint)

Traffic management features (retries, timeouts, weighted routing, canary) require the waypoint proxy (L7):

```yaml
# VirtualService: 10% of traffic to orders-api v2 (canary)
apiVersion: networking.istio.io/v1
kind: VirtualService
metadata:
  name: orders-api-canary
  namespace: brewbase
spec:
  hosts:
    - orders-api
  http:
    - route:
        - destination:
            host: orders-api
            subset: v1
          weight: 90
        - destination:
            host: orders-api
            subset: v2
          weight: 10

---
# DestinationRule: define v1/v2 subsets
apiVersion: networking.istio.io/v1
kind: DestinationRule
metadata:
  name: orders-api
  namespace: brewbase
spec:
  host: orders-api
  subsets:
    - name: v1
      labels:
        version: v1
    - name: v2
      labels:
        version: v2
```

## 5. Architecture and working principles

```mermaid
graph TD
    OA["orders-api (brewbase ns)"]
    INV["inventory-api (brewbase ns)"]
    PAY["payments-api (brewbase ns)"]
    ZT1["ztunnel (node 1)\n(L4 mTLS)"]
    ZT2["ztunnel (node 2)\n(L4 mTLS)"]
    WP["waypoint proxy\n(brewbase, L7)"]

    OA -->|"plaintext"| ZT1
    ZT1 -->|"mTLS HBONE tunnel"| WP
    WP -->|"L7 routing decision"| ZT2
    ZT2 -->|"plaintext"| INV
    ZT2 -->|"plaintext"| PAY

    style ZT1 fill:#1565c0,color:#fff
    style ZT2 fill:#1565c0,color:#fff
    style WP fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**Lyft's service mesh migration:** Lyft was one of the original contributors to Envoy Proxy (the data plane used by Istio). They adopted a service mesh to solve a specific problem: 300+ microservices communicating over unencrypted HTTP with no identity verification. Any compromised service could call any other. The mesh provided mTLS (encrypted, authenticated) traffic and AuthorizationPolicy (service A can only call service B's specific endpoints) without changing any application code. The observability benefit was secondary but significant: automatic traces across all 300 services without instrumenting each one.

**The Istio performance tax:** An early adopter of Istio sidecar mode measured the sidecar adding 5ms p99 latency per hop. In a chain of 5 services, this added 25ms p99 to end-to-end latency. The team moved to Istio ambient mode, which uses ztunnel (much lighter than a full Envoy sidecar) for L4 and only deploys waypoint proxies where L7 features are needed. The overhead dropped to <1ms per hop.

## 7. Technical demonstration

```bash
# Verify mTLS is active after enabling ambient mode (not executed)
# Install ksniff or use istioctl proxy-config
# istioctl proxy-config listeners orders-api-pod-xxx -n brewbase

# Check PeerAuthentication is STRICT
# kubectl get peerauthentication -n brewbase

# Verify AuthorizationPolicy denies unauthorised access
# kubectl exec -n brewbase -it test-pod -- curl http://orders-api/api/v1/orders
# → Should return: RBAC: access denied (if test-pod service account is not authorised)

# View Istio telemetry in Kiali (service graph UI)
# kubectl port-forward svc/kiali -n istio-system 20001:20001
# → opens http://localhost:20001 showing service-to-service traffic map

# Check ztunnel logs for connection details
# kubectl logs -n istio-system -l app=ztunnel --tail=50
```

## 8. Hands-on lab

**Lab C26-LAB14: Zero-trust with Istio ambient**

Setup: kind cluster with Istio ambient installed, Brewbase microservices deployed.

1. Deploy Brewbase (orders-api, inventory-api, payments-api) without ambient mode. Run `kubectl exec` into a test pod and `curl` orders-api — succeeds (no mTLS).
2. Enable ambient mode: `kubectl label namespace brewbase istio.io/dataplane-mode=ambient`. No pod restarts. Verify ztunnel is running on each node.
3. Apply `PeerAuthentication STRICT` for the `brewbase` namespace. Verify that traffic from a pod outside the mesh (e.g., a curl pod with no Istio identity) is rejected.
4. Apply `AuthorizationPolicy` allowing only `inventory-api` to call `orders-api /api/v1/orders`. Verify: `curl` from inventory-api succeeds; `curl` from payments-api is rejected (RBAC: access denied).
5. Deploy a waypoint for the namespace. Apply a VirtualService for 10/90 canary split to orders-api v1/v2. Send 100 requests and verify ~10% reach v2 (by checking labels on responses).
6. Open Kiali (if available) and view the service graph. Confirm all services show green mTLS indicators.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Setting `PeerAuthentication STRICT` before all services are in the mesh | External services and health checks can't reach pods | Use `PERMISSIVE` mode while migrating; switch to `STRICT` once all services are in the mesh |
| Applying AuthorizationPolicy without testing deny-by-default | Adding any ALLOW policy implicitly denies all other traffic — existing calls may break | Test AuthorizationPolicy in a staging namespace first; add explicit ALLOW rules for all callers |
| Enabling waypoint when only mTLS is needed | Waypoint adds L7 overhead; ztunnel alone is enough for mTLS + AuthorizationPolicy | Use waypoint only when L7 features (retries, canary, header routing) are needed |
| Istio sidecar injection on databases/stateful services | Sidecar intercepts database connections; can break replication protocol detection | Exclude database pods from sidecar injection via namespace label or pod annotation |
| VirtualService without matching DestinationRule subsets | Traffic routing fails silently (falls back to default) | Always define DestinationRule subsets before creating VirtualService subset references |

## 10. Best practices

1. **Start with ambient mode, not sidecar mode** — ambient mode is Istio's current stable architecture; it provides mTLS (ztunnel) with no pod changes and no sidecar overhead; add waypoint only for L7 features.
2. **Enable PERMISSIVE mTLS first, then STRICT** — PERMISSIVE allows both mTLS and plaintext; use it during migration to identify non-mesh callers; switch to STRICT once all callers are verified.
3. **Namespace-scope AuthorizationPolicy** — start with a policy that allows all traffic within the namespace (default allow), then tighten per-service as you understand the actual call graph; don't block first and ask questions later.
4. **Use Kiali for the service graph** — Kiali provides a visual service graph with mTLS status, traffic rates, and error rates; the service graph reveals unexpected call patterns (e.g., services that should not be calling each other).
5. **Don't use Istio as a replacement for application-level authentication** — Istio provides transport-layer identity (which service is calling); application-level identity (which user is calling) still requires JWT validation at the application or gateway layer.

## 11. Knowledge check

1. Istio ambient mode differs from sidecar mode in that:

   a) Ambient mode does not support mTLS; sidecar mode is required for encryption
   b) In sidecar mode, an Envoy proxy container is injected into every pod and intercepts all traffic — this gives full L7 control per pod but adds ~50MB memory and ~1ms latency per sidecar; ambient mode replaces per-pod sidecars with a node-level ztunnel DaemonSet (L4 mTLS for all pods on the node) and an optional namespace-level waypoint proxy (L7 features only where needed); ambient mode gives all pods mTLS with no pod changes, no sidecar overhead, and reduced operational complexity; the tradeoff is that ambient mode requires Kubernetes 1.28+ and Istio 1.22+
   c) Ambient mode runs in user space; sidecar mode runs in kernel space for better performance
   d) Sidecar mode is deprecated; ambient mode is the only supported Istio architecture

2. `PeerAuthentication STRICT` causes Istio to:

   a) Encrypt only traffic leaving the cluster; internal traffic remains plaintext
   b) Reject any connection attempt that does not present a valid Istio-issued mTLS certificate — this ensures that only pods within the mesh (which have been issued a SPIFFE certificate by Istiod) can connect to pods in the namespace; a pod outside the mesh (e.g., a legacy service, a test pod, or an external service) will have its connection rejected with no TLS certificate; PERMISSIVE mode (the default) accepts both mTLS and plaintext, allowing a gradual migration; STRICT mode is the target for zero-trust production namespaces
   c) Encrypts traffic at rest in Kubernetes Secrets and ConfigMaps
   d) Requires all pods to use HTTPS for external API calls

3. Istio AuthorizationPolicy differs from Kubernetes NetworkPolicy in that:

   a) NetworkPolicy operates at L7 (HTTP); AuthorizationPolicy operates at L3/L4 (IP and port)
   b) NetworkPolicy operates at L3/L4 — it allows or denies connections by IP address and port number; it cannot distinguish between two pods on the same IP, or between HTTP GET and POST to the same port; AuthorizationPolicy operates on cryptographic identity — the SPIFFE/SVID identity of the calling pod's service account — and on L7 HTTP attributes (method, path, headers); this means rules like "inventory-api's service account may call GET /api/v1/orders on orders-api; payments-api may call POST /api/v1/orders/charge" are expressible and enforced; Kubernetes NetworkPolicy cannot express identity or HTTP method/path rules
   c) AuthorizationPolicy is evaluated by the ztunnel; NetworkPolicy is evaluated by the waypoint proxy
   d) NetworkPolicy is enforced at the cluster edge; AuthorizationPolicy is enforced at the pod level

4. A waypoint proxy in Istio ambient mode is needed when:

   a) Any pod in the namespace requires encrypted (mTLS) traffic
   b) L7 features are needed: HTTP retries, timeouts, request header manipulation, canary traffic splitting, or HTTP-level metrics (request rates, error rates, latency histograms); ztunnel provides L4 (TCP-level) mTLS and AuthorizationPolicy — this is sufficient for most zero-trust requirements; when a team needs to route 10% of orders-api traffic to a canary version, add retry logic, or see per-path HTTP metrics, a waypoint proxy is needed; the waypoint is deployed per namespace (or per service) and handles only the L7 features; deploying a waypoint for a namespace that needs only mTLS is unnecessary overhead
   c) The namespace contains more than 10 services
   d) The Kubernetes cluster runs multiple Istio installations

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Implement a zero-trust policy for Brewbase's service mesh: (a) enable ambient mode on `brewbase` namespace; (b) apply STRICT mTLS PeerAuthentication; (c) write AuthorizationPolicy rules for all inter-service calls (orders-api ↔ inventory-api ↔ payments-api) allowing only the specific HTTP methods and paths each service needs; (d) deploy a waypoint and implement a canary deployment for orders-api (10% to v2). Document: how many policy rules are needed? What would break if AuthorizationPolicy was set to deny all by default without explicit rules?
2. Research SPIFFE (Secure Production Identity Framework for Everyone) and SPIRE. What is a SPIFFE Verifiable Identity Document (SVID)? How does Istiod issue SVIDs to pods? What is the relationship between a Kubernetes service account and a SPIFFE identity? How often are SVIDs rotated?
3. Research service mesh comparison: Istio vs. Linkerd vs. Cilium Service Mesh. For each, answer: (a) data plane technology (Envoy, Linkerd-proxy, eBPF); (b) mTLS support; (c) L7 traffic management; (d) observability (auto-instrumentation); (e) operational complexity. Which would you choose for Brewbase on Kubernetes 1.30 and why?

## 13. Lesson summary

A service mesh provides what Kubernetes networking does not: mTLS (encrypted, authenticated service-to-service communication), identity-based authorization (which service can call which), L7 traffic management (retries, canary, timeouts), and automatic observability. Istio ambient mode (stable in Istio 1.22+) uses ztunnel (a node-level L4 proxy) for mTLS with no per-pod sidecar overhead; waypoint proxies add L7 features only where needed. `PeerAuthentication STRICT` requires mTLS for all inbound connections. `AuthorizationPolicy` enforces zero-trust: allow only specific service accounts to call specific HTTP methods and paths. mTLS provides transport-layer identity, not application-layer user authentication — JWT validation at the gateway is still required for user identity.

## 14. Further learning

- [Istio ambient mode documentation](https://istio.io/latest/docs/ambient/)
- [Istio security model](https://istio.io/latest/docs/concepts/security/)
- [SPIFFE/SPIRE specification](https://spiffe.io/)
- [Kiali documentation](https://kiali.io/)

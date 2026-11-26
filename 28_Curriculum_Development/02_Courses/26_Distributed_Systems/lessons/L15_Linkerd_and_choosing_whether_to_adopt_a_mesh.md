---
id: C26-L15
title: "Linkerd and choosing whether to adopt a mesh"
course: C26
module: C26-M4
lesson_number: 15
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 110
---

## 1. Lesson introduction

Linkerd is the CNCF graduated alternative to Istio: lighter, simpler, and faster — but with a narrower feature set. Understanding both Linkerd and Istio lets you choose the right mesh for your situation, and understand the cases where no mesh is better than either. This lesson covers Linkerd's architecture (Rust micro-proxy, not Envoy), its deployment model, and the structured decision framework for adopting a service mesh.

> **Note:** Use Linkerd edge releases (e.g., `edge-25.1.3`), not stable releases. Per DEP-13, Linkerd stable-2.x releases require a commercial support contract (Buoyant); edge releases are fully open-source under Apache 2.0.

## 2. Prerequisites

- C26-L14: Service mesh concepts and Istio

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe Linkerd's architecture, including the micro-proxy and the control plane
2. Configure Linkerd on a kind cluster, inject pods, and observe Golden Signal metrics
3. Explain opaque ports and protocol detection and configure them correctly
4. Apply the service mesh decision framework to Brewbase

## 4. Conceptual explanation

### Linkerd architecture

Linkerd uses a Rust-based micro-proxy (linkerd2-proxy) instead of Envoy. The micro-proxy is purpose-built for Linkerd: it has a much smaller footprint (~10MB, vs. Envoy's ~50-100MB), lower latency overhead (~0.5ms vs. ~1ms for Envoy sidecar), and is not extensible (by design — the simplicity is the feature).

**Control plane components:**
- `linkerd-destination`: service discovery and policy distribution to proxies
- `linkerd-identity`: issues mTLS certificates (SPIFFE-compatible SVIDs) to proxies
- `linkerd-proxy-injector`: mutating webhook that injects the proxy sidecar into pods

**Data plane:**
- `linkerd2-proxy`: Rust micro-proxy injected as a sidecar into every pod

```
Pod A
├── app container
└── linkerd-proxy (Rust)
         ↕ mTLS (SPIFFE)
Pod B
├── app container
└── linkerd-proxy (Rust)
```

Linkerd currently uses the sidecar model (like Istio classic), not ambient mode. Linkerd ambient is in development.

### Installing Linkerd (edge release)

```bash
# Install Linkerd CLI (not executed — lab reference)
# curl -sL run.linkerd.io/install | sh
# linkerd version

# Validate the cluster
# linkerd check --pre

# Install Linkerd (edge release — open source)
# linkerd install --set "installNamespace=false" | kubectl apply -f -
# Wait for control plane
# linkerd check

# Install Linkerd Viz (observability: Prometheus + dashboard)
# linkerd viz install | kubectl apply -f -
# linkerd viz check
```

### Injecting workloads

**Annotation-based injection (per-namespace):**

```bash
# Inject all pods in the brewbase namespace
kubectl annotate namespace brewbase linkerd.io/inject=enabled

# Restart pods to pick up injection
kubectl rollout restart deployment -n brewbase
```

After injection, each pod has a `linkerd-proxy` container. Linkerd intercepts all inbound and outbound traffic and applies mTLS automatically.

**Verifying injection:**

```bash
# Check which pods are meshed
linkerd check --proxy -n brewbase

# View proxy status
linkerd viz stat deploy -n brewbase

# Output:
# NAME          MESHED   SUCCESS      RPS   LATENCY_P50   LATENCY_P95   LATENCY_P99
# orders-api      1/1   100.00%   12.3rps          4ms          12ms          23ms
# inventory-api   1/1    99.87%    8.1rps          3ms           9ms          18ms
```

### Golden Signals in Linkerd Viz

Linkerd Viz exposes the four Golden Signals (success rate, RPS, p50/p95/p99 latency) for every meshed service, automatically, without code changes:

```bash
# Service-level golden signals
linkerd viz stat svc -n brewbase

# Route-level golden signals (per HTTP route)
linkerd viz routes deploy/orders-api -n brewbase

# Top live traffic (like top(1) for HTTP)
linkerd viz top deploy/orders-api -n brewbase

# Tap: live request inspection (not sampling — stream of real requests)
linkerd viz tap deploy/orders-api -n brewbase
```

### Opaque ports and protocol detection

Linkerd detects HTTP/1.1 and HTTP/2 (gRPC) protocols by peeking at the first bytes of a connection. For non-HTTP protocols (PostgreSQL, MySQL, MongoDB, Redis/Valkey, Kafka, raw TCP), Linkerd cannot detect the protocol and must be told to treat the port as opaque (pass through the bytes without L7 parsing):

```yaml
# Service annotation: ports 5432 (PostgreSQL) and 6379 (Valkey) are opaque
apiVersion: v1
kind: Service
metadata:
  name: postgres
  namespace: brewbase
  annotations:
    config.linkerd.io/opaque-ports: "5432,6379"
spec:
  ports:
    - port: 5432
      name: postgres
    - port: 6379
      name: valkey
```

Without opaque port configuration, Linkerd may:
- Incorrectly try to parse database wire protocols as HTTP → corrupted connections
- Silently fail mTLS handshakes for non-HTTP protocols

**Always configure opaque ports for:** PostgreSQL (5432), MySQL (3306), MongoDB (27017), Valkey/Redis (6379), Kafka (9092), RabbitMQ (5672).

### Linkerd vs Istio comparison

| Dimension | Linkerd (edge) | Istio (ambient) |
|---|---|---|
| Data plane | Rust micro-proxy (~10MB) | ztunnel (Rust, L4) + Envoy waypoint (L7) |
| mTLS | Yes (sidecar, auto) | Yes (ztunnel, no sidecar) |
| L7 traffic management | Basic (retries, timeouts, traffic splits) | Full (canary, header routing, mirroring) |
| Observability | Golden Signals + Tap | Metrics, traces; Kiali service graph |
| Protocol detection | Yes (HTTP/1.1, HTTP/2); opaque for others | Yes; similar opaque port concept |
| Learning curve | Low | Medium-High |
| Operational complexity | Low | Medium |
| Feature richness | Moderate | High |
| License (control plane) | Apache 2.0 (edge releases) | Apache 2.0 |
| CNCF status | Graduated | Graduated |

### The service mesh adoption decision

A service mesh adds operational complexity. Before adopting one, answer these questions:

1. **Do you have a security requirement for mTLS?** If not, the main benefit is reduced.
2. **Do you have multiple teams operating services in the same cluster?** If yes, AuthorizationPolicy has high value.
3. **Do you have observability gaps?** If you already have OTel instrumentation, the auto-instrumented Golden Signals are less compelling.
4. **Do you have < 20 services?** A mesh adds overhead; manually configure retries and timeouts in each service instead.
5. **Can your team operate the mesh?** A mesh requires understanding proxy injection, certificate rotation, and control plane operations.

**Recommendation for Brewbase:**
- Brewbase development (< 10 services, single team): **no mesh** — add Istio or Linkerd when scaling to production or adding more teams.
- Brewbase production (10+ services, multiple teams, compliance requirements for encryption-in-transit): **Linkerd edge** (simpler, lower overhead) or **Istio ambient** (richer features, no sidecar overhead).

## 5. Architecture and working principles

```mermaid
graph TD
    OA["orders-api\n+ linkerd-proxy"]
    INV["inventory-api\n+ linkerd-proxy"]
    CP["Linkerd Control Plane\n(destination, identity, injector)"]
    VIZ["Linkerd Viz\n(Prometheus + dashboard)"]

    OA -->|"mTLS (SPIFFE)"| INV
    CP -->|"cert distribution\npolicy updates"| OA
    CP -->|"cert distribution\npolicy updates"| INV
    OA -->|"Golden Signals"| VIZ
    INV -->|"Golden Signals"| VIZ

    style CP fill:#1565c0,color:#fff
    style VIZ fill:#2e7d32,color:#fff
```

## 6. Real-world engineering examples

**Shopify's Linkerd adoption:** Shopify adopted Linkerd (then Linkerd 1.x) across its microservices platform in 2017. The key driver was not mTLS (which came later in Linkerd 2.x) but automatic golden-signal observability: every service-to-service call was measured without instrumenting application code. Shopify had hundreds of services; manually instrumenting each one was not feasible. Linkerd provided the observability layer. When Shopify later adopted Istio for more complex traffic management (specifically canary deployments and traffic shadowing), they ran both for a period before fully migrating.

**The "mTLS everywhere" audit:** A financial services company was required by their security audit to prove that all inter-service traffic within their Kubernetes cluster was encrypted. Without a mesh, this required adding TLS to every service's HTTP client and server — hundreds of code changes. With Linkerd (a 2-week project to install and inject all namespaces), they could demonstrate mTLS on all meshed traffic via Linkerd's certificate logs, without changing any application code.

## 7. Technical demonstration

```bash
# After Linkerd installation and namespace injection (not executed):

# Observe Golden Signals for all services
# linkerd viz stat deploy -n brewbase

# Watch live traffic breakdown by route
# linkerd viz routes deploy/orders-api -n brewbase --watch

# Tap: stream live request details (source, destination, path, duration, response code)
# linkerd viz tap ns/brewbase --to deploy/inventory-api

# Check mTLS is active on a specific deployment
# linkerd viz edges deploy/orders-api -n brewbase
# Output shows: src → dst, CLIENT IDENTITY, SERVER IDENTITY (both should show SPIFFE IDs)

# Service profile for retries/timeouts (Linkerd-specific resource)
# linkerd viz profile --tap deploy/orders-api -n brewbase > orders-api-profile.yaml
# Review and apply:
# kubectl apply -f orders-api-profile.yaml
```

## 8. Hands-on lab

**Lab C26-LAB15: Linkerd Golden Signals**

Setup: kind cluster + Linkerd edge + Brewbase microservices.

1. Install Linkerd edge release and Linkerd Viz. Run `linkerd check` to verify all checks pass.
2. Inject the `brewbase` namespace and restart all deployments. Verify all pods show `2/2` containers (app + proxy).
3. Run `linkerd viz stat deploy -n brewbase`. Note success rate, RPS, and p99 latency for each service.
4. Inject a failure: scale inventory-api to 0 replicas. Run orders-api requests that depend on inventory-api. Observe: orders-api success rate drops in `linkerd viz stat`. Restore inventory-api.
5. Use `linkerd viz tap` to stream live requests. Identify: source service, destination service, HTTP method, path, response code. Find a request that received a 500 response.
6. Configure opaque ports for a Valkey deployment (port 6379) using the service annotation. Verify: Linkerd no longer tries to detect HTTP on port 6379; connections succeed.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using Linkerd stable releases (stable-2.x) | Requires Buoyant commercial support contract (DEP-13) | Use edge releases (e.g., `edge-25.1.3`) which are open-source under Apache 2.0 |
| Not configuring opaque ports for databases | Linkerd incorrectly parses database wire protocols; corrupted connections | Add `config.linkerd.io/opaque-ports` annotation to database services |
| Injecting the control plane namespace | Control plane components get proxied; can cause bootstrap deadlocks | Never inject `linkerd` or `linkerd-viz` namespaces |
| Skipping `linkerd check --pre` before install | Installation fails on clusters with incompatible configurations | Always run pre-checks before installing |
| Using Linkerd Tap in production at high RPS | Tap streams all requests; can cause memory pressure on the proxy | Use Tap only for debugging; tap to a specific pod or for < 60 seconds |

## 10. Best practices

1. **Use edge releases** — Linkerd stable releases require a Buoyant commercial support contract per DEP-13; edge releases are Apache 2.0 and production-ready for self-managed deployments.
2. **Configure opaque ports for all non-HTTP workloads** — databases, message brokers, and cache servers need opaque port configuration to prevent protocol detection errors.
3. **Start with observability, then add policy** — inject namespaces and use `linkerd viz stat` to understand your traffic before applying any policy; unexpected call patterns will be revealed.
4. **Don't mesh short-lived jobs** — batch jobs, one-shot migrations, and test pods do not benefit from mesh injection; use the `linkerd.io/inject: disabled` pod annotation to exclude them.
5. **Monitor proxy CPU** — the linkerd-proxy container uses CPU proportional to request rate; for high-RPS services, allocate proxy CPU requests (100-200m CPU per 10,000 RPS) to prevent noisy-neighbour resource contention.

## 11. Knowledge check

1. Linkerd uses a Rust micro-proxy instead of Envoy because:

   a) Envoy does not support HTTP/2 or gRPC; the Rust proxy handles both
   b) The linkerd2-proxy is purpose-built for Linkerd's specific use case — mTLS, protocol detection, and Golden Signal metrics — in a minimal footprint (~10MB, ~0.5ms overhead); by not being a general-purpose proxy like Envoy, it is simpler to operate, faster to start, and uses less memory per pod; the tradeoff is that the micro-proxy is not extensible (no custom filters, no WebAssembly plugins) — teams that need Envoy's extensibility (custom auth filters, rate limiting, protocol-specific plugins) should use Istio or Envoy Gateway instead
   c) Envoy is licensed under a commercial license that conflicts with Linkerd's Apache 2.0 license
   d) The Rust proxy supports asynchronous I/O while Envoy only supports synchronous I/O

2. Linkerd edge releases are preferred over stable releases because:

   a) Edge releases include new features faster than stable releases
   b) Linkerd stable releases (stable-2.x) require a Buoyant commercial support contract per DEP-13; edge releases are fully open-source under Apache 2.0 and do not require a commercial agreement; for self-managed Kubernetes clusters without a Buoyant support contract, edge releases are the correct choice; stable releases are appropriate only for organisations that have purchased Buoyant's enterprise support
   c) Edge releases have better security hardening than stable releases
   d) Stable releases do not support Kubernetes 1.28+; edge releases do

3. Opaque port configuration is needed for Valkey (port 6379) because:

   a) Linkerd uses port numbers to determine which encryption algorithm to use
   b) Linkerd detects the application protocol by peeking at the first bytes of a connection and looking for HTTP/1.1 or HTTP/2 headers; for non-HTTP protocols (Valkey's RESP protocol, PostgreSQL wire protocol, Kafka binary protocol), the protocol detection peeks at the first bytes, sees no HTTP headers, and may either corrupt the connection or silently fail the mTLS handshake; opaque port configuration tells Linkerd to treat the port as opaque (pass through bytes without protocol detection), allowing the native protocol to function correctly while still applying mTLS at the TCP level
   c) Valkey uses TLS by default; opaque ports disable Linkerd's redundant TLS layer
   d) Opaque ports increase throughput for high-bandwidth services by disabling metrics collection

4. Linkerd is a better choice than Istio when:

   a) The team needs WebAssembly plugins in the data plane
   b) Operational simplicity is the priority and advanced L7 traffic management (canary deployments, traffic mirroring, complex routing rules) is not required; Linkerd's control plane and micro-proxy are simpler to install, understand, and operate; the Golden Signals and mTLS features it provides cover the most common mesh use cases; Istio is a better choice when the team needs advanced traffic management (VirtualService/DestinationRule canary splits, header-based routing, traffic mirroring), Istio ambient mode's no-sidecar architecture, or the richer ecosystem of tools built on Envoy's extension model (e.g., custom rate limiting, WAF integration)
   c) The cluster has more than 50 nodes
   d) gRPC is the primary inter-service protocol

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Compare Linkerd edge and Istio ambient for Brewbase's production cluster: build a decision matrix covering the 8 criteria from the lesson (security, multi-team, observability gaps, service count, team capability, L7 features needed, operational budget, CNI compatibility). Score each criterion and make a final recommendation with justification.
2. Implement Linkerd ServiceProfiles for the orders-api: (a) define per-route success rate thresholds; (b) configure retries for GET requests (idempotent — safe to retry); (c) configure a 500ms timeout for POST /api/v1/orders. Verify: use `linkerd viz routes` to confirm per-route metrics are appearing.
3. Research multicluster Linkerd. How does Linkerd's service mirroring work across clusters? What is a `Link` resource? For Brewbase's planned expansion to two regions, how would Linkerd multicluster allow orders-api in region A to call inventory-api in region B? What failure mode occurs when the inter-cluster connection is lost?

## 13. Lesson summary

Linkerd uses a Rust micro-proxy (lighter and simpler than Envoy) in a sidecar model, providing mTLS and automatic Golden Signal metrics (success rate, RPS, p50/p95/p99 latency) for every meshed service. Use Linkerd edge releases (Apache 2.0); stable releases require a Buoyant commercial contract (DEP-13). Configure opaque ports for all non-HTTP protocols (PostgreSQL, Valkey, Kafka, RabbitMQ) to prevent protocol detection errors. Choose Linkerd over Istio for simplicity; choose Istio for advanced L7 traffic management or when ambient mode's no-sidecar architecture is valuable. Adopt a service mesh when you have security (mTLS), observability, or multi-team authorization requirements — not as a default for all clusters.

## 14. Further learning

- [Linkerd edge releases](https://github.com/linkerd/linkerd2/releases)
- [Linkerd documentation](https://linkerd.io/2-edge/overview/)
- [Service Mesh Comparison 2024 — CNCF](https://landscape.cncf.io/guide#orchestration-management--service-mesh)
- [The Service Mesh — Phil Calçado (original essay)](https://philcalcado.com/2017/08/03/pattern_service_mesh.html)

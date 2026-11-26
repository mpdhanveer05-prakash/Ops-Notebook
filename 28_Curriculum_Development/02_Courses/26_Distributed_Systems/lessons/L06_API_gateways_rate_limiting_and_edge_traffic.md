---
id: C26-L06
title: "API gateways, rate limiting and edge traffic"
course: C26
module: C26-M2
lesson_number: 6
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

The API gateway is the front door to a backend system: every request from a mobile app, web browser, or partner passes through it. It enforces rate limits, validates authentication, routes to backend services, and provides the first line of defence against traffic surges and abusive clients. This lesson teaches Envoy Gateway — the production gateway for Kubernetes using the Gateway API specification — how rate limiting algorithms work, and how to diagnose common gateway failures.

> **Note:** ingress-nginx (kubernetes/ingress-nginx) is deprecated per DEP-04. This lesson uses Envoy Gateway, which implements the Gateway API specification (`gateway.networking.k8s.io`).

## 2. Prerequisites

- C26-L05: Microservices, boundaries and communication styles
- C15-L11: Kubernetes Ingress and networking

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain gateway responsibilities (routing, authentication, rate limiting, aggregation) and where they belong
2. Configure Envoy Gateway on kind with Gateway API routes and global rate limits backed by a shared counter store
3. Compare token bucket, leaky bucket, and sliding window rate-limiting algorithms
4. Diagnose misrouted traffic and unexpected 429 or 503 responses at the gateway

## 4. Conceptual explanation

### What a gateway is not

| Component | Role | Scope |
|---|---|---|
| **Reverse proxy** (nginx, Envoy) | Forward HTTP requests to backends | Single backend or small static set |
| **Ingress controller** | Route external HTTP traffic to Kubernetes services | Layer 7 HTTP routing within a cluster |
| **API gateway** | Authentication, rate limiting, transformation, aggregation | Multi-service routing with cross-cutting policy |
| **Service mesh** | mTLS, observability, internal resilience policy | Service-to-service, within the cluster |

An API gateway sits at the cluster edge and handles: authentication (JWT validation, API key checking), rate limiting, request aggregation (BFF pattern), and routing to multiple backend services. A service mesh handles internal service-to-service concerns. They serve different layers.

### Gateway API (Kubernetes)

Gateway API (`gateway.networking.k8s.io`) is the successor to Kubernetes Ingress. It is role-oriented:

- `GatewayClass` — infrastructure provider (created by cluster admin)
- `Gateway` — specific gateway instance with listeners (created by team infra)
- `HTTPRoute` — routing rules (created by application teams)
- `ReferenceGrant` — allow cross-namespace references

```yaml
# GatewayClass (Envoy Gateway)
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: eg
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller

---
# Gateway
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: brewbase-gateway
  namespace: envoy-gateway-system
spec:
  gatewayClassName: eg
  listeners:
    - name: http
      protocol: HTTP
      port: 80

---
# HTTPRoute for orders-api
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: orders-route
  namespace: brewbase
spec:
  parentRefs:
    - name: brewbase-gateway
      namespace: envoy-gateway-system
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /api/v1/orders
      backendRefs:
        - name: orders-api
          port: 8080
```

### Rate limiting algorithms

**Token bucket:**
- A bucket holds up to `capacity` tokens
- Tokens are added at `rate` per second
- Each request consumes 1 token
- If the bucket is empty: reject (429)
- **Allows bursts** up to capacity; then enforces the steady-state rate

**Leaky bucket:**
- Requests enter a queue; are processed at a fixed rate
- If the queue is full: reject
- **Smooths bursts** into a steady output rate; strict queue discipline

**Sliding window:**
- Count requests in the last N seconds using a moving window
- More accurate than fixed window (which can allow 2× the rate at a window boundary)
- **Most accurate**; slightly more memory-intensive

**Envoy Gateway global rate limiting** uses Redis (or Valkey) as the shared counter store, so rate limits apply globally across all gateway pods:

```yaml
# BackendTrafficPolicy with rate limiting
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: BackendTrafficPolicy
metadata:
  name: orders-ratelimit
  namespace: brewbase
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: orders-route
  rateLimit:
    type: Global
    global:
      rules:
        - clientSelectors:
            - headers:
                - name: x-client-id
                  type: Distinct
          limit:
            requests: 100
            unit: Minute
        - limit:
            requests: 1000
            unit: Minute
```

### JWT validation at the gateway

Envoy Gateway can validate JWTs from an OIDC provider:

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
metadata:
  name: jwt-auth
  namespace: brewbase
spec:
  targetRef:
    group: gateway.networking.k8s.io
    kind: HTTPRoute
    name: orders-route
  jwt:
    providers:
      - name: brewbase-auth
        issuer: https://auth.brewbase.io
        remoteJWKS:
          uri: https://auth.brewbase.io/.well-known/jwks.json
```

### Backend-for-frontend (BFF) pattern

A BFF is a gateway-level aggregation layer: one API tailored for each client type (mobile, web, partner). The BFF composes responses from multiple backend services, so the mobile app makes one call instead of seven.

```
Mobile App → Gateway → BFF (mobile) → orders-api + inventory-api + loyalty-api
                                     → single composed response

Web App → Gateway → BFF (web) → different composition
```

## 5. Architecture and working principles

```mermaid
graph TD
    CLIENT["Mobile Client"]
    GW["Envoy Gateway\n(rate limit, auth, route)"]
    OA["orders-api\n(:8080)"]
    IA["inventory-api\n(:8081)"]
    REDIS["Valkey\n(rate limit counters)"]

    CLIENT -->|"POST /api/v1/orders\n(JWT)"| GW
    GW -->|"validate JWT"| GW
    GW -->|"check rate limit"| REDIS
    GW -->|"route to backend"| OA
    GW -->|"route to backend"| IA

    style GW fill:#e65100,color:#fff
    style REDIS fill:#c62828,color:#fff
```

## 6. Real-world engineering examples

**The Stripe gateway architecture:** Stripe's public API receives hundreds of millions of requests daily. Their gateway enforces: (1) per-API-key rate limits (token bucket, 100 requests/second default), (2) per-endpoint rate limits (payment creation has lower limits than balance reads), (3) idempotency key validation at the gateway layer, (4) IP-based DDoS protection with sliding window rate limiting, (5) JWT validation for OAuth-authenticated requests. All rate limiting uses Redis as the counter store for global accuracy across dozens of gateway nodes. The gateway adds approximately 1ms to request latency at p50.

**The 503 from an overloaded backend:** A Brewbase production incident: a mobile app release caused a 10× spike in menu requests. The gateway had a global rate limit of 1,000 requests/minute per endpoint, but the menu endpoint had no rate limit configured. All 10,000 req/s reached the inventory-api, which could not handle the load. PgBouncer exhausted connections. The fix: add rate limiting to every publicly-accessible endpoint, not just payment endpoints.

## 7. Technical demonstration

```bash
# Install Envoy Gateway on kind (not executed — lab reference)
# kubectl apply -f https://github.com/envoyproxy/gateway/releases/download/v1.2.0/install.yaml

# Create GatewayClass and Gateway
# kubectl apply -f brewbase-gateway.yaml

# Verify gateway is ready
# kubectl get gateway -n envoy-gateway-system
# PROGRAMMED should be True

# Create HTTPRoute for orders-api
# kubectl apply -f orders-route.yaml

# Test routing
# GATEWAY_IP=$(kubectl get svc envoy-envoy-gateway-system-brewbase-gateway -n envoy-gateway-system -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
# curl -v http://$GATEWAY_IP/api/v1/orders

# Apply rate limiting policy
# kubectl apply -f orders-ratelimit.yaml

# Test rate limiting: send 150 requests in 1 minute
# for i in {1..150}; do curl -s -o /dev/null -w "%{http_code}\n" http://$GATEWAY_IP/api/v1/orders; done
# After 100: responses should be 429 Too Many Requests

# Check gateway access logs
# kubectl logs -n envoy-gateway-system -l app=envoy -c envoy | grep '"status":429'
```

## 8. Hands-on lab

**Lab C26-LAB06: The gateway returns 503 — fix routing and add rate limits**

The lab environment provides a broken Envoy Gateway configuration for Brewbase. Two bugs are injected:
1. The menu HTTPRoute has the wrong backend service port (8080 instead of 8081) — menu requests return 503.
2. A BackendTrafficPolicy has a rate limit of 1 request/minute globally — all users are blocked (429).

1. Diagnose bug 1: use `kubectl describe httproute menu-route -n brewbase` and check the backend service port. Confirm by looking at the endpoint status conditions. Fix the port and verify menu requests succeed.
2. Diagnose bug 2: `kubectl describe backendtrafficpolicy menu-ratelimit -n brewbase`. Find the rate limit configuration. Fix it to 100 requests/minute per client (using `x-client-id` header) with a global cap of 1,000 requests/minute.
3. Add a new rate limiting policy for the orders endpoint: 20 order-creation requests/minute per authenticated user (using `x-user-id` header), 10,000 requests/minute global. Apply it and prove it works with a test script.
4. Check Envoy Gateway access logs. For a request that received 429, find: the `x-envoy-ratelimited` header, the `x-ratelimit-limit` and `x-ratelimit-remaining` headers in the response. Document the full request lifecycle for a rate-limited request.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Rate limit without a shared counter store (Valkey/Redis) | Each gateway pod has its own counter; actual rate = limit × pod_count | Configure global rate limiting with a Valkey backend |
| Rate limiting only payment endpoints | Menu or catalog endpoints get DDoS'd | Apply rate limiting to all public endpoints |
| JWT validation using the wrong `issuer` | All requests rejected with 401 | Verify `iss` claim in a sample JWT matches the `issuer` in SecurityPolicy |
| HTTPRoute with wrong service name or port | 503 Service Unavailable; gateway cannot connect to backend | Use `kubectl describe httproute` to check status conditions; verify service exists with `kubectl get svc` |
| Gateway as single point of failure (single replica) | Gateway pod failure = all traffic down | Deploy 3+ gateway replicas; use PodDisruptionBudget |

## 10. Best practices

1. **Apply rate limits to all public endpoints** — not just payment or mutation endpoints; read-heavy endpoints under spike load will exhaust your backends first.
2. **Use per-client rate limits + global rate limits** — per-client prevents one client from starving others; global prevents the backend from being overwhelmed regardless of distribution.
3. **Return `Retry-After` and `X-RateLimit-*` headers on 429** — clients that implement exponential backoff need these headers to know when to retry; without them, clients retry immediately and amplify the load.
4. **Monitor gateway latency separately from backend latency** — the gateway itself should add < 2ms (p99); if gateway latency is rising, check the rate limit counter store (Valkey) latency.
5. **Never bypass JWT validation for internal testing** — use test JWTs with the correct issuer and audience; bypassing auth at the gateway for "internal testing" leaves a security hole.

## 11. Knowledge check

1. The key advantage of a token bucket rate-limiting algorithm over a fixed window counter is:

   a) Token buckets require less memory than fixed window counters at high traffic
   b) Token bucket allows controlled bursts: a client that has been idle can consume up to `capacity` requests immediately (using accumulated tokens) before being rate-limited at the steady-state rate; a fixed window counter restarts at zero at each window boundary, allowing a client to send 2× the limit by sending the full limit in the last second of one window and the full limit in the first second of the next window (the boundary doubling problem); token bucket's burst behaviour is typically more appropriate for real clients, which are bursty by nature
   c) Token buckets are immune to distributed counter synchronisation lag
   d) Token buckets automatically scale with traffic load without configuration changes

2. Envoy Gateway replaces ingress-nginx (kubernetes/ingress-nginx) as of DEP-04 because:

   a) ingress-nginx was vulnerable to critical CVEs and cannot be patched
   b) The kubernetes/ingress-nginx community controller is deprecated per DEP-04; the Kubernetes community has moved to Gateway API as the standard for HTTP routing in Kubernetes; Gateway API provides a more expressive, role-oriented API (`GatewayClass`, `Gateway`, `HTTPRoute`) compared to the Ingress resource's limited annotation-based extension model; Envoy Gateway, Istio, Linkerd, and other implementations all implement the same Gateway API spec, making configurations more portable; for new deployments, Gateway API implementations (Envoy Gateway, NGINX Gateway Fabric, etc.) should be used instead of the deprecated ingress-nginx community controller
   c) ingress-nginx cannot handle HTTP/2 traffic, which all modern browsers require
   d) ingress-nginx was acquired by a commercial vendor and removed from CNCF

3. Global rate limiting across multiple gateway pods requires a shared counter store because:

   a) Each gateway pod handles requests from a different network segment; counts must be merged
   b) Without a shared counter, each gateway pod maintains its own independent rate limit counter; if 10 gateway pods each allow 100 requests/minute for a client, the actual effective rate is 1,000 requests/minute per client (100 × 10 pods); global rate limiting uses a central store (Valkey/Redis) that all gateway pods query and update atomically; the shared counter ensures that the total across all gateway pods respects the configured limit; the tradeoff is a small additional latency per request for the counter store query (~0.5ms)
   c) The Kubernetes API server requires a shared counter for JWT validation caching
   d) Multiple gateway pods cannot agree on routing without a shared state store

4. The Backend-for-Frontend (BFF) pattern addresses:

   a) The need to validate that all backend services implement the same API version
   b) The problem of clients (especially mobile) needing to make many small API calls to assemble a page or screen — a mobile order status screen might need data from orders-api, inventory-api, and loyalty-api; without BFF, the mobile app makes 3 serial requests (3× latency); with a BFF, the gateway-layer aggregation service makes 3 parallel calls to the backends and returns one composed response; there is typically one BFF per client type (mobile BFF, web BFF, partner BFF), each with an API shaped for its specific client's needs; this reduces network round-trips and allows client-specific field filtering (mobile needs fewer fields than web)
   c) Load balancing backend services based on their current CPU utilisation
   d) Providing a fallback cache when backend services are unavailable

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the complete Envoy Gateway configuration for Brewbase's public API: (a) a GatewayClass and Gateway with HTTP + HTTPS listeners, (b) HTTPRoutes for orders, menu, and customer endpoints, (c) rate limiting policies for each endpoint (choose appropriate limits), (d) a SecurityPolicy for JWT validation on the orders endpoint. Document why you chose the specific rate limits.
2. Implement a sliding window rate limiter in Python using Valkey (the Redis fork): `SlidingWindowRateLimiter(key, limit, window_seconds)`. Use Valkey's sorted sets: `ZADD` with the current timestamp as score, `ZREMRANGEBYSCORE` to remove old entries, `ZCARD` to count recent requests. Prove it handles the boundary doubling problem that fixed windows have.
3. Research the NGINX Gateway Fabric (a Gateway API implementation using NGINX). How does it differ from Envoy Gateway in its data plane? What are the operational tradeoffs between using an Envoy-based gateway (Envoy Gateway, Istio Gateway) vs. an NGINX-based gateway for a Kubernetes cluster where the team already operates NGINX for other workloads?

## 13. Lesson summary

An API gateway handles cross-cutting edge concerns: authentication (JWT validation), rate limiting, routing, and aggregation. The Kubernetes Gateway API (`GatewayClass`, `Gateway`, `HTTPRoute`) is the current standard, replacing the deprecated ingress-nginx community controller (DEP-04). Envoy Gateway implements the Gateway API spec using Envoy Proxy as the data plane. Rate limiting algorithms: token bucket (allows bursts), leaky bucket (smooths bursts), sliding window (most accurate). Global rate limiting across multiple gateway pods requires a shared counter store (Valkey). Common gateway failures: misrouted traffic (503 from wrong backend port), overaggressive rate limits (429 for all clients), and missing shared counter store (rate limits 10× the configured limit).

## 14. Further learning

- [Gateway API documentation](https://gateway-api.sigs.k8s.io/)
- [Envoy Gateway documentation](https://gateway.envoyproxy.io/)
- [DEP-04: ingress-nginx deprecation](https://kubernetes.io/blog/2024/09/19/ingress-nginx-controller-status/)
- [Rate limiting patterns — Martin Fowler](https://martinfowler.com/articles/patterns-of-distributed-systems/rate-limiter.html)

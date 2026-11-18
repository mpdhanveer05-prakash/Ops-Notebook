---
id: C15-L11
course: C15
module: C15-M3
title: Gateway API - getting traffic into the cluster
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L09]
environment: local-k8s
cost: "Free. A kind cluster; the lab installs Envoy Gateway and cert-manager from their official release artefacts."
tools: ["kind v0.33.0", "kubectl", "Helm 4", "Envoy Gateway v1.10.0", "cert-manager v1.21.3", "ingress2gateway v1.2.0", "curl"]
diagrams: [C15-D09]
labs: [C15-LAB11]
deprecations: [DEP-04]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Gateway API - getting traffic into the cluster

## 1. Lesson introduction

For years the answer to "how do users reach my app?" was an Ingress object plus ingress-nginx. In November 2025 the Kubernetes project announced that ingress-nginx would be retired; best-effort maintenance ended in March 2026 and the repository is now archived. Clusters that still run it keep working, but they no longer receive fixes, and an internet-facing component that no longer gets security patches is a liability.

The Ingress API itself is **frozen, not removed**: it still works and still has controllers, but it will receive no new features. Its design is the reason people needed controller-specific annotations for everything beyond host and path routing: header matching, weighted traffic splits, redirects, timeouts. Those annotations are not portable and not validated.

**Gateway API** is the successor, designed by the same SIG that owns Ingress. It splits the problem into roles, makes the common features part of the typed API, and reports whether your configuration was accepted in status conditions you can read. In this lesson you learn the model, install a maintained implementation (Envoy Gateway), publish Brewbase over HTTPS with certificates from cert-manager, route by host, path and header, send 10% of order traffic to a new version, share backends across namespaces safely, and convert an old Ingress with `ingress2gateway`.

**The problem this lesson solves:** exposing applications through an API that is portable, role-aware and maintained, and moving off a retired controller.

## 2. Prerequisites

- [C15-L09](L09_Services_EndpointSlices_And_Cluster_DNS.md): Services and EndpointSlices; every route ends at a Service.
- [C04-L15](../../04_Networking/lessons/L15_TLS_Certificates_And_HTTPS.md) (TLS, certificates) and [C04-L19](../../04_Networking/lessons/L19_NGINX_As_A_Reverse_Proxy_And_Load_Balancer.md) (reverse proxies and load balancing). This lesson applies them in Kubernetes.
- A kind cluster and `kubectl`; Helm 4 is used lightly (the full Helm lessons are L17-L19).

**Self-check:**

1. What does a reverse proxy do with the `Host` header? (It uses it to choose the backend for virtual hosts.)
2. What are the three things a TLS server needs to present? (A certificate for its name, the matching private key, and a chain to a CA the client trusts.)
3. Which Kubernetes object gives a stable address to a set of pods? (A Service.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the Gateway API role model (GatewayClass, Gateway, Routes) and how it improves on Ingress.
2. Deploy a maintained Gateway API implementation and route traffic by host, path and header with HTTPRoute.
3. Split traffic between two versions with weighted `backendRefs` and allow cross-namespace references with ReferenceGrant.
4. Terminate TLS at a Gateway with certificates issued by cert-manager.
5. Migrate an existing Ingress to Gateway API with `ingress2gateway` and explain the ingress-nginx retirement.

## 4. Conceptual explanation

### 4.1 What happened to ingress-nginx, and what "frozen" means

Three separate statements are all true and often confused:

- **The Ingress API (`networking.k8s.io/v1`) still exists.** It is GA, supported, and will not be removed in the foreseeable future. It is frozen: no new features.
- **ingress-nginx, one controller that implemented it, is retired** (DEP-04). Announced 2025-11-11, maintenance ended March 2026, repository archived 2026-03-24. Existing deployments continue to run, with no further patches.
- **Other Ingress controllers continue** (Traefik, HAProxy, cloud load-balancer controllers and others), and **Gateway API** is where new capability is going.

So "migrate off ingress-nginx" does not necessarily mean "adopt Gateway API": you could move to another Ingress controller. For new work, and for anything that needs traffic splitting, header routing or multi-team ownership, choose Gateway API.

**Finding ingress-nginx in a cluster** (do this in every cluster you inherit):

```bash
kubectl get ingressclass
kubectl get pods -A -l app.kubernetes.io/name=ingress-nginx
kubectl get ingress -A -o json | grep -c 'nginx.ingress.kubernetes.io'
```

An IngressClass whose controller is `k8s.io/ingress-nginx`, controller pods in some namespace, and Ingress objects carrying `nginx.ingress.kubernetes.io/...` annotations tell you what runs and how much depends on controller-specific behaviour. The annotations are the migration effort: each one is a feature that Gateway API either has as a typed field or does not.

### 4.2 The role model

Ingress had one object for everything, so one team (usually the platform team) had to approve every application's routing change. Gateway API splits ownership across three resource kinds that mirror real organisations:

| Resource | Owned by | Answers |
|---|---|---|
| **GatewayClass** | Infrastructure provider (the controller's installer) | Which implementation handles Gateways of this class? Like a `StorageClass` for load balancers |
| **Gateway** | Cluster operator | What entry point exists: which listeners (port, protocol, hostname, TLS certificate) and which namespaces may attach routes? |
| **HTTPRoute** (also GRPCRoute, TLSRoute, TCPRoute) | Application team | Which requests go to which Services? |

The practical effect: the operator creates one Gateway with an HTTPS listener and a certificate; each team writes its own HTTPRoute in its own namespace and attaches it to that Gateway, without touching the certificate or the infrastructure. The operator's policy is expressed on the Gateway (`allowedRoutes`), not in a review queue.

Each object has a **status** with conditions that the controller fills in. This is the second major improvement. With Ingress, a typo often produced "nothing works" and no message. With Gateway API you read `kubectl describe httproute` and see `Accepted: False` with a reason, or `ResolvedRefs: False` because a backend does not exist. C15-L12 turns this into a debugging method.

### 4.3 The pieces in detail

**GatewayClass.** `spec.controllerName` is a string naming the controller. When Envoy Gateway is installed it provides the class you reference as `gatewayClassName`. You rarely write GatewayClasses yourself.

**Gateway.** The important fields:

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: brewbase-gw
  namespace: infra
spec:
  gatewayClassName: eg
  listeners:
    - name: https
      protocol: HTTPS
      port: 443
      hostname: brewbase.localtest.me
      tls:
        mode: Terminate
        certificateRefs:
          - name: brewbase-tls
      allowedRoutes:
        namespaces:
          from: Selector
          selector:
            matchLabels:
              gateway-access: "true"
```

A **listener** is one port, protocol and (optionally) hostname. `tls.mode: Terminate` means the Gateway decrypts and forwards plain HTTP to the backend (the alternative, `Passthrough`, forwards the encrypted stream and is for TLSRoute). `allowedRoutes` limits which namespaces may attach routes: `Same` (only the Gateway's namespace, the default), `All`, or a label `Selector`. A listener hostname limits the hostnames routes may claim on it.

**HTTPRoute.** Fields that matter:

- `parentRefs`: which Gateway (and optionally which listener, by `sectionName`) this route attaches to. This is how a route "binds" to infrastructure.
- `hostnames`: which `Host` values this route serves; they must intersect with the listener's hostname.
- `rules`: each rule has `matches` (path, headers, query parameters, method), optional `filters`, and `backendRefs`.
- Path match types: `Exact`, `PathPrefix` (matches whole path segments: `/api/orders` matches `/api/orders/42` but not `/api/orders2`), and `RegularExpression` (implementation-specific support).
- `filters`: `RequestHeaderModifier`, `ResponseHeaderModifier`, `RequestRedirect`, `URLRewrite`, `RequestMirror`; extension filters for implementation features.
- `backendRefs[].weight`: relative weights for traffic splitting.

Precedence between rules when several match: more specific matches win (exact over prefix, longer prefix over shorter, then more header or query matches); the specification lists the exact order, and an HTTPRoute with a broad `/` rule and narrow rules works as you would hope.

**Other route kinds.** **GRPCRoute** routes gRPC by service and method. **TLSRoute** routes encrypted streams by SNI without terminating; **TCPRoute** and **UDPRoute** route raw streams. These started in the experimental channel and individual kinds have been graduating to the standard channel across Gateway API releases (Envoy Gateway's own notes mention TCPRoute and UDPRoute served at `v1` from Gateway API v1.6); check the release notes and the channel your implementation installs before relying on one. HTTPRoute, Gateway, GatewayClass, GRPCRoute and ReferenceGrant are the stable core.

**Channels and CRDs.** Gateway API is not built into Kubernetes: you install its CRDs. They come in a *standard* channel (stable features) and an *experimental* channel (everything, including alpha). Some implementations bundle the CRDs in their Helm chart (Envoy Gateway's chart installs the experimental-channel set by default), and some expect you to install them first. Install CRDs once per cluster, and upgrade them before upgrading the implementation. Two controllers disagreeing about CRD versions is a known source of confusing failures.

### 4.4 Which implementation?

Gateway API is a specification; you need a controller that implements it. Maintained options include Envoy Gateway, Cilium (as part of its networking), Istio, NGINX Gateway Fabric, Traefik, kgateway, and the cloud load-balancer controllers of AWS, Azure and GCP. All pass a conformance suite for the features they claim, and the project publishes which versions each implementation supports. Pick by what you already run (if Cilium is your CNI, its Gateway support avoids a second proxy), the features you need, and who supports it. This course uses **Envoy Gateway** because it is a plain CNCF-hosted implementation with a small install, not because the others are worse.

**What changed.** If a tutorial installs `ingress-nginx` with a single `helm install`, it is describing a retired project. The cloud-specific "ingress" add-ons of managed services continue, but they are separate products with their own timelines.

## 5. Architecture and working principles

### 5.1 What actually happens when you create these objects

```mermaid
%% C15-D09 Gateway API roles and resource attachment
%% Used in: C15-L11. Alt text: Three role boxes: the infrastructure provider owns the GatewayClass, the cluster operator owns the Gateway in the infra namespace with an HTTPS listener and TLS secret, and the application team owns an HTTPRoute in the brewbase namespace that attaches to the Gateway by parentRef and sends traffic to Services; a ReferenceGrant in another namespace allows a backend reference across namespaces.
flowchart TB
    subgraph prov["Infrastructure provider"]
        gc["GatewayClass eg: names the controller"]
    end
    subgraph ops["Cluster operator: namespace infra"]
        gw["Gateway brewbase-gw: listener https 443, hostname brewbase.localtest.me, allowedRoutes from labelled namespaces"]
        sec["Secret brewbase-tls: certificate from cert-manager"]
        gw -->|certificateRefs| sec
    end
    subgraph app["Application team: namespace brewbase"]
        hr["HTTPRoute brewbase: matches path, header; weights 90 and 10"]
        s1["Service orders-v1"]
        s2["Service inventory"]
        s0["Service web"]
        hr --> s1
        hr --> s2
        hr --> s0
    end
    subgraph canary["Another team: namespace brewbase-canary"]
        s3["Service orders-v2"]
        rg["ReferenceGrant: allow HTTPRoute from brewbase to Services here"]
    end
    gw -->|gatewayClassName| gc
    hr -->|parentRefs| gw
    hr -->|"backendRef, weight 10"| s3
    rg -.->|permits| s3
    client["Client: HTTPS request"] --> gw
```

*Figure C15-D09: who owns which resource, and how routes attach to a Gateway and reach Services.*

1. The infrastructure provider installs the controller and its GatewayClass (`eg`).
2. The cluster operator creates a Gateway that names the class. The controller sees it and starts a **data plane**: for Envoy Gateway, a Deployment of Envoy proxy pods and a Service of type LoadBalancer in the controller's namespace. This is the actual entry point.
3. The operator provisions a certificate into a Secret (`brewbase-tls`), and the listener references it.
4. The application team creates an HTTPRoute in its namespace with a `parentRef` to the Gateway. The Gateway's `allowedRoutes` decides whether the attachment is permitted.
5. The controller translates accepted routes into proxy configuration and pushes it to the Envoy pods; Services' EndpointSlices supply the pod IPs the proxy balances over (the proxy usually bypasses the Service's virtual IP and talks to pod IPs directly).
6. A client sends an HTTPS request to the Gateway's address; the listener terminates TLS, the proxy matches host, path and headers, and forwards plain HTTP to the chosen backend.
7. Anything in the way (missing backend, no permission, hostname mismatch) is reported on the route's or Gateway's status.

*Alt text: Provider owns GatewayClass; operator owns Gateway with TLS listener and secret; application team's HTTPRoute attaches by parentRef and forwards to Services, including a Service in another namespace permitted by a ReferenceGrant.*

### 5.2 Attachment and the conditions you will read

A route attaches only if **both sides agree**: the route names the Gateway in `parentRefs`, and the Gateway's listener accepts the route (namespace allowed, hostnames intersect, route kind allowed). The result appears on the route under `status.parents[]`:

| Condition | Meaning when `False` |
|---|---|
| `Accepted` | The route could not attach: wrong parent name, namespace not allowed by `allowedRoutes`, hostname does not match the listener, or listener name wrong |
| `ResolvedRefs` | A reference inside the route is bad: backend Service does not exist, no ReferenceGrant for a cross-namespace backend, unsupported kind |
| `Programmed` (on Gateway) | The data plane has not been configured, for example because a certificate reference is invalid |

Learn this table: nearly every Gateway API incident is one of these three conditions, with a `reason` field that says which.

### 5.3 Weighted backends

```yaml
backendRefs:
  - name: orders-v1
    port: 80
    weight: 90
  - name: orders-v2
    namespace: brewbase-canary
    port: 80
    weight: 10
```

Weights are **relative**: 90 and 10 is the same as 9 and 1. The proxy chooses a backend per request in proportion to the weights, so over a small sample the split is only approximately 90/10 (it is a random choice, not a counter). With 300 requests and p = 0.1, the expected number of v2 responses is 30 with a standard deviation of sqrt(300 x 0.1 x 0.9), about 5.2: seeing anything between 15 and 45 is normal. A weight of 0 sends no traffic and is a valid way to prepare a backend before shifting traffic. Progressive delivery that adjusts weights automatically is C15-L31.

### 5.4 ReferenceGrant: cross-namespace references

By default a route may only reference Services in its own namespace; otherwise one team could point its route at another team's Service, or a Gateway could read another namespace's Secret. When a legitimate cross-namespace reference is needed, the **owner of the target** grants permission with a `ReferenceGrant` in the *target's* namespace:

```yaml
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-brewbase-routes
  namespace: brewbase-canary
spec:
  from:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      namespace: brewbase
  to:
    - group: ""
      kind: Service
```

Read it as: "in this namespace, HTTPRoutes from the `brewbase` namespace may reference Services." Without it the route's `ResolvedRefs` is `False` with reason `RefNotPermitted`. The same mechanism lets a Gateway in `infra` use a TLS Secret that lives in another namespace (`to: kind: Secret`). Secure by design: the permission lives with the resource being referenced.

### 5.5 TLS with cert-manager

**cert-manager** is a controller that issues and renews certificates as Kubernetes objects:

- An **Issuer** (namespaced) or **ClusterIssuer** (cluster-wide) describes *how* to get certificates: a **self-signed** issuer (for labs), a **CA** issuer (sign with a CA key you provide), **ACME** (Let's Encrypt: proves domain control through an HTTP-01 or DNS-01 challenge), or integrations with Vault and cloud CAs.
- A **Certificate** says "I want a certificate for these names from that issuer, stored in this Secret". cert-manager creates the key and request, gets it signed, writes the Secret (`tls.crt`, `tls.key`, `ca.crt`), and renews before expiry.

The Gateway then references the Secret in `certificateRefs`. cert-manager can also act automatically: with Gateway API support enabled in its configuration and an annotation such as `cert-manager.io/cluster-issuer: <name>` on the Gateway, its **gateway-shim** creates a Certificate for each TLS listener's hostname. The switch that enables the Gateway API integration has changed name between cert-manager releases, so follow the documentation for your release; the lab creates the Certificate explicitly, which works on every version and shows exactly what the shim would generate.

A self-signed certificate is not trusted by clients: `curl` must be given its CA (`--cacert`), or you would use `-k`, which disables verification and should never become a habit. For a public site, an ACME issuer needs a name that resolves on the public internet, which is why the lab does not use one. For the lab hostname, `brewbase.localtest.me` is a public DNS name that resolves to `127.0.0.1`; scripts use `curl --resolve` so they work offline too.

### 5.5b Getting an address on kind

Envoy Gateway creates a Service of type `LoadBalancer`. On a cloud, the cloud provisions the load balancer and the Gateway gets an address. On kind nothing provisions it, so the Service stays `<pending>`; the options are `cloud-provider-kind` (a tool that provides LoadBalancer addresses for kind) or `kubectl port-forward`. The lab uses port-forward because it needs nothing extra.

### 5.6 Gateway API versus Ingress, side by side

| Need | Ingress | Gateway API |
|---|---|---|
| Host and path routing | Yes | Yes |
| Header and query matching | Controller annotations | Typed `matches` |
| Weighted split | Controller annotations | `backendRefs[].weight` |
| Redirects, rewrites, header changes | Annotations | Typed `filters` |
| Multi-team ownership | One object, one owner | Roles: class, gateway, route |
| Cross-namespace safety | Implicit | ReferenceGrant |
| Portability | Low beyond basics | High; conformance tests |
| Status feedback | Minimal | Conditions per parent |
| L4 (TCP, UDP, TLS passthrough) | No | Route kinds (check channel) |

## 6. Real-world engineering examples

**The platform team and four product teams.** A platform team owns one Gateway per environment with a wildcard certificate; four product teams own their HTTPRoutes and deploy them with their applications. A team's mistake affects only its own route's status. Compare Ingress, where a shared controller and a shared annotation namespace made one bad snippet a cluster-wide risk.

**A canary without a mesh.** Brewbase ships `orders-api` v2 and the team sets weights 99/1, then 90/10, then 50/50 by editing one HTTPRoute, watching error rates between steps. If errors rise, weight 100/0 is the rollback. The route is the control surface; the Deployments need no change.

**Header-based testing.** QA sends `x-canary: true` and always reaches v2, while customers get the weighted split: a rule with a header match listed before the general rule.

**The retired controller.** A company inherits a cluster with ingress-nginx and forty Ingress objects. They count annotations with `grep`, run `ingress2gateway` to produce first drafts, review each warning for untranslated features, and migrate host by host: create the HTTPRoute, test against the new Gateway address with `curl --resolve`, then switch DNS. They keep the old controller running until traffic drops to zero. The tool writes a draft, not a finished migration.

## 7. Technical demonstration

Commands for Linux with kubectl against the lab cluster; shapes are shown, not captured output.

### 7.1 Install Envoy Gateway and cert-manager

```bash
helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 \
  -n envoy-gateway-system --create-namespace
kubectl wait --timeout=5m -n envoy-gateway-system deployment/envoy-gateway --for=condition=Available
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.21.3/cert-manager.yaml
kubectl -n cert-manager rollout status deployment/cert-manager-webhook --timeout=180s
```

The first command pulls the chart straight from an OCI registry (`oci://`, no `helm repo add`) and installs the controller and the CRDs. cert-manager is installed from its release manifest; the webhook must be ready before you create issuers, or the API server rejects them.

### 7.2 A class, a Gateway and a certificate

```bash
kubectl apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: eg
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
---
apiVersion: v1
kind: Namespace
metadata:
  name: infra
---
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: selfsigned
spec:
  selfSigned: {}
---
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: brewbase-tls
  namespace: infra
spec:
  secretName: brewbase-tls
  dnsNames: [brewbase.localtest.me]
  issuerRef:
    name: selfsigned
    kind: ClusterIssuer
YAML
kubectl -n infra get certificate brewbase-tls
```

```text
NAME           READY   SECRET         AGE
brewbase-tls   True    brewbase-tls   <age>
```

`READY True` means cert-manager issued the certificate and wrote the Secret. If it stays `False`, run `kubectl -n infra describe certificate brewbase-tls` and then `describe certificaterequest`; the events name the cause (issuer not ready, webhook not up).

Then the Gateway from section 4.3 (class `eg`, namespace `infra`) and, once a Gateway reports `Programmed: True`, the route:

```bash
kubectl -n infra get gateway brewbase-gw
kubectl -n infra describe gateway brewbase-gw | grep -A6 -i "conditions"
```

### 7.3 An HTTPRoute with host, path, header and weights

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: brewbase
  namespace: brewbase
spec:
  parentRefs:
    - name: brewbase-gw
      namespace: infra
  hostnames: [brewbase.localtest.me]
  rules:
    - matches:
        - path: {type: PathPrefix, value: /api/orders}
          headers:
            - {name: x-canary, value: "true"}
      backendRefs:
        - {name: orders-v2, namespace: brewbase-canary, port: 80}
    - matches:
        - path: {type: PathPrefix, value: /api/orders}
      backendRefs:
        - {name: orders-v1, port: 80, weight: 90}
        - {name: orders-v2, namespace: brewbase-canary, port: 80, weight: 10}
    - matches:
        - path: {type: PathPrefix, value: /api/inventory}
      backendRefs:
        - {name: inventory, port: 80}
    - backendRefs:
        - {name: web, port: 80}
```

The first rule needs both the path and the `x-canary: true` header (matches inside one `matches` entry are ANDed; separate entries would be ORed). The last rule has no `matches`, which means "match everything", so `web` is the default. The routes are read top to bottom by specificity, not by file order, but writing them in a sensible order helps readers.

```bash
kubectl -n brewbase describe httproute brewbase | grep -B1 -A4 -E "Accepted|ResolvedRefs"
```

Look for `Accepted True` and `ResolvedRefs True`. If you omit the `ReferenceGrant` of section 5.4, the second condition is `False` with reason `RefNotPermitted`: that is the exercise in C15-L12.

### 7.4 Calling it

```bash
SVC=$(kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owner-gateway-name=brewbase-gw -o jsonpath='{.items[0].metadata.name}')
kubectl -n envoy-gateway-system port-forward "svc/$SVC" 8443:443 &
kubectl -n infra get secret brewbase-tls -o jsonpath='{.data.ca\.crt}' | base64 -d > ca.crt
curl --cacert ca.crt --resolve brewbase.localtest.me:8443:127.0.0.1 https://brewbase.localtest.me:8443/api/orders
curl --cacert ca.crt --resolve brewbase.localtest.me:8443:127.0.0.1 -H 'x-canary: true' https://brewbase.localtest.me:8443/api/orders
```

`--resolve host:port:ip` makes curl connect to `127.0.0.1` while sending the right `Host` and TLS server name. In the lab the backends are tiny echo servers that answer `orders-v1`, `orders-v2`, `inventory` and `web`, so you can see which backend answered. A self-signed certificate's Secret has `ca.crt` equal to the certificate itself; that is why `--cacert` works. Count the split:

```bash
for i in $(seq 1 300); do curl -s --cacert ca.crt --resolve brewbase.localtest.me:8443:127.0.0.1 https://brewbase.localtest.me:8443/api/orders; echo; done | sort | uniq -c
```

### 7.5 Migrating an Ingress

```bash
ingress2gateway print --providers=ingress-nginx --input-file legacy-ingress.yaml > converted.yaml
```

The tool reads the Ingress (from a file here; without `--input-file` it reads the cluster), writes Gateway and HTTPRoute manifests, and prints **warnings** for annotations it cannot translate. Treat the output as a draft: check the Gateway class name, hostnames, and every warning, then apply it to a test Gateway and compare behaviour request by request before moving DNS.

### 7.6 Common errors

| Symptom | Cause | Fix |
|---|---|---|
| Gateway `Programmed: False`, reason `Invalid` about a certificate | Secret missing, wrong namespace, or no ReferenceGrant | `kubectl -n infra get secret`; create the Certificate in the Gateway's namespace |
| Route `Accepted: False`, reason `NotAllowedByListeners` | Namespace lacks the label the listener's selector requires | `kubectl label ns brewbase gateway-access=true` |
| Route `Accepted: False`, reason `NoMatchingListenerHostname` | Route hostname does not intersect the listener hostname | Align `hostnames` |
| `ResolvedRefs: False`, `RefNotPermitted` | Cross-namespace backend without a ReferenceGrant | Add the grant in the backend's namespace |
| 404 from the proxy | No rule matched (host, path or header) | Compare the request with `matches`; check the `Host` |
| 503 from the proxy | Route matched but no healthy endpoints | Check the Service's EndpointSlices (C15-L09, L12) |
| `curl: (60) SSL certificate problem` | Self-signed certificate not trusted | Use `--cacert ca.crt` |

## 8. Hands-on lab

**C15-LAB11: Route Brewbase through a Gateway** (local-k8s, free, about 75-90 minutes). Folder: `labs/LAB11_Route_Brewbase_Through_A_Gateway/`.

You will install Envoy Gateway v1.10.0 and cert-manager v1.21.3 on a kind cluster, deploy four stand-in Brewbase services (`web`, `orders-v1`, `orders-v2`, `inventory`; tiny echo servers, so the lab runs without the real application), publish `brewbase.localtest.me` over HTTPS with a self-signed certificate, route `/api/orders` and `/api/inventory` to the two APIs, send 10% of order traffic to `orders-v2` in another namespace through a ReferenceGrant, and convert a provided Ingress with `ingress2gateway`. `check.sh` runs curl tests for host and path routing, TLS, header routing and an approximately 90/10 split.

The website's **SIM-K8S** in-browser simulations will let you rehearse status conditions without a cluster; the lab remains the real thing. The lab scripts have not been run end to end (no Docker on the authoring machine).

## 9. Common mistakes and troubleshooting

| Mistake | Effect | Remedy |
|---|---|---|
| Installing a Gateway implementation without CRDs, or two sets of CRDs | Resources rejected or flapping | One owner for the CRDs; upgrade CRDs before the controller |
| Forgetting the namespace label that `allowedRoutes` requires | Route never attaches | Read `Accepted` reason; label the namespace |
| Gateway and Certificate in different namespaces | Gateway `Programmed: False` | Certificate and Secret in the Gateway's namespace, or a ReferenceGrant |
| Treating weights as percentages that must sum to 100 | Confusion | Weights are relative; 9:1 equals 90:10 |
| `matches` list entries misread | Header AND path versus OR | One `matches` entry = AND of its fields; several entries = OR |
| Testing a 90/10 split with ten requests | Looks wrong | Use hundreds of requests |
| Using `-k` with curl "to make it work" | Hides certificate faults | Use `--cacert` |
| Assuming ingress2gateway output is final | Lost features silently | Read every warning; test side by side |
| Leaving ingress-nginx in production "because it works" | No security patches | Plan migration; inventory the annotations first |

## 10. Best practices

- Choose a maintained implementation and record the choice; pin the controller and CRD versions.
- Give each Gateway an explicit `allowedRoutes` policy; avoid `from: All` on shared Gateways.
- Keep TLS Secrets with the Gateway's owner; use ReferenceGrant narrowly (a specific `to` kind and name where possible).
- Make every route's status part of deployment checks: fail the pipeline unless `Accepted` and `ResolvedRefs` are `True`.
- Test routes with `curl --resolve` against the Gateway address before changing DNS.
- Change weights in small steps with monitoring between them; keep rollback as a one-line edit.
- Migrate from Ingress route by route, keep the old path until traffic is zero, and keep annotation inventories as the migration checklist.
- Use real issuers (ACME or an internal CA) outside labs and alert on certificate expiry.

## 11. Knowledge check

1. Which statement about the Ingress API is correct? (a) removed in current Kubernetes; (b) frozen, still served; (c) replaced by Services; (d) only works with ingress-nginx.
2. Name the three Gateway API roles and the resource each normally owns.
3. A listener has `allowedRoutes.namespaces.from: Same`. A team in namespace `brewbase` attaches a route to a Gateway in `infra`. What happens and which condition shows it?
4. Two `backendRefs` have weights 3 and 1. What proportion goes to each? With 400 requests, what count do you expect for the second backend and roughly what spread is normal?
5. An HTTPRoute backend is in another namespace and `ResolvedRefs` is `False` with reason `RefNotPermitted`. What do you create, where, and who should create it?
6. Explain the difference between `tls.mode: Terminate` and `Passthrough`, and which route kind goes with each.
7. (Read the YAML) A rule has `matches: [{path: {type: PathPrefix, value: /api}, headers: [{name: x-a, value: "1"}]}, {path: {type: Exact, value: /health}}]`. Which requests does it match?
8. What does cert-manager's `Certificate` create, and what does the Gateway reference?
9. You inherit a cluster. Write the three commands that tell you whether ingress-nginx is in use and how much it depends on controller-specific behaviour.
10. Why should you not treat `ingress2gateway` output as a finished migration?
11. Why does the lab use `curl --resolve` and `--cacert` instead of editing `/etc/hosts` and using `-k`?

Answers: `exercises/L11_answers.md`.

## 12. Practical assignment

**Scenario.** The Brewbase platform team is retiring ingress-nginx from the shared dev cluster. You are asked to prove the replacement.

**Task.** Complete C15-LAB11, then, in your lab folder, deliver:

1. `gateway.yaml`, `routes.yaml` and `grants.yaml`: the Gateway, HTTPRoute and ReferenceGrant you applied, with comments saying which role owns each.
2. `migration-notes.md`: the `converted.yaml` warnings from `ingress2gateway`, and for each warning what you did about it.
3. `evidence.txt`: the curl output proving host/path routing, TLS, header routing and the split count for 300 requests.

**Acceptance criteria** (verified by `check.sh`): `https://brewbase.localtest.me/` returns `web`; `/api/orders` returns `orders-v1` or `orders-v2` with roughly 90/10; with `x-canary: true` it always returns `orders-v2`; `/api/inventory` returns `inventory`; the Gateway is `Programmed`; the route is `Accepted` and `ResolvedRefs`; `converted.yaml` contains an `HTTPRoute`. Hints: `exercises/L11_hints.md`; solution: `exercises/L11_solution.md`.

## 13. Lesson summary

- Ingress is frozen, not removed; ingress-nginx is retired (DEP-04). Find it with the IngressClass, pods and annotations.
- Gateway API splits ownership: GatewayClass (provider), Gateway (operator), HTTPRoute (application team), with status conditions that explain failures.
- A route attaches only when it names the Gateway and the listener allows it; `Accepted` and `ResolvedRefs` are the conditions to read.
- HTTPRoute matches path, header and query, applies filters and splits traffic with relative weights.
- ReferenceGrant, in the target's namespace, permits cross-namespace references.
- cert-manager issues certificates into Secrets that listeners reference; the shim can automate that.
- `ingress2gateway` produces a draft; verify and migrate route by route.

## 14. Further learning

Optional.

- **Kubernetes Gateway API** (Kubernetes SIG Network): https://gateway-api.sigs.k8s.io/ - the guides on HTTP routing, TLS and the implementations table.
- **Kubernetes documentation** (Kubernetes project): https://kubernetes.io/docs/home/ - the Ingress and Gateway concept pages.
- **Cilium documentation** (Cilium project): https://docs.cilium.io/en/stable/ - if you run Cilium, its Gateway API support avoids a second proxy.

---
id: C21-L24
title: "Least privilege and Zero Trust for people, pipelines and workloads"
course: C21
module: C21-M7
lesson_number: 24
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

Perimeter security assumes that traffic inside the network is trusted. Cloud-native systems have no meaningful perimeter — pods call services across namespaces, CI/CD pipelines access production secrets, developers SSH into containers. Zero Trust replaces perimeter assumptions with continuous verification: "never trust, always verify." This lesson applies Zero Trust principles to three subjects in Brewbase's platform: people (RBAC audit and JIT access), pipelines (least-privilege CI/CD identity), and workloads (SPIFFE/SPIRE mutual TLS).

## 2. Prerequisites

- C21-L22: Secrets management with Vault and OpenBao
- C21-L23: Delivering secrets to Kubernetes workloads

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Audit Kubernetes RBAC for over-privileged subjects and remediate findings
2. Implement JIT (just-in-time) access patterns for people and pipelines
3. Issue SPIFFE SVIDs to Brewbase workloads using SPIRE and enforce mTLS
4. Explain NIST SP 800-207 Zero Trust Architecture principles in platform terms

## 4. Conceptual explanation

### NIST SP 800-207 Zero Trust Architecture

Zero Trust Architecture (ZTA) rests on seven tenets (NIST SP 800-207):

1. All data sources and computing services are considered resources
2. All communication is secured regardless of network location
3. Access to individual enterprise resources is granted on a per-session basis
4. Access to resources is determined by dynamic policy
5. The enterprise monitors and measures the integrity and security posture of all owned and associated assets
6. All resource authentication and authorisation is dynamic and strictly enforced before access is allowed
7. The enterprise collects as much information as possible about the current state of assets, network infrastructure and communications and uses it to improve its security posture

**Applied to Brewbase:** no service trusts another because they are on the same VPC or namespace; every service-to-service call requires a verifiable identity (SPIFFE SVID) and mTLS; every human access requires MFA and is scoped to the minimum required, time-limited, and audited.

### Kubernetes RBAC audit

Over-privileged RBAC is the leading cause of Kubernetes privilege escalation. Common anti-patterns:

| Anti-pattern | Risk |
|---|---|
| `cluster-admin` ClusterRoleBinding for a developer | Full cluster compromise if developer account is breached |
| `verbs: ["*"]` on `resources: ["*"]` | Equivalent to cluster-admin |
| Wildcard on `secrets` resource | Can read all secrets in namespace |
| Default ServiceAccount with elevated role | Any pod in namespace inherits privilege |
| Unused bindings (developer left the team) | Orphaned access vector |

```bash
# Audit: list all ClusterRoleBindings with cluster-admin
kubectl get clusterrolebindings \
  -o json | jq '.items[] |
    select(.roleRef.name == "cluster-admin") |
    {name: .metadata.name, subjects: .subjects}'

# Audit: list all Roles and ClusterRoles with wildcard verbs
kubectl get clusterroles -o json | jq '
  .items[] |
  select(.rules[]? | .verbs[]? == "*") |
  .metadata.name'

# Audit: list all ServiceAccounts with non-default bindings
kubectl get rolebindings,clusterrolebindings --all-namespaces -o json | \
  jq '.items[] |
    select(.subjects[]? | .kind == "ServiceAccount") |
    {name: .metadata.name, namespace: .metadata.namespace,
     subject: .subjects, role: .roleRef.name}'

# Audit with rbac-police (open-source tool)
rbac-police eval lib/police.rego --scope cluster
```

### Just-in-time (JIT) access for people

Standing access (always-on) is an attack surface. JIT access grants elevated privilege for a specific duration, purpose, and approver:

```bash
# Vault policy for break-glass JIT access
# jit-brewbase-admin-policy.hcl
path "auth/kubernetes/role/*" {
  capabilities = ["read"]
  allowed_parameters = {}
}

# Create a time-limited token with an approver note
bao token create \
  -policy=brewbase-db-admin \
  -ttl=4h \
  -metadata="reason=incident-response" \
  -metadata="approver=sre-oncall" \
  -metadata="ticket=INC-2024-001"

# Audit log records every use of this token
bao audit list
```

### Least-privilege CI/CD identity

CI/CD pipelines are high-value targets because they have write access to production. Apply least privilege:

```yaml
# GitHub Actions: minimum permissions
permissions:
  contents: read      # read repository code
  packages: write     # push container images
  id-token: write     # authenticate to Vault/OIDC
  # Everything else is implicitly denied

# Dedicated service account per pipeline stage
# - build: can push to staging registry only
# - scan: read-only access to staging registry  
# - deploy: can deploy to staging namespace only
# - promote: can promote from staging to production (with approval)
```

### SPIFFE and SPIRE

**SPIFFE** (Secure Production Identity Framework for Everyone) is a standard for cryptographic service identity in cloud-native systems. A SPIFFE identity is a URI in the format: `spiffe://<trust-domain>/<path>`.

**SVID** (SPIFFE Verifiable Identity Document) is the cryptographic form of a SPIFFE identity — either an X.509 certificate or a JWT token.

**SPIRE** (SPIFFE Runtime Environment) is the reference SPIFFE implementation. The SPIRE Server issues SVIDs; SPIRE Agents run on each node and attest workload identity using node and pod attributes.

```
SPIFFE identity for Brewbase orders-api:
spiffe://brewbase.example.com/ns/brewbase-production/sa/orders-api

SPIFFE identity for Brewbase inventory-api:
spiffe://brewbase.example.com/ns/brewbase-production/sa/inventory-api
```

```yaml
# SPIRE registration entry for orders-api
# (applied to SPIRE Server)
apiVersion: spire.spiffe.io/v1alpha1
kind: ClusterSPIFFEID
metadata:
  name: orders-api
spec:
  spiffeIDTemplate: "spiffe://brewbase.example.com/ns/{{ .PodMeta.Namespace }}/sa/{{ .PodSpec.ServiceAccountName }}"
  podSelector:
    matchLabels:
      app: orders-api
  namespaceSelector:
    matchLabels:
      kubernetes.io/metadata.name: brewbase-production
```

### mTLS with SPIRE

With SPIRE-issued SVIDs, services can establish mutual TLS (mTLS) without managing certificates manually. In Istio/Linkerd, the service mesh proxy handles mTLS automatically using the SVID.

```yaml
# Istio PeerAuthentication: enforce mTLS in brewbase-production
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: brewbase-mtls
  namespace: brewbase-production
spec:
  mtls:
    mode: STRICT

---
# Istio AuthorizationPolicy: orders-api can only be called by worker
apiVersion: security.istio.io/v1beta1
kind: AuthorizationPolicy
metadata:
  name: orders-api-allow-worker
  namespace: brewbase-production
spec:
  selector:
    matchLabels:
      app: orders-api
  rules:
    - from:
        - source:
            principals:
              - "spiffe://brewbase.example.com/ns/brewbase-production/sa/worker"
      to:
        - operation:
            methods: ["GET", "POST"]
            paths: ["/api/orders/*"]
```

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "Zero Trust control plane"
        SPIRE[SPIRE Server\nSVID issuance]
        VAULT[OpenBao\nJIT token issuance]
        AUDIT[Audit log\nall access]
    end

    subgraph "People"
        DEV[Developer\nMFA + JIT access]
    end

    subgraph "Pipelines"
        CI[GitHub Actions\nOIDC → Vault role]
    end

    subgraph "Workloads"
        ORDERS[orders-api\nSPIFFE SVID]
        WORKER[worker\nSPIFFE SVID]
    end

    DEV --> VAULT --> AUDIT
    CI --> VAULT --> AUDIT
    SPIRE --> ORDERS
    SPIRE --> WORKER
    WORKER -->|mTLS SVID verify| ORDERS

    style SPIRE fill:#1565c0,color:#fff
    style VAULT fill:#34a853,color:#fff
    style AUDIT fill:#f4b400,color:#000
```

## 6. Real-world engineering examples

**The developer who was still cluster-admin:** A platform team discovered during a Kubernetes RBAC audit that a developer who had left 6 months earlier still had a ClusterRoleBinding with `cluster-admin`. The developer's GitHub account had been compromised (credential stuffing). The attacker used the KUBECONFIG left in a shared secret to access the production cluster. Post-incident: quarterly RBAC audit automated; human ClusterRoleBindings replaced with Vault JIT tokens; `cluster-admin` restricted to break-glass procedure with 2-person approval.

**The CI pipeline that could read all secrets:** A team's GitHub Actions pipeline had a Kubernetes ServiceAccount bound to a ClusterRole with `get` on all secrets cluster-wide. The pipeline only needed to update the image tag in a single Deployment. Post-incident: pipeline's ServiceAccount restricted to `patch` on `deployments/brewbase-orders-api` in `brewbase-production` only — 1 verb on 1 resource in 1 namespace.

**The mTLS policy that stopped a lateral movement attempt:** An attacker compromised an external-facing pod (a scraping service). They attempted to call the orders-api directly to exfiltrate order data. Istio's AuthorizationPolicy rejected the call: the scraping service's SPIFFE identity (`spiffe://brewbase.example.com/ns/scraper/sa/scraper`) was not in the allowed-principals list for orders-api. The lateral movement attempt was blocked and logged in the Istio access log within 2 seconds of the first attempt.

## 7. Technical demonstration

```bash
# --- RBAC audit ---
# Install rbac-tool (rbac-lookup)
kubectl krew install rbac-tool

# List who can read secrets in brewbase-production
kubectl rbac-tool who-can get secrets -n brewbase-production

# List all RBAC permissions for the orders-api ServiceAccount
kubectl rbac-tool lookup orders-api -n brewbase-production

# Find ClusterRoleBindings with cluster-admin
kubectl get clusterrolebindings -o json | jq -r '
  .items[] |
  select(.roleRef.name == "cluster-admin") |
  "\(.metadata.name): " + (.subjects // [] | map("\(.kind)/\(.name)") | join(", "))'

# Find roles with wildcard permissions
kubectl get clusterroles,roles --all-namespaces -o json | jq -r '
  .items[] |
  .metadata as $meta |
  .rules[]? |
  select(.verbs[]? == "*") |
  "\($meta.namespace // "cluster")/\($meta.name): verbs=*, resources=\(.resources // ["*"] | join(","))"'

# --- Install SPIRE on kind ---
helm repo add spiffe https://spiffe.github.io/helm-charts-hardened/
helm install spire-crds spiffe/spire-crds --namespace spire-system --create-namespace
helm install spire spiffe/spire \
  --namespace spire-system \
  --set "global.spire.trustDomain=brewbase.example.com"

# Wait for SPIRE to be ready
kubectl rollout status daemonset spire-agent -n spire-system
kubectl rollout status deployment spire-server -n spire-system

# Register Brewbase workloads
kubectl apply -f - << 'EOF'
apiVersion: spire.spiffe.io/v1alpha1
kind: ClusterSPIFFEID
metadata:
  name: brewbase-workloads
spec:
  spiffeIDTemplate: "spiffe://brewbase.example.com/ns/{{ .PodMeta.Namespace }}/sa/{{ .PodSpec.ServiceAccountName }}"
  podSelector: {}
  namespaceSelector:
    matchLabels:
      environment: production
EOF

# Verify SVID issuance
# (run from within a pod that has the SPIFFE workload API mounted)
kubectl exec -n brewbase-production orders-api-xxx -- \
  /opt/spire/bin/spire-agent api fetch x509 -socketPath /run/spire/sockets/agent.sock

# Check the SVID SAN (Subject Alternative Name)
# → URI:spiffe://brewbase.example.com/ns/brewbase-production/sa/orders-api

# --- Install Istio and enforce mTLS ---
istioctl install --set profile=minimal -y
kubectl label namespace brewbase-production istio-injection=enabled

# Apply strict mTLS
kubectl apply -f - << 'EOF'
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
  namespace: brewbase-production
spec:
  mtls:
    mode: STRICT
EOF

# Apply AuthorizationPolicy (orders-api callable only by worker)
kubectl apply -f - << 'EOF'
apiVersion: security.istio.io/v1beta1
kind: AuthorizationPolicy
metadata:
  name: orders-api-authz
  namespace: brewbase-production
spec:
  selector:
    matchLabels:
      app: orders-api
  rules:
    - from:
        - source:
            principals:
              - "spiffe://brewbase.example.com/ns/brewbase-production/sa/worker"
              - "spiffe://brewbase.example.com/ns/brewbase-production/sa/api-gateway"
      to:
        - operation:
            methods: ["GET", "POST"]
EOF

# Test: call orders-api from worker (should succeed)
kubectl exec -n brewbase-production worker-xxx -- curl -s http://orders-api/api/orders
# → 200 OK

# Test: call orders-api from unauthenticated pod (should fail)
kubectl run test-pod --image=curlimages/curl -n brewbase-production \
  -- curl -s http://orders-api/api/orders
# → RBAC: access denied (Istio AuthorizationPolicy)
```

## 8. Hands-on lab

See [labs/LAB24_zero_trust/README.md](../labs/LAB24_zero_trust/README.md).

**Goal:** Audit Brewbase RBAC, remediate over-privileged bindings, install SPIRE and issue SVIDs to Brewbase workloads, install Istio and enforce mTLS with AuthorizationPolicies scoped to SPIFFE identities.

**Success criteria:**
- RBAC audit: 0 wildcard verbs on secrets; 0 stale ClusterRoleBindings
- SPIRE issuing SVIDs to orders-api and worker with correct SPIFFE URIs
- mTLS enforced in `brewbase-production`; call from unauthenticated pod rejected
- AuthorizationPolicy: orders-api accessible only from worker and api-gateway

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| SPIRE agent not attested | No SVID issued to pod | Check node attestation; verify SPIRE agent daemonset is running |
| `PeerAuthentication: STRICT` before all pods have sidecars | Calls between pods fail | Enable sidecar injection; redeploy pods before enforcing STRICT mTLS |
| AuthorizationPolicy without `from` rule | All traffic denied (default-deny) | Always specify allowed `from` sources explicitly |

## 10. Best practices

1. **No standing human access with cluster-admin** — use JIT tokens from Vault with time-limited leases and an audit trail.
2. **Audit RBAC quarterly** — orphaned bindings and over-privileged roles accumulate; automate the audit.
3. **One ServiceAccount per workload** — never use the `default` ServiceAccount for application workloads.
4. **Enforce mTLS STRICT, not PERMISSIVE, in production** — PERMISSIVE allows plaintext and defeats the control.
5. **AuthorizationPolicies at the namespace level as a default-deny baseline** — then add allow policies per service.

## 11. Knowledge check

1. NIST SP 800-207's principle "access to resources is granted on a per-session basis" means:
   a) Access tokens are reissued every session when the browser is restarted
   b) Each access request is evaluated independently with dynamic policy; there is no assumed persistent authorisation from a prior access
   c) Sessions are limited to 8 hours and require re-authentication
   d) Access is granted based on session variables such as IP address

2. A SPIFFE SVID is:
   a) A service mesh configuration file for mTLS
   b) A cryptographic identity document (X.509 certificate or JWT) that encodes a SPIFFE URI, issued by SPIRE for a specific workload
   c) A Kubernetes Secret that contains the service's private key
   d) A Vault policy that specifies what a service can access

3. In Istio, `PeerAuthentication` with `mtls: mode: STRICT` means:
   a) All traffic must carry a valid JWT token
   b) All service-to-service communication in the namespace must use mTLS; plaintext connections are rejected
   c) TLS is used for traffic leaving the cluster but not within it
   d) STRICT mode requires client certificate pinning

4. The main risk of a CI/CD pipeline with cluster-wide secret read access is:
   a) The pipeline will run out of memory reading large secrets
   b) If the pipeline is compromised, the attacker can exfiltrate all secrets from all namespaces in the cluster
   c) The pipeline will fail if any secret is missing
   d) Secret rotation will trigger pipeline failures

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Conduct a RBAC audit of your Brewbase kind cluster. List every ClusterRoleBinding and RoleBinding. For each binding that grants access to secrets, assess whether it is least privilege. Propose specific remediations for any over-privileged binding (replace `verbs: ["*"]` with specific verbs, narrow resource scope, add namespace restriction, or delete stale bindings).
2. Design a JIT access process for Brewbase production database access. When an on-call engineer needs to access the production database directly (for incident response), how does the access request flow? What approvals are needed? How is the access time-limited? How is it audited? How is it revoked? Implement the Vault policy and token creation command.
3. Research SPIFFE/SPIRE vs Istio's built-in certificate management (Citadel/istiod). How does SPIRE differ from Istio's native certificate issuance? In what scenario would you use SPIRE in addition to Istio rather than relying on Istio's built-in PKI?

## 13. Lesson summary

Zero Trust replaces perimeter trust with per-session, policy-driven, cryptographically verified access. Applied to Brewbase: audit and remediate over-privileged RBAC; replace standing access with JIT tokens issued by Vault with time-limited leases; scope CI/CD pipeline permissions to the minimum required (1 verb, 1 resource, 1 namespace); issue SPIFFE SVIDs to workloads via SPIRE; enforce mTLS STRICT with Istio and AuthorizationPolicies scoped to SPIFFE identities. No service trusts another because they share a namespace; every call requires a verifiable cryptographic identity.

## 14. Further learning

- [NIST SP 800-207 Zero Trust Architecture](https://csrc.nist.gov/publications/detail/sp/800-207/final)
- [SPIFFE specification](https://spiffe.io/docs/latest/spiffe-about/overview/)
- [SPIRE documentation](https://spiffe.io/docs/latest/spire-about/overview/)
- [Istio security model](https://istio.io/latest/docs/concepts/security/)
- [rbac-tool](https://github.com/alcideio/rbac-tool) — Kubernetes RBAC audit

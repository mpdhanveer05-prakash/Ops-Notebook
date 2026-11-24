---
id: C21-L20
title: "Kyverno policies and signed-images-only"
course: C21
module: C21-M6
lesson_number: 20
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Kyverno is a Kubernetes-native policy engine that uses YAML rather than Rego. It validates, mutates, and generates resources, and uniquely supports image signature verification with cosign natively. This lesson writes Kyverno policies for Brewbase namespaces, enforces that only signed images from the pipeline identity can run, and adds automatic tag-to-digest mutation so deployments are always pinned.

## 2. Prerequisites

- C21-L19: Admission control with OPA Gatekeeper
- C21-L15: Signing and verifying artefacts with Sigstore
- C15-L21: Kubernetes RBAC and admission control

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write Kyverno validate, mutate and generate policies for Brewbase namespaces
2. Enforce that only images signed by the Brewbase pipeline identity, referenced by digest, can run
3. Manage policy exceptions and read policy reports
4. Justify a choice between Kyverno, Gatekeeper and ValidatingAdmissionPolicy

## 4. Conceptual explanation

### Kyverno policy structure

Kyverno ClusterPolicies apply cluster-wide; Policies apply within a namespace.

```yaml
# A Kyverno ClusterPolicy has three rule types:
# validate: reject resources that do not meet conditions
# mutate: modify resources before admission
# generate: create additional resources when a trigger resource is created/modified
```

### Validate policy

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: brewbase-required-labels
spec:
  validationFailureAction: Enforce  # or Audit
  rules:
    - name: check-required-labels
      match:
        any:
          - resources:
              kinds: ["Deployment", "StatefulSet"]
              namespaces: ["brewbase-production", "brewbase-staging"]
      validate:
        message: "Brewbase workloads must have 'app' and 'version' labels"
        pattern:
          metadata:
            labels:
              app: "?*"
              version: "?*"
```

### Mutate policy: tag to digest

A mutating policy that rewrites image tags to digests on admission:

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: brewbase-mutate-image-to-digest
spec:
  rules:
    - name: replace-tag-with-digest
      match:
        any:
          - resources:
              kinds: ["Pod"]
              namespaces: ["brewbase-production"]
      mutate:
        foreach:
          - list: "request.object.spec.containers"
            patchStrategicMerge:
              spec:
                containers:
                  - name: "{{ element.name }}"
                    image: "{{ image_digest(element.image) }}"
```

### verifyImages: signed-images-only

The most important Kyverno feature for supply-chain security: requiring images to be signed by a specific identity.

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: brewbase-verify-signatures
spec:
  validationFailureAction: Enforce
  rules:
    - name: verify-brewbase-images
      match:
        any:
          - resources:
              kinds: ["Pod"]
              namespaces: ["brewbase-production"]
      verifyImages:
        - imageReferences:
            - "localhost:5000/brewbase-*"
            - "ghcr.io/brewbase/*"
          attestors:
            - count: 1
              entries:
                - keys:
                    publicKeys: |-
                      -----BEGIN PUBLIC KEY-----
                      (cosign.pub contents)
                      -----END PUBLIC KEY-----
          # For keyless signing (GitHub Actions):
          # attestors:
          #   - entries:
          #       - keyless:
          #           subject: "https://github.com/brewbase/app/.github/workflows/release.yml@refs/heads/main"
          #           issuer: "https://token.actions.githubusercontent.com"
          mutateDigest: true  # auto-pin to digest after verification
```

### PolicyException

A PolicyException excludes specific resources from a policy:

```yaml
apiVersion: kyverno.io/v2beta1
kind: PolicyException
metadata:
  name: monitoring-agent-exception
  namespace: brewbase-production
spec:
  exceptions:
    - policyName: brewbase-verify-signatures
      ruleNames:
        - verify-brewbase-images
  match:
    any:
      - resources:
          namespaces: ["brewbase-production"]
          names: ["prometheus-node-exporter-*"]
          kinds: ["Pod"]
```

### Generate policy

Kyverno can generate additional resources when a trigger resource is created:

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: generate-default-networkpolicy
spec:
  rules:
    - name: default-deny-all
      match:
        any:
          - resources:
              kinds: ["Namespace"]
      generate:
        apiVersion: networking.k8s.io/v1
        kind: NetworkPolicy
        name: default-deny-all
        namespace: "{{request.object.metadata.name}}"
        synchronize: true
        data:
          spec:
            podSelector: {}
            policyTypes: ["Ingress", "Egress"]
```

### Kyverno vs Gatekeeper vs ValidatingAdmissionPolicy

| Feature | Kyverno | Gatekeeper (OPA) | ValidatingAdmissionPolicy (CEL) |
|---|---|---|---|
| Policy language | YAML | Rego | CEL expressions |
| Image signature verification | Yes (native cosign) | No (requires custom webhook) | No |
| Generate resources | Yes | No | No |
| Mutate resources | Yes | Via separate mutation controller | No |
| Learning curve | Low (YAML) | High (Rego) | Medium (CEL) |
| External controller | Yes | Yes | No (built-in) |

**Choose Kyverno** when: image signature verification is needed, generate/mutate policies are needed, team prefers YAML over Rego.
**Choose Gatekeeper** when: team has existing Rego investment, Conftest integration is needed for pre-deploy checks.
**Choose ValidatingAdmissionPolicy** when: simple validation only is needed, no external controller desired.

## 5. Architecture and working principles

```mermaid
graph TD
    DEPLOY[kubectl apply\nhelm upgrade]
    KYVERNO[Kyverno admission\nwebhook]
    VALIDATE[validate rule\nreject non-compliant]
    MUTATE[mutate rule\ntag → digest]
    GENERATE[generate rule\ncreate NetworkPolicy]
    VERIFY[verifyImages rule\ncosign signature check]
    COSIGN[cosign public key\nor keyless identity]
    ETCD[(etcd\npersist)]

    DEPLOY --> KYVERNO
    KYVERNO --> VALIDATE --> ETCD
    KYVERNO --> MUTATE --> ETCD
    KYVERNO --> GENERATE --> ETCD
    KYVERNO --> VERIFY
    VERIFY --> COSIGN
    COSIGN -->|signature valid| ETCD
    COSIGN -->|signature invalid| REJECT[Rejected]

    style VERIFY fill:#1565c0,color:#fff
    style REJECT fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The 3 AM deployment that required a signed image:** A team configured Kyverno `verifyImages` on their production namespace. At 3 AM, an on-call engineer attempted to deploy a "quick fix" image built on their laptop (unsigned). Kyverno rejected it: "Image signature verification failed: no signature found for image." The engineer had to follow the proper build-and-sign pipeline. Post-incident: break-glass procedure documented (temporarily widening the policy with an exception, requiring CISO approval).

**The generate policy that eliminated manual NetworkPolicy creation:** A platform team had 15 Brewbase namespaces, each requiring a default-deny NetworkPolicy. Engineers frequently forgot to create it, leaving namespaces with open ingress. A Kyverno generate policy creates the default-deny NetworkPolicy automatically when any namespace with the label `brewbase.io/managed: "true"` is created. The manual step was eliminated and consistent security posture guaranteed.

**The mutateDigest that broke a deployment:** A team enabled `mutateDigest: true` on a Kyverno `verifyImages` policy. An image from an external registry was rewritten to a digest that required authenticated pulls. The deployment failed because the cluster's imagePullSecret was not configured for that registry. Post-incident: `mutateDigest` only enabled for internal registries; external registries excluded from the mutation scope.

## 7. Technical demonstration

```bash
# Install Kyverno
helm repo add kyverno https://kyverno.github.io/kyverno/
helm install kyverno kyverno/kyverno \
  --namespace kyverno \
  --create-namespace \
  --set replicaCount=3

# Wait for Kyverno to be ready
kubectl rollout status deployment kyverno -n kyverno

# Create Brewbase namespace
kubectl create namespace brewbase-production
kubectl label namespace brewbase-production environment=production

# --- Validate policy: required labels ---
kubectl apply -f - << 'EOF'
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: brewbase-required-labels
spec:
  validationFailureAction: Audit  # start in audit mode
  rules:
    - name: check-labels
      match:
        any:
          - resources:
              kinds: ["Deployment"]
              namespaces: ["brewbase-production"]
      validate:
        message: "Deployment must have 'app' and 'version' labels"
        pattern:
          metadata:
            labels:
              app: "?*"
              version: "?*"
EOF

# --- verifyImages policy (with cosign key) ---
PUBKEY=$(cat cosign.pub)
kubectl apply -f - << EOF
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: brewbase-verify-images
spec:
  validationFailureAction: Enforce
  rules:
    - name: verify-brewbase-images
      match:
        any:
          - resources:
              kinds: ["Pod"]
              namespaces: ["brewbase-production"]
      verifyImages:
        - imageReferences:
            - "localhost:5000/brewbase-*"
          attestors:
            - count: 1
              entries:
                - keys:
                    publicKeys: |-
$(echo "$PUBKEY" | sed 's/^/                      /')
          mutateDigest: true
EOF

# --- Generate policy: default NetworkPolicy ---
kubectl apply -f - << 'EOF'
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: generate-default-deny-networkpolicy
spec:
  rules:
    - name: default-deny
      match:
        any:
          - resources:
              kinds: ["Namespace"]
              selector:
                matchLabels:
                  environment: production
      generate:
        apiVersion: networking.k8s.io/v1
        kind: NetworkPolicy
        name: default-deny-all
        namespace: "{{request.object.metadata.name}}"
        synchronize: true
        data:
          spec:
            podSelector: {}
            policyTypes: ["Ingress", "Egress"]
EOF

# Verify NetworkPolicy was auto-generated
kubectl get networkpolicy default-deny-all -n brewbase-production

# --- Test: deploy signed image (should succeed) ---
kubectl apply -f - << 'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: orders-api
  namespace: brewbase-production
  labels:
    app: orders-api
    version: "1.0.0"
spec:
  containers:
    - name: orders-api
      image: localhost:5000/brewbase-orders-api:1.0.0  # signed in LAB15
EOF
# → Expected: pod created; image mutated to digest

# --- Test: deploy unsigned image (should fail) ---
kubectl apply -f - << 'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: bad-pod
  namespace: brewbase-production
spec:
  containers:
    - name: nginx
      image: localhost:5000/brewbase-orders-api:unsigned
EOF
# → Expected: Error: image signature verification failed

# --- Read policy reports ---
kubectl get policyreport -n brewbase-production
kubectl get policyreport -n brewbase-production -o json | \
  jq '.items[].results[] | {policy: .policy, result: .result, message: .message}'

# --- Kyverno CLI: test policies in CI ---
kyverno test policies/kyverno/
```

## 8. Hands-on lab

See [labs/LAB20_kyverno/README.md](../labs/LAB20_kyverno/README.md).

**Goal:** Using the signed images from LAB15, install Kyverno on kind and enforce signature verification bound to the pipeline identity, tag-to-digest mutation, and a generated default-deny NetworkPolicy per namespace.

**Success criteria:**
- Unsigned image rejected; signed Brewbase image deployed
- Tag automatically mutated to digest on admission
- Default-deny NetworkPolicy auto-generated for `brewbase-production`
- Policy reports show all results; `PolicyException` written for one legitimate exclusion

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| `verifyImages` without `mutateDigest: true` | Signed image at a tag can be replaced after verification | Enable `mutateDigest: true` to pin to the verified digest |
| Wrong `imageReferences` pattern | Policy not applied to images from the target registry | Use `kubectl describe` to check which images match the pattern |
| Kyverno webhook timeout | Large images or slow registries cause admission timeouts | Tune `webhookTimeout` in Kyverno Helm values; use a local registry |

## 10. Best practices

1. **Use `mutateDigest: true` with `verifyImages`** — otherwise a signed tag can be overwritten after the admission check.
2. **Combine validate + generate policies** — a generate policy that creates the default-deny NetworkPolicy ensures consistent security posture without manual steps.
3. **Use `PolicyException` for legitimate exceptions** — exceptions are auditable; blanket exclusions are not.
4. **Start policies in `Audit` mode** — produce PolicyReports; fix violations; switch to `Enforce`.
5. **Use Kyverno CLI to test policies in CI** — `kyverno test` runs policy unit tests in a pipeline before deploying to a cluster.

## 11. Knowledge check

1. Kyverno's `verifyImages` rule with `mutateDigest: true`:
   a) Rejects all images that use digest references
   b) Verifies the image signature and rewrites the image reference to the verified digest before the pod is admitted
   c) Only verifies images; mutation must be a separate rule
   d) Mutates the image before signature verification

2. A Kyverno `generate` rule is used to:
   a) Generate policy violation reports
   b) Automatically create additional Kubernetes resources when a trigger resource is created or modified
   c) Generate Rego policies from Kyverno YAML
   d) Generate SARIF output from policy violations

3. `validationFailureAction: Audit` in a Kyverno policy means:
   a) Policy violations are logged to the audit log but requests are allowed; violations appear in PolicyReports
   b) The policy is under review and not yet active
   c) Policy violations cause a 60-second audit delay before the request proceeds
   d) Violations are sent to a Kubernetes audit webhook

4. Kyverno is preferred over Gatekeeper when the team needs to:
   a) Write complex, multi-document join queries across Kubernetes resources
   b) Verify image signatures natively using cosign, since Gatekeeper has no built-in image verification
   c) Enforce policies across multiple Kubernetes clusters simultaneously
   d) Use the Rego Playground to test policy logic before deployment

**Answers:** 1-b, 2-b, 3-a, 4-b

## 12. Practical assignment

1. Write a Kyverno ClusterPolicy that (a) validates that all pods in `brewbase-production` have `securityContext.runAsNonRoot: true`, (b) mutates the `securityContext` to add `readOnlyRootFilesystem: true` if not set. Write a Kyverno CLI test for each rule.
2. Research Kyverno's `verifyImages` keyless signing support. Write a ClusterPolicy that enforces that all images in `brewbase-production` were signed by a GitHub Actions workflow at the path `github.com/brewbase/app/.github/workflows/release.yml`. How does the `subject` field ensure this constraint?
3. Compare the Kyverno PolicyReport and the Gatekeeper constraint status. For a team that uses both Kyverno for mutation/generation and Gatekeeper for Rego policies, how would you aggregate policy violation reporting from both engines into a single view?

## 13. Lesson summary

Kyverno provides validate, mutate and generate policies in YAML — no Rego required. The `verifyImages` rule with `mutateDigest: true` is the definitive control for signed-images-only admission: it verifies the cosign signature and pins the image to a digest in one admission pass. Generate policies auto-create NetworkPolicies, quotas and other resources for new namespaces. `PolicyException` provides auditable, governed exclusions. Start all policies in `Audit` mode; use PolicyReports to fix violations before switching to `Enforce`. Kyverno is preferred for image verification; Gatekeeper for teams with existing Rego investment; ValidatingAdmissionPolicy for simple, controller-free validation.

## 14. Further learning

- [Kyverno documentation](https://kyverno.io/docs/) — policy reference and examples
- [Kyverno CLI](https://kyverno.io/docs/kyverno-cli/) — testing policies in CI
- [Kyverno policies library](https://kyverno.io/policies/) — ready-made policies
- [verifyImages reference](https://kyverno.io/docs/writing-policies/verify-images/) — signature verification configuration
- [PolicyException](https://kyverno.io/docs/writing-policies/exceptions/) — governed exclusions

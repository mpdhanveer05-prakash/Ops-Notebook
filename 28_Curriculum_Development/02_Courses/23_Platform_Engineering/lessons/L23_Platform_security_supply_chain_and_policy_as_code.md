---
id: C23-L23
title: "Platform security: supply chain and policy as code"
course: C23
module: C23-M5
lesson_number: 23
status: draft
validated_on: null
level: advanced
type: concept
estimated_minutes: 120
---

## 1. Lesson introduction

The platform team owns the security defaults for every service built on the platform. This lesson covers three layers of platform security: supply chain (image provenance and SBOM), runtime policy (Kyverno admission control), and secret management (External Secrets Operator). These defaults are enforced by the platform, not negotiated per service.

## 2. Prerequisites

- C23-L10: Golden path to production with GitOps and observability defaults
- C21-L06: Container image hardening and supply chain security (C21 DevSecOps)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure image signing and verification in the Brewbase CI/CD pipeline
2. Write Kyverno policies for runtime security enforcement
3. Implement External Secrets Operator (ESO) to inject secrets from a vault into Kubernetes
4. Explain what the platform team is responsible for securing and what teams are responsible for

## 4. Conceptual explanation

### Supply chain security: image signing and verification

Every image produced by the golden path CI pipeline must be signed. Kubernetes admission control verifies the signature before allowing the pod to start.

**Signing with Cosign (keyless, Sigstore OIDC):**
```yaml
# In the golden path CI workflow (skeleton)
# .forgejo/workflows/ci.yaml
- name: Sign image with Cosign
  uses: sigstore/cosign-installer@v3
  with:
    cosign-release: 'v2.4.0'

- name: Sign the container image
  env:
    COSIGN_EXPERIMENTAL: "true"   # keyless signing via OIDC
  run: |
    cosign sign --yes \
      localhost:5000/brewbase/${{ env.SERVICE_NAME }}@${{ steps.build.outputs.digest }}
```

**Kyverno policy to verify signatures:**
```yaml
# platform/kyverno/verify-image-signatures.yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: verify-image-signatures
spec:
  rules:
    - name: check-image-signature
      match:
        resources:
          kinds: [Pod]
          namespaces:
            - orders-team-prod
            - inventory-team-prod
      verifyImages:
        - imageReferences:
            - "localhost:5000/brewbase/*"
          attestors:
            - count: 1
              entries:
                - keyless:
                    subject: "https://localhost:3001/brewbase/*"
                    issuer: "https://oauth2.brewbase.internal"
```

**SBOM generation:**
```yaml
- name: Generate SBOM (Syft)
  uses: anchore/sbom-action@v0
  with:
    image: localhost:5000/brewbase/${{ env.SERVICE_NAME }}:${{ github.sha }}
    format: spdx-json
    output-file: sbom.spdx.json

- name: Attest SBOM to image
  run: |
    cosign attest --yes --predicate sbom.spdx.json \
      --type spdxjson \
      localhost:5000/brewbase/${{ env.SERVICE_NAME }}@${{ steps.build.outputs.digest }}
```

### Runtime policy: Kyverno policies for Brewbase

The Brewbase platform enforces these Kyverno policies cluster-wide (non-negotiable):

```yaml
# platform/kyverno/security-baselines.yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: brewbase-security-baseline
spec:
  rules:
    - name: require-non-root
      match:
        resources:
          kinds: [Pod]
          namespaces:
            - "orders-team-*"
            - "inventory-team-*"
            - "worker-team-*"
            - "frontend-team-*"
      validate:
        message: "Containers must not run as root (platform policy)."
        pattern:
          spec:
            containers:
              - =(securityContext):
                  runAsNonRoot: true

    - name: require-resource-limits
      match:
        resources:
          kinds: [Pod]
      validate:
        message: "Containers must have CPU and memory limits."
        pattern:
          spec:
            containers:
              - resources:
                  limits:
                    cpu: "?*"
                    memory: "?*"

    - name: disallow-host-namespaces
      match:
        resources:
          kinds: [Pod]
      validate:
        message: "Host namespaces (hostPID, hostIPC, hostNetwork) are not permitted."
        pattern:
          spec:
            =(hostPID): "false"
            =(hostIPC): "false"
            =(hostNetwork): "false"
```

### Secret management: External Secrets Operator

Teams must not store secrets in Git. The External Secrets Operator (ESO) syncs secrets from a vault (HashiCorp Vault, AWS SSM, or for Brewbase: a Kubernetes Secret in the platform-system namespace acting as a simple vault) into team namespaces.

```yaml
# external-secrets/brewbase-secret-store.yaml
apiVersion: external-secrets.io/v1beta1
kind: ClusterSecretStore
metadata:
  name: brewbase-vault
spec:
  provider:
    kubernetes:
      remoteNamespace: platform-secrets
      server:
        caProvider:
          type: ConfigMap
          name: kube-root-ca.crt
          key: ca.crt
      auth:
        serviceAccount:
          name: external-secrets-sa
          namespace: external-secrets
```

```yaml
# Team creates an ExternalSecret in their namespace
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: orders-api-db-credentials
  namespace: orders-team-dev
spec:
  refreshInterval: 1h
  secretStoreRef:
    name: brewbase-vault
    kind: ClusterSecretStore
  target:
    name: orders-db-secret        # the Kubernetes Secret ESO creates
    creationPolicy: Owner
  data:
    - secretKey: DB_PASSWORD
      remoteRef:
        key: orders-team/orders-api/db-password
```

The ESO creates a Kubernetes Secret `orders-db-secret` in `orders-team-dev` with the `DB_PASSWORD` from the central vault, refreshing every hour.

### Security responsibility boundary

| Layer | Platform team responsibility | Service team responsibility |
|---|---|---|
| Container runtime | Non-root policy, host namespace policy, image signing verification | Write a Dockerfile that runs as non-root |
| Secrets | ESO installation and ClusterSecretStore configuration | Create ExternalSecret; never hardcode secrets in images or configmaps |
| Network | Default-deny NetworkPolicy; platform services firewall | Add NetworkPolicy exceptions for legitimate cross-team traffic |
| Supply chain | Cosign signing in CI template, SBOM generation | Do not modify the CI pipeline's signing steps |
| Vulnerability scanning | Trivy scan in CI template (exit on CRITICAL/HIGH) | Fix CVEs in application dependencies; use current base images |

## 5. Architecture and working principles

```mermaid
graph TD
    BUILD["CI: build image"]
    SIGN["Cosign: sign image\n(keyless, Sigstore OIDC)"]
    SBOM["Syft: generate SBOM\nAttest to image"]
    REGISTRY["Container registry\n(localhost:5000)"]
    ADMIT["Kubernetes admission\n(Kyverno: verify signature)"]
    SECRETS["External Secrets Operator\n(sync vault → K8s Secret)"]
    POD["Pod running\n(non-root, limits, signed image)"]

    BUILD --> SIGN --> SBOM --> REGISTRY --> ADMIT --> POD
    SECRETS --> POD

    style BUILD fill:#1565c0,color:#fff
    style POD fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The unsigned image that blocked a deployment:** A Brewbase team built a debug image directly on their local machine (`docker build`) and pushed it to the registry to quickly test a fix. The image was not signed (local builds skip the CI signing step). The Kyverno `verify-image-signatures` policy blocked the pod from starting: "image not signed." The team had to run the fix through CI to get a signed image. This was the policy working correctly — no unsigned images run in production.

**The hardcoded secret that failed the security scan:** A team hardcoded a database password in a ConfigMap "temporarily." The scorecard check `no-secrets-in-configmaps` (detected by scanning ConfigMap values for base64-encoded patterns) flagged it. The platform team notified the team; the team migrated to ESO within 2 days. Without the scorecard check, the hardcoded secret would have been in Git indefinitely.

**The Kyverno update that temporarily loosened policy:** A platform team upgraded Kyverno from 1.11 to 1.12. During the upgrade, the existing ClusterPolicies were migrated automatically — but one policy rule with a deprecated syntax was silently dropped. For 3 days, the `require-resource-limits` rule was not enforcing. Teams could deploy without resource limits. Post-incident: a CI check added that verifies all ClusterPolicies match the expected set after every Kyverno upgrade.

## 7. Technical demonstration

```bash
# Install External Secrets Operator
helm repo add external-secrets https://charts.external-secrets.io
helm install external-secrets external-secrets/external-secrets \
  --namespace external-secrets --create-namespace

# Verify ESO is running
kubectl get pods -n external-secrets

# Create a test ExternalSecret
kubectl apply -f - <<EOF
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: test-secret
  namespace: orders-team-dev
spec:
  refreshInterval: 1m
  secretStoreRef:
    name: brewbase-vault
    kind: ClusterSecretStore
  target:
    name: test-external-secret
  data:
    - secretKey: test-key
      remoteRef:
        key: test/key
EOF

# Check ESO sync status
kubectl describe externalsecret test-secret -n orders-team-dev | grep -A 5 "Conditions:"

# Verify Kyverno policy enforcement
kubectl auth can-i create pods \
  --namespace=orders-team-prod \
  --as=system:serviceaccount:orders-team-prod:default
```

## 8. Hands-on lab

**Lab C23-LAB23: Secure the Brewbase platform supply chain**

Configure image signing in the CI pipeline, deploy the Kyverno security baseline policies, and install ESO with a ClusterSecretStore.

**Success criteria:**
- Golden path CI workflow signs images with Cosign after build
- Kyverno `verify-image-signatures` policy blocks unsigned images in production namespaces
- Kyverno `require-non-root` policy blocks root containers
- ESO installed; ClusterSecretStore configured; a test ExternalSecret creates a Kubernetes Secret
- Scorecard check `no-plaintext-secrets-in-git` added (checks for base64 patterns in ConfigMaps)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Signing policy enabled before all services use signed images | All existing services blocked | Phase the rollout: start with new namespaces; migrate existing services over 90 days |
| ESO without rotation | Secrets stale if vault is compromised | Set `refreshInterval: 1h` or less; alert on ESO sync failures |
| Kyverno policy update drops a rule silently | Security gap goes undetected | CI check: compare ClusterPolicy spec hash before and after every Kyverno upgrade |

## 10. Best practices

1. **Platform team owns the security defaults** — service teams should not need to configure security policies; the platform enforces them by default.
2. **Phase in admission enforcement** — start with reporting (scorecard), then admission enforcement; never introduce a new Kyverno policy that blocks existing services without a migration window.
3. **Never store secrets in Git** — ESO (or Vault sidecar injection) is the only acceptable secret delivery mechanism; flag any ConfigMap containing base64-encoded values.
4. **Alert on ESO sync failures** — if ESO cannot sync a secret, the pod restarts on the next credentials rotation; alert on `externalsecret_sync_calls_error > 0`.
5. **SBOM attestation enables incident response** — when a CVE is disclosed, the SBOM tells you which services use the affected package; without an SBOM, the investigation is manual.

## 11. Knowledge check

1. Keyless image signing (Sigstore/Cosign with OIDC) is preferred over key-based signing for the golden path CI because:
   a) Keyless signing is faster than key-based signing
   b) There is no signing key to manage, rotate, or protect — the identity is derived from the CI pipeline's OIDC token (which Forgejo/GitHub provides); a compromised key in key-based signing would require re-signing all images; in keyless signing, the OIDC identity itself is audited in the Rekor transparency log
   c) Keyless signing does not require a container registry
   d) Key-based signing requires a Kubernetes secret

2. External Secrets Operator (ESO) is preferred over mounting Kubernetes Secrets directly because:
   a) ESO is faster than Kubernetes Secrets
   b) ESO synchronises secrets from a central vault (HashiCorp Vault, AWS SSM, etc.) into Kubernetes Secrets — teams get a Kubernetes Secret they know how to use, while the actual secret value lives in an audited vault with rotation and access control; a Kubernetes Secret created manually from a vault is a one-time snapshot that becomes stale
   c) Kubernetes Secrets are unencrypted by default; ESO encrypts them
   d) ESO is required by the External Secrets CNCF specification

3. The Kyverno `require-non-root` policy enforcing `runAsNonRoot: true` is a platform-level policy (not per-service) because:
   a) Non-root is optional for microservices
   b) Running containers as root exposes the host kernel to privilege escalation — this is a security risk for all services, not just some; making it a cluster-wide default ensures no service accidentally runs as root; teams cannot negotiate individual exceptions without the platform team's review
   c) Kubernetes does not support non-root containers without a policy
   d) Non-root containers run faster

4. SBOM (Software Bill of Materials) generation and attestation in the CI pipeline is valuable for incident response because:
   a) SBOMs are required by all Kubernetes deployments
   b) When a CVE is disclosed (e.g., CVE-2024-XXXX in log4j), the SBOM allows the platform team to query which services contain the affected package version — without an SBOM, every service must be manually inspected; with an SBOM, the investigation takes minutes
   c) SBOMs reduce image size
   d) SBOMs are required by Cosign for image signing

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the complete Brewbase security policy set as Kyverno ClusterPolicy YAML files. Include: (a) require-non-root, (b) require-resource-limits, (c) disallow-host-namespaces, (d) verify-image-signatures (for production namespaces), (e) disallow-privileged-containers. For each policy, write the `validate.message` text that tells teams what to fix and why.
2. Write a Python script that queries the Brewbase container registry for all images and their SBOM attestations, then checks each SBOM for a hypothetical vulnerability `pkg:npm/lodash@4.17.20`. The script should output: a list of services that use `lodash@4.17.20`, their current image digest, and the responsible team (from the Backstage catalog).
3. Research the CNCF TAG Security's Software Supply Chain Levels for Software Artefacts (SLSA). What are SLSA levels 1-4? What does each level require? At what SLSA level does the Brewbase platform operate after implementing Cosign signing and Trivy scanning? What would be required to reach SLSA level 3?

## 13. Lesson summary

Platform security is enforced at three layers: supply chain (Cosign image signing in CI, SBOM attestation, Trivy CVE scanning), runtime policy (Kyverno admission control: non-root, resource limits, no host namespaces, image signature verification), and secret delivery (External Secrets Operator syncing from vault into Kubernetes Secrets). The platform team owns these defaults; service teams cannot negotiate individual exceptions without platform team review. Phase enforcement: scorecard reporting for 90 days before Kyverno admission enforcement. SBOM attestation enables rapid incident response for new CVEs. ESO prevents secrets from being stored in Git or becoming stale through rotation support.

## 14. Further learning

- [Sigstore / Cosign](https://docs.sigstore.dev/) — keyless image signing
- [External Secrets Operator](https://external-secrets.io/latest/) — official reference
- [Kyverno security policies](https://kyverno.io/policies/best-practices/) — ready-made policy library
- [SLSA levels](https://slsa.dev/spec/v1.0/levels) — supply chain security levels

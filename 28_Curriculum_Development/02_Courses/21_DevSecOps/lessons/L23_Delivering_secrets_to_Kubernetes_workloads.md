---
id: C21-L23
title: "Delivering secrets to Kubernetes workloads"
course: C21
module: C21-M7
lesson_number: 23
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Vault stores secrets. Kubernetes workloads need them. The question is how to bridge the two securely — without writing Kubernetes Secrets by hand (base64-encoded plaintext, often committed to Git). This lesson compares four approaches (agent injector, Vault Secrets Operator, External Secrets Operator, Secrets Store CSI driver) and implements External Secrets Operator with Kubernetes auth for Brewbase, with rotation that reloads the application without failed requests.

## 2. Prerequisites

- C21-L22: Secrets management with Vault and OpenBao
- C15-L06: Kubernetes Secrets basics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure Kubernetes auth so that Brewbase pods authenticate with ServiceAccount tokens
2. Compare agent injector, Vault Secrets Operator, External Secrets Operator and CSI driver
3. Handle secret rotation without downtime
4. Store encrypted secrets in Git for GitOps with SOPS or Sealed Secrets

## 4. Conceptual explanation

### Kubernetes Secrets limitations

Kubernetes Secrets are:
- Base64-encoded (not encrypted)
- Stored in etcd (which may not have encryption-at-rest enabled)
- Accessible to anyone with RBAC `get secret` on the namespace
- Not rotated automatically
- Often committed to Git repositories as YAML

Kubernetes Secrets are acceptable for non-sensitive configuration when etcd encryption-at-rest is enabled. For sensitive credentials, use an external secret store.

### Kubernetes ServiceAccount tokens

**Before Kubernetes 1.24:** Kubernetes automatically created a long-lived token Secret for every ServiceAccount. That Secret was auto-mounted into every pod.

**From Kubernetes 1.24:** Long-lived token Secrets are no longer automatically created. Pods receive short-lived, audience-bound projected ServiceAccount tokens that expire and are automatically rotated by kubelet.

```yaml
# Projected ServiceAccount token (auto-mounted in every pod)
volumes:
  - name: kube-api-access-token
    projected:
      sources:
        - serviceAccountToken:
            expirationSeconds: 3607
            path: token
        - configMap:
            name: kube-root-ca.crt
            items:
              - key: ca.crt
                path: ca.crt
```

### Kubernetes auth method in Vault/OpenBao

Pods authenticate to Vault using their projected ServiceAccount token. Vault validates the token with the Kubernetes API server.

```bash
# Configure Kubernetes auth
bao auth enable kubernetes

bao write auth/kubernetes/config \
  kubernetes_host="https://kubernetes.default.svc.cluster.local:443" \
  kubernetes_ca_cert=@/tmp/ca.crt \
  token_reviewer_jwt="$(cat /tmp/token-reviewer.jwt)"

# Create a Vault role that links a Kubernetes ServiceAccount to a Vault policy
bao write auth/kubernetes/role/orders-api \
  bound_service_account_names=orders-api \
  bound_service_account_namespaces=brewbase-production \
  policies=orders-api \
  ttl=1h
```

### Four delivery approaches

| Approach | How it works | Pros | Cons |
|---|---|---|---|
| **Agent sidecar injector** | Vault agent runs as a sidecar; writes secrets to a shared volume | Transparent to app | Pod restart needed for auth; sidecar overhead |
| **Vault Secrets Operator** | CRD-based; syncs secrets to k8s Secrets | Simple; no sidecar | Still creates k8s Secrets in etcd |
| **External Secrets Operator (ESO)** | CRD-based; works with Vault, AWS SM, GCP SM; syncs to k8s Secrets | Multi-backend; active community | Still creates k8s Secrets in etcd |
| **Secrets Store CSI driver** | Mounts secrets directly as files from Vault | No k8s Secret created | More complex; file-based delivery only |

**Recommended for Brewbase:** External Secrets Operator — multi-backend, easy to configure, and works well with GitOps.

### External Secrets Operator (ESO)

ESO syncs secrets from external stores (Vault, AWS Secrets Manager, GCP Secret Manager) into Kubernetes Secrets.

```yaml
# SecretStore: connection to Vault
apiVersion: external-secrets.io/v1beta1
kind: SecretStore
metadata:
  name: vault-backend
  namespace: brewbase-production
spec:
  provider:
    vault:
      server: "http://openbao:8200"
      path: "secret"
      version: "v2"
      auth:
        kubernetes:
          mountPath: "kubernetes"
          role: "orders-api"
          serviceAccountRef:
            name: "orders-api"

---
# ExternalSecret: sync a specific secret
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: orders-api-db-creds
  namespace: brewbase-production
spec:
  refreshInterval: 1h  # resync every hour
  secretStoreRef:
    name: vault-backend
    kind: SecretStore
  target:
    name: orders-api-db-creds  # name of the k8s Secret to create/update
    creationPolicy: Owner
  data:
    - secretKey: username
      remoteRef:
        key: database/creds/orders-api-role
        property: username
    - secretKey: password
      remoteRef:
        key: database/creds/orders-api-role
        property: password
```

### Secret rotation and application reload

When ESO refreshes a secret and updates the Kubernetes Secret, the application must reload the new credentials. Approaches:
- **Restart on change**: use Reloader (a Kubernetes controller) to restart deployments when their Secrets change
- **Reload without restart**: application polls for credential changes and reconnects the connection pool

```yaml
# Install Reloader
helm install reloader stakater/reloader --namespace kube-system

# Annotate the deployment to watch the Secret
metadata:
  annotations:
    secret.reloader.stakater.com/reload: "orders-api-db-creds"
```

### SOPS for GitOps

If secrets must be stored in Git (GitOps requirements), use SOPS to encrypt them. SOPS encrypts the values, not the keys, allowing diffs to be meaningful.

```bash
# Encrypt a Kubernetes Secret with SOPS and age
age-keygen -o key.txt  # generate age key
export SOPS_AGE_KEY_FILE=key.txt

sops --encrypt --age $(cat key.txt | grep public | awk '{print $NF}') \
  k8s/secrets/orders-api-secret.yaml > k8s/secrets/orders-api-secret.enc.yaml

# Decrypt
sops --decrypt k8s/secrets/orders-api-secret.enc.yaml | kubectl apply -f -
```

## 5. Architecture and working principles

```mermaid
graph TD
    POD[orders-api pod\nServiceAccount: orders-api]
    TOKEN[Projected SA token\nauto-rotated by kubelet]
    ESO[External Secrets Operator\nSecretStore + ExternalSecret]
    BAO[OpenBao\nKubernetes auth]
    PG[(PostgreSQL)]
    K8S_SECRET[Kubernetes Secret\norders-api-db-creds]

    POD --> TOKEN --> ESO
    ESO --> BAO
    BAO -->|validate token| TOKEN
    BAO -->|issue dynamic creds| ESO
    ESO --> K8S_SECRET
    POD --> K8S_SECRET
    POD --> PG

    style ESO fill:#1565c0,color:#fff
    style BAO fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The 15-minute credential window:** A team configured ESO with `refreshInterval: 1h` and Vault with `default_ttl: 1h`. Credentials expired at minute 55 (5 minutes before ESO refreshed), causing 5 minutes of connection failures every hour. Fix: set `default_ttl: 2h` and `refreshInterval: 1h` — ensure the credential lifetime is at least 2× the refresh interval with overlap.

**The ESO that created Secrets with overly broad RBAC:** ESO creates Kubernetes Secrets in the target namespace. The team gave ESO the default `cluster-admin` RBAC rather than namespace-scoped write access. ESO could read and write Secrets in any namespace. Post-incident: ESO's RBAC scoped to specific namespaces.

**The SOPS key rotation that locked out CI:** A team rotated their age key for SOPS-encrypted secrets. The old key was deleted. The CI pipeline still referenced the old key file. All deployments failed with "decryption failed." Post-incident: SOPS `creation_rules` configured to allow decryption with either the old or new key during transition; key rotation procedure documented with a 30-day overlap period.

## 7. Technical demonstration

```bash
# Install External Secrets Operator
helm repo add external-secrets https://charts.external-secrets.io
helm install external-secrets external-secrets/external-secrets \
  --namespace external-secrets \
  --create-namespace

# Create Brewbase namespace and ServiceAccount
kubectl create namespace brewbase-production
kubectl create serviceaccount orders-api -n brewbase-production

# Configure Vault Kubernetes auth (from the Vault pod or external)
# Get the cluster CA
CA_CERT=$(kubectl get configmap kube-root-ca.crt -n default \
  -o jsonpath='{.data.ca\.crt}')

# Configure auth in OpenBao
bao auth enable kubernetes
bao write auth/kubernetes/config \
  kubernetes_host="https://$(kubectl get svc kubernetes -o jsonpath='{.spec.clusterIP}'):443" \
  kubernetes_ca_cert="$CA_CERT"

bao write auth/kubernetes/role/orders-api \
  bound_service_account_names=orders-api \
  bound_service_account_namespaces=brewbase-production \
  policies=orders-api \
  ttl=1h

# Create SecretStore
kubectl apply -f - << 'EOF'
apiVersion: external-secrets.io/v1beta1
kind: SecretStore
metadata:
  name: vault-backend
  namespace: brewbase-production
spec:
  provider:
    vault:
      server: "http://openbao.openbao.svc.cluster.local:8200"
      path: "secret"
      version: "v2"
      auth:
        kubernetes:
          mountPath: "kubernetes"
          role: "orders-api"
          serviceAccountRef:
            name: "orders-api"
EOF

# Create ExternalSecret for database credentials
kubectl apply -f - << 'EOF'
apiVersion: external-secrets.io/v1beta1
kind: ExternalSecret
metadata:
  name: orders-api-db-creds
  namespace: brewbase-production
spec:
  refreshInterval: 30m
  secretStoreRef:
    name: vault-backend
    kind: SecretStore
  target:
    name: orders-api-db-creds
    creationPolicy: Owner
  data:
    - secretKey: DB_USER
      remoteRef:
        key: database/creds/orders-api-role
        property: username
    - secretKey: DB_PASSWORD
      remoteRef:
        key: database/creds/orders-api-role
        property: password
EOF

# Wait for sync
kubectl get externalsecret orders-api-db-creds -n brewbase-production -w
# → Status: SecretSynced

# Verify the Secret was created
kubectl get secret orders-api-db-creds -n brewbase-production -o json | \
  jq '.data | map_values(@base64d)'
# → {"DB_USER": "v-orders-api-XYZ", "DB_PASSWORD": "..."}

# Check the actual PostgreSQL user was created
docker exec postgres psql -U postgres -c "\du" | grep "v-orders-api"

# Install Reloader for automatic restarts on secret changes
helm repo add stakater https://stakater.github.io/stakater-charts
helm install reloader stakater/reloader --namespace kube-system

# Annotate orders-api deployment
kubectl patch deployment orders-api -n brewbase-production \
  --type=json \
  -p='[{"op": "add", "path": "/spec/template/metadata/annotations/secret.reloader.stakater.com~1reload", "value": "orders-api-db-creds"}]'
```

## 8. Hands-on lab

See [labs/LAB23_secrets_delivery/README.md](../labs/LAB23_secrets_delivery/README.md).

**Goal:** Deploy OpenBao (or Vault) on kind, configure Kubernetes auth per Brewbase ServiceAccount, sync dynamic database credentials with External Secrets Operator, rotate them and show orders-api reloading without failed requests.

**Success criteria:**
- Kubernetes auth configured; ServiceAccount tokens validated by Vault
- ESO syncs dynamic credentials to Kubernetes Secrets
- Credentials rotate; Reloader triggers a rolling restart
- Zero 5xx errors during rotation (measured with a request loop)
- No Kubernetes Secret was written by hand

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| `refreshInterval` ≥ Vault `default_ttl` | Credentials expire before ESO refreshes | Set `refreshInterval` to `default_ttl / 2` |
| ESO ServiceAccount missing Vault RBAC | ESO cannot authenticate to Vault | Ensure the ESO ServiceAccount is bound to the Vault role |
| Reloader not installed | Pod continues using expired credentials | Install Reloader; annotate the Deployment |

## 10. Best practices

1. **Set `refreshInterval` to half the Vault `default_ttl`** — this ensures credentials are refreshed well before they expire.
2. **Use Reloader or application-level reload** — ESO updates the Secret; without a reload mechanism, the pod continues using the old credential.
3. **Scope ESO's RBAC to specific namespaces** — ESO does not need cluster-wide Secret write access.
4. **Never write Kubernetes Secrets by hand** — a Secret written to a repository is a static credential, negating the benefits of Vault.
5. **Use SOPS with age for GitOps** — if secrets must be in Git, encrypt them; SOPS encrypts values while keeping keys human-readable in diffs.

## 11. Knowledge check

1. From Kubernetes 1.24, long-lived ServiceAccount token Secrets are:
   a) Automatically created but encrypted with KMS
   b) No longer automatically created; pods receive short-lived projected tokens that are auto-rotated
   c) Stored in Vault automatically via the Kubernetes integration
   d) Deprecated but still created with a 24-hour TTL

2. External Secrets Operator (ESO) differs from the Vault agent sidecar injector in that:
   a) ESO requires a Vault agent in every pod
   b) ESO is a Kubernetes controller that syncs secrets to Kubernetes Secrets; no sidecar is needed in application pods
   c) ESO only works with HashiCorp Vault; the sidecar injector works with any secret store
   d) The sidecar injector creates Kubernetes Secrets; ESO delivers secrets as files

3. Setting `refreshInterval` greater than the Vault `default_ttl` in an ExternalSecret will cause:
   a) ESO to fail immediately with a configuration error
   b) The Kubernetes Secret to contain expired credentials that are not refreshed before they expire
   c) Vault to automatically extend the credential TTL
   d) The ExternalSecret to pause until the credential is renewed

4. SOPS with age keys differs from Sealed Secrets for GitOps secrets in that:
   a) SOPS only encrypts Kubernetes manifests; Sealed Secrets works with any file type
   b) SOPS encrypts values in any file type (YAML, JSON, env); Sealed Secrets creates Kubernetes-specific SealedSecret resources that can only be decrypted by the in-cluster controller
   c) Sealed Secrets requires Vault; SOPS is standalone
   d) SOPS stores the encrypted secrets in the OCI registry; Sealed Secrets stores them in Git

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design an end-to-end secrets delivery architecture for Brewbase that covers three services (orders-api, inventory-api, worker), each with different database roles and different sets of secrets. Draw the SecretStore, ExternalSecret, and Kubernetes RBAC resources for each service. Explain how secrets are isolated between services.
2. Research the Secrets Store CSI driver. How does it differ from ESO in how secrets are delivered to pods? What is the advantage of not creating Kubernetes Secrets? What is the disadvantage? For which Brewbase service would you prefer the CSI driver over ESO?
3. Write a rotation test for Brewbase orders-api: (a) a script that sends 1 request per second to the orders API, (b) forces a Vault credential rotation, (c) verifies that the application continues to serve requests with zero 5xx errors during the rotation and reload. Measure the maximum latency spike during rotation.

## 13. Lesson summary

Kubernetes Secrets are base64-encoded plaintext in etcd — not suitable for production database credentials. External Secrets Operator (ESO) bridges Vault/OpenBao and Kubernetes: it authenticates using the pod's projected ServiceAccount token, reads dynamic credentials from Vault, and syncs them to Kubernetes Secrets. Configure `refreshInterval` to half the Vault `default_ttl` to prevent expiry. Use Reloader to trigger rolling restarts on credential changes. For GitOps, SOPS with age keys encrypts secret values in Git while keeping keys visible in diffs. Sealed Secrets is an alternative for Kubernetes-only GitOps.

## 14. Further learning

- [External Secrets Operator](https://external-secrets.io/) — multi-backend secret sync
- [Vault agent sidecar](https://developer.hashicorp.com/vault/docs/platform/k8s/injector) — sidecar injection approach
- [Secrets Store CSI driver](https://secrets-store-csi-driver.sigs.k8s.io/) — file-based delivery
- [SOPS](https://github.com/mozilla/sops) — encrypted secrets for GitOps
- [Reloader](https://github.com/stakater/Reloader) — rolling restart on Secret changes

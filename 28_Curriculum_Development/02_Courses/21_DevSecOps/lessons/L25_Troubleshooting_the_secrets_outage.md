---
id: C21-L25
title: "Troubleshooting: the secrets outage"
course: C21
module: C21-M7
lesson_number: 25
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

The secrets management platform is the most load-bearing component of the security stack. When it fails, every application that depends on it fails too. This lesson starts from a Brewbase environment where all services are failing to authenticate: a sealed OpenBao store (sealed after a restart), expired dynamic credential leases, and a misconfigured Kubernetes auth binding that accepts no service accounts. The goal is to restore secrets delivery without exposing sensitive material.

## 2. Prerequisites

- C21-L22: Secrets management with Vault and OpenBao
- C21-L23: Delivering secrets to Kubernetes workloads

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose and recover from a sealed Vault/OpenBao store
2. Identify and renew or force-rotate expired leases
3. Debug Kubernetes auth binding failures between service accounts and Vault roles
4. Write a runbook for the three most common secrets outage scenarios

## 4. Conceptual explanation

### Three fault types

| Fault | Symptom | Root cause |
|---|---|---|
| **Sealed store** | All requests return `503 Vault is sealed` | Vault restarted without auto-unseal; unseal key not applied |
| **Expired leases** | Application fails with `401 Unauthorized` to database | Vault lease expired; ESO refresh interval too long; app not reloading |
| **Wrong Kubernetes auth binding** | ESO cannot authenticate to Vault; `ExternalSecret: SecretSyncedError` | `bound_service_account_names` or `bound_service_account_namespaces` does not match the actual ServiceAccount |

### Fault 1: Sealed store recovery

```bash
# Symptom
curl http://localhost:8200/v1/sys/health
# → {"sealed": true, "initialized": true, ...}

bao status
# → Sealed: true

# Diagnose: was auto-unseal configured?
bao status | grep -i "seal type"
# → Seal Type: shamir  (manual unseal required)

# Recovery: unseal with key
# Retrieve the unseal key from secure storage (e.g., 1Password, paper backup)
bao operator unseal <UNSEAL_KEY>
# → Sealed: false
```

**Prevention:** configure auto-unseal with cloud KMS (AWS KMS, GCP Cloud KMS) or transit seal from a separate Vault cluster.

### Fault 2: Expired leases

```bash
# Symptom: application log
# pgx: ERROR: password authentication failed for user "v-orders-api-XYZ"

# In Vault: list leases for the database role
bao list sys/leases/lookup/database/creds/orders-api-role

# Check a specific lease
bao write sys/leases/lookup lease_id=database/creds/orders-api-role/LEASE_ID

# Check the ESO ExternalSecret status
kubectl get externalsecret orders-api-db-creds -n brewbase-production -o yaml
# → status.conditions[0].message: "SecretSyncedError: could not get secret data..."

# Force-refresh the ExternalSecret
kubectl annotate externalsecret orders-api-db-creds \
  -n brewbase-production \
  force-sync=$(date +%s) --overwrite

# Or: manually revoke and re-generate the lease
bao lease revoke database/creds/orders-api-role/LEASE_ID
bao read database/creds/orders-api-role
# → new dynamic credentials issued

# Restart the application pod to pick up new credentials
kubectl rollout restart deployment/orders-api -n brewbase-production
```

### Fault 3: Wrong Kubernetes auth binding

```bash
# Symptom: ESO logs
kubectl logs -n external-secrets deployment/external-secrets
# → "failed to authenticate: audience claim mismatch or service account not in bound_service_account_names"

# Diagnose: check the Vault role configuration
bao read auth/kubernetes/role/orders-api
# → bound_service_account_names: [orders]  ← WRONG: should be "orders-api"
# → bound_service_account_namespaces: [default]  ← WRONG: should be "brewbase-production"

# Check the actual ServiceAccount
kubectl get serviceaccount -n brewbase-production
# → orders-api (exists in brewbase-production, not "orders" in "default")

# Fix: update the Vault role
bao write auth/kubernetes/role/orders-api \
  bound_service_account_names=orders-api \
  bound_service_account_namespaces=brewbase-production \
  policies=orders-api \
  ttl=1h

# Verify: trigger ESO re-sync
kubectl annotate externalsecret orders-api-db-creds \
  -n brewbase-production \
  force-sync=$(date +%s) --overwrite

kubectl get externalsecret orders-api-db-creds -n brewbase-production
# → Status: SecretSynced  (success)
```

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant ESO as External Secrets Operator
    participant BAO as OpenBao
    participant K8S as Kubernetes API
    participant PG as PostgreSQL

    ESO->>BAO: POST auth/kubernetes/login (SA token)
    BAO->>K8S: TokenReview (validate SA token)
    K8S-->>BAO: Valid / Invalid
    BAO-->>ESO: Vault token (or 403 Forbidden)
    ESO->>BAO: GET database/creds/orders-api-role
    BAO-->>ESO: username, password, lease_id
    ESO->>K8S: Create/Update Secret orders-api-db-creds
    
    Note over BAO: Fault 1: sealed → 503 on all requests
    Note over BAO: Fault 2: lease expired → 401 from PG
    Note over BAO: Fault 3: wrong SA binding → 403 on login
```

## 6. Real-world engineering examples

**The weekend Vault restart:** OpenBao ran in a Docker container on a VM that was rebooted for a kernel patch at 2 AM Saturday. The Vault service started automatically. But with Shamir manual unseal, it started sealed. All applications that depended on Vault began failing at their next credential refresh. By 6 AM Saturday, 7 services had failed. The on-call engineer unsealed Vault at 8 AM. Post-incident: auto-unseal with AWS KMS configured; Vault health check added to the platform monitoring; on-call runbook updated with unseal procedure.

**The lease that expired overnight:** A Brewbase deployment configured `default_ttl: 1h` for database credentials and `refreshInterval: 2h` for ESO. The credentials expired after 1 hour; ESO would not refresh for another hour. At 2 AM, the credential expired; the application began logging `password authentication failed`. Post-incident: `refreshInterval` set to 25 minutes; `default_ttl` set to 1h; `max_ttl` set to 4h; alert added for `ExternalSecret` status != `SecretSynced`.

**The namespace rename that broke everything:** A platform team renamed the `brewbase` namespace to `brewbase-production` as part of an environment naming standardisation. The Vault Kubernetes auth roles were not updated. All ESO SecretStores immediately began failing because `bound_service_account_namespaces: [brewbase]` no longer matched the pods' actual namespace `brewbase-production`. Post-incident: Vault role configuration driven from Terraform with the namespace as a variable; namespace renames require Terraform plan review.

## 7. Technical demonstration

```bash
# Setup: broken Brewbase secrets environment
# (inject faults into the lab environment)

# --- Fault 1: Sealed Vault ---
# Check current status
bao status
# → Sealed: true

# Check if auto-unseal is configured
bao status | grep "Seal Type"
# → Seal Type: shamir

# Retrieve unseal key (from lab setup file)
UNSEAL_KEY=$(cat labs/LAB25_secrets_outage/unseal_key.txt)
bao operator unseal "$UNSEAL_KEY"

# Verify
bao status
# → Sealed: false
# → HA Mode: standby (single-node: disabled)

# --- Fault 2: Expired leases ---
# Check ESO status
kubectl get externalsecret -n brewbase-production
# → orders-api-db-creds: SecretSyncedError

# Read the error
kubectl get externalsecret orders-api-db-creds -n brewbase-production \
  -o jsonpath='{.status.conditions[0].message}'
# → "failed to get secret: ...lease expired..."

# Force Vault to issue new credentials
bao lease revoke -prefix database/creds/orders-api-role
bao read database/creds/orders-api-role

# Force ESO re-sync
kubectl annotate externalsecret orders-api-db-creds \
  -n brewbase-production \
  force-sync=$(date +%s) --overwrite

# Wait for sync
kubectl get externalsecret orders-api-db-creds -n brewbase-production -w
# → SecretSynced

# Restart pods to pick up new credentials
kubectl rollout restart deployment/orders-api -n brewbase-production
kubectl rollout status deployment/orders-api -n brewbase-production

# --- Fault 3: Wrong Kubernetes auth binding ---
# Check ESO logs
kubectl logs -n external-secrets \
  -l app.kubernetes.io/name=external-secrets \
  --tail=50 | grep -i "error\|failed"
# → "could not authenticate: service account 'orders-api' in namespace 'brewbase-production'
#    is not in allowed service accounts for role 'orders-api'"

# Inspect the Vault role
bao read auth/kubernetes/role/orders-api
# → bound_service_account_names: [orders]
# → bound_service_account_namespaces: [default]

# Get the actual ServiceAccount
kubectl get serviceaccount -n brewbase-production orders-api
# → orders-api exists in brewbase-production

# Fix the role
bao write auth/kubernetes/role/orders-api \
  bound_service_account_names="orders-api" \
  bound_service_account_namespaces="brewbase-production" \
  policies="orders-api" \
  ttl="1h"

# Verify the fix
bao read auth/kubernetes/role/orders-api
# → bound_service_account_names: [orders-api]
# → bound_service_account_namespaces: [brewbase-production]

# Trigger re-sync
kubectl annotate externalsecret orders-api-db-creds \
  -n brewbase-production force-sync=$(date +%s) --overwrite

kubectl get externalsecret orders-api-db-creds -n brewbase-production
# → SecretSynced

# --- Verify all services recovered ---
kubectl get pods -n brewbase-production
# → All Running (1/1)
kubectl get externalsecret -n brewbase-production
# → All SecretSynced
```

## 8. Hands-on lab

See [labs/LAB25_secrets_outage/README.md](../labs/LAB25_secrets_outage/README.md).

**Goal:** Starting from a Brewbase environment with injected secrets outage faults (sealed Vault, expired leases, wrong Kubernetes auth binding), diagnose and fix each fault, restore secrets delivery for all services, and write a runbook.

**Success criteria:**
- All three faults identified and fixed
- All `ExternalSecret` resources show `SecretSynced`
- All Brewbase pods running and healthy
- Runbook written with diagnosis steps for each fault type

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Restarting all pods before fixing the root cause | Pods restart, still fail because Vault is still broken | Fix the Vault issue first; then restart pods |
| Force-rotating all leases during a live incident | Multiple services go offline simultaneously | Rotate one service at a time; use `bao lease revoke` with specific lease IDs |
| Changing `bound_service_account_names` to wildcard to fix auth | All service accounts can now authenticate to any role | Fix the specific mismatch; never use wildcards in production Vault roles |

## 10. Best practices

1. **Configure auto-unseal before going to production** — a sealed Vault is a full outage; manual unseal requires key holders to be available 24/7.
2. **Alert on `ExternalSecret` status != `SecretSynced`** — ESO silently fails without an alert; set up a PodMonitor for ESO metrics.
3. **Set `refreshInterval` to `default_ttl / 2`** — this guarantees a re-sync before expiry.
4. **Store Vault role configuration in Terraform** — manual Vault role changes are error-prone; Terraform provides a source of truth and change history.
5. **Test secrets recovery in a staged environment quarterly** — secrets outages during production incidents are the worst time to discover a gap in the runbook.

## 11. Knowledge check

1. A Vault/OpenBao instance that is sealed means:
   a) The network firewall is blocking port 8200
   b) The barrier encryption key is not in memory; Vault cannot decrypt stored secrets and returns 503 on all requests
   c) Vault is in read-only mode due to a storage failure
   d) Vault's root token has expired

2. When an ESO `ExternalSecret` shows `SecretSyncedError` and the logs show "lease expired", the correct recovery order is:
   a) Delete and recreate the ExternalSecret
   b) Revoke the expired lease, let Vault issue new credentials, force-sync ESO, then restart the application pod
   c) Restart the OpenBao pod to clear the expired lease
   d) Update the application to use a longer-lived static credential as a fallback

3. An ESO `SecretStore` with `auth.kubernetes.role: "orders-api"` fails to authenticate when the Vault role has `bound_service_account_names: ["orders"]`. The fix is:
   a) Rename the Kubernetes ServiceAccount from `orders-api` to `orders`
   b) Update the Vault role to use `bound_service_account_names: ["orders-api"]`
   c) Change the ESO SecretStore to use a different auth method
   d) Create a new Vault role named `orders`

4. The most reliable way to prevent a sealed Vault from causing production outages after a restart is:
   a) Store the unseal key in a Kubernetes Secret for automatic retrieval
   b) Configure auto-unseal with a cloud KMS (AWS KMS, GCP Cloud KMS)
   c) Set `failurePolicy: Ignore` on the ESO SecretStore
   d) Configure Vault in `dev` mode which never seals

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a monitoring alert specification for each fault type: (a) sealed Vault (check the `/v1/sys/health` endpoint), (b) expired ESO sync (check `ExternalSecret` conditions), (c) Kubernetes auth failure (check ESO logs). For each alert, specify the metric or probe, the threshold, the severity, and the runbook link.
2. Simulate the lease expiry fault: configure a Brewbase lab with `default_ttl: 2m` (2 minutes) and `refreshInterval: 5m`. Observe the application failure after 2 minutes. Measure the outage duration and design the fix that prevents it from happening.
3. Write a Vault policy validation test: a shell script that (a) creates a Vault token with the `orders-api` policy, (b) verifies it can read `database/creds/orders-api-role`, (c) verifies it cannot read `database/creds/worker-role`, (d) verifies it cannot access `sys/mounts`. Run this test as part of the Vault configuration deployment pipeline.

## 13. Lesson summary

Three common secrets outage patterns: sealed Vault (restart without auto-unseal), expired leases (`refreshInterval` > `default_ttl`), and wrong Kubernetes auth binding (mismatched ServiceAccount or namespace in Vault role). Recovery follows a consistent pattern: diagnose first (check status, check ESO conditions, check logs), fix the root cause (unseal, revoke-and-reissue, fix the role), force-sync ESO, restart affected pods. Configure auto-unseal before production; alert on ESO status; store Vault role configuration in Terraform.

## 14. Further learning

- [OpenBao operator unseal](https://openbao.org/docs/commands/operator/unseal/) — unseal reference
- [ESO troubleshooting](https://external-secrets.io/latest/guides/troubleshooting-guide/) — SecretStore and ExternalSecret errors
- [Vault lease management](https://developer.hashicorp.com/vault/docs/concepts/lease) — lease lifecycle reference
- [Vault auto-unseal](https://developer.hashicorp.com/vault/docs/configuration/seal/awskms) — AWS KMS auto-unseal

---
id: C21-L21
title: "Troubleshooting: the cluster that rejects everything"
course: C21
module: C21-M6
lesson_number: 21
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

A policy engine that is misconfigured or unavailable does not silently fail — it blocks every admission request to the cluster. This lesson starts from a kind cluster where nothing deploys: a crashed policy engine behind a fail-closed webhook, a signature verification policy using the wrong identity, and two engines mutating the same field. The goal is to restore cluster operations safely without disabling all policy enforcement.

## 2. Prerequisites

- C21-L20: Kyverno policies and signed-images-only

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose deployment failures caused by unavailable or misconfigured admission webhooks
2. Restore cluster operations safely without disabling all policy enforcement
3. Design webhook availability settings and namespace exclusions that prevent recurrence

## 4. Conceptual explanation

### Three failure modes

| Fault | Symptom | Root cause |
|---|---|---|
| **Crashed policy engine (fail-closed webhook)** | All admissions rejected; `kubectl apply` returns webhook error | `failurePolicy: Fail` + policy engine pod not running |
| **Wrong signature identity** | Only Brewbase images rejected; other pods deploy | `subject` in `verifyImages` does not match the actual signer's identity |
| **Conflicting mutations** | Pod spec contains unexpected values; some pods fail to start | Kyverno and Gatekeeper/another engine both mutate the same field |

### Fault 1: Fail-closed webhook

When a webhook's `failurePolicy: Fail` is set and the backing service is unavailable, the Kubernetes API server fails all requests that the webhook was configured to handle.

```bash
# Symptom:
kubectl apply -f brewbase-orders-api.yaml
# Error from server: error calling webhook "validate.kyverno.svc":
# the server is currently unable to handle the request

# Diagnose: check webhook configuration
kubectl get validatingwebhookconfigurations

# Check which namespaces are excluded
kubectl get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg \
  -o jsonpath='{.webhooks[*].namespaceSelector}'

# Check if kube-system is excluded
kubectl get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg \
  -o json | jq '.webhooks[0].namespaceSelector'

# Is Kyverno running?
kubectl get pods -n kyverno
# → Kyverno pods not running (OOM, crash loop)
```

**Recovery options (least destructive first):**

1. **Restart the policy engine** — if the issue is temporary (OOM, transient error)
2. **Scale up the policy engine** — if it was under-provisioned
3. **Temporarily change `failurePolicy: Ignore`** — allows admission while the engine recovers
4. **Delete the webhook configuration** — last resort; removes all policy enforcement temporarily

```bash
# Option 1: Restart Kyverno
kubectl rollout restart deployment/kyverno -n kyverno

# Option 2: Scale up
kubectl scale deployment/kyverno --replicas=3 -n kyverno

# Option 3: Temporarily set failurePolicy: Ignore (requires audit trail)
kubectl patch validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg \
  --type=json \
  -p='[{"op": "replace", "path": "/webhooks/0/failurePolicy", "value": "Ignore"}]'
```

### Fault 2: Wrong signature identity

```bash
# Symptom: images rejected with signature error
kubectl apply -f orders-api-deployment.yaml
# Error: image signature verification failed:
# subject "https://github.com/OLD-ORG/app/..." does not match
# expected "https://github.com/brewbase/app/..."

# Diagnose: check the verifyImages policy
kubectl get clusterpolicy brewbase-verify-images \
  -o jsonpath='{.spec.rules[0].verifyImages[0].attestors}'

# Find the actual identity used to sign the image
cosign verify --key cosign.pub localhost:5000/brewbase-orders-api:latest \
  --output-file=/tmp/sig.json
cat /tmp/sig.json | jq '.[][0].cert.Subject'

# Fix: update the subject in the policy
kubectl patch clusterpolicy brewbase-verify-images \
  --type=json \
  -p='[{"op": "replace",
        "path": "/spec/rules/0/verifyImages/0/attestors/0/entries/0/keys/publicKeys",
        "value": "ACTUAL_PUBLIC_KEY_CONTENTS"}]'
```

### Fault 3: Conflicting mutations

```bash
# Symptom: pods deploy but have unexpected image references or spec fields
kubectl describe pod orders-api-xxx -n brewbase-production | grep Image:
# → Image: localhost:5000/brewbase-orders-api@sha256:UNEXPECTED_DIGEST

# Diagnose: which mutating webhooks are configured?
kubectl get mutatingwebhookconfigurations

# Check if Gatekeeper mutation is also configured
kubectl get assign -A  # Gatekeeper mutation objects

# Check if both Kyverno and Gatekeeper mutate the same field
kubectl get mutatingwebhookconfiguration gatekeeper-mutating-webhook-configuration \
  -o jsonpath='{.webhooks[*].rules}'

# Fix: determine which engine should own the mutation
# If Kyverno owns image mutation:
kubectl delete assign brewbase-image-mutation  # remove Gatekeeper mutation

# If Gatekeeper owns image mutation:
# Remove the mutate rule from the Kyverno policy
```

### Namespace exclusions — preventing recurrence

```yaml
# Kyverno Helm values: exclude system namespaces
# values.yaml for Kyverno Helm chart
config:
  excludeGroupRole:
    - system:*
  excludeNamespaces:
    - kube-system
    - kube-public
    - kube-node-lease
    - kyverno
```

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant DEV as Developer
    participant API as Kubernetes API Server
    participant KYVERNO as Kyverno webhook
    participant GATE as Gatekeeper webhook

    DEV->>API: kubectl apply orders-api.yaml
    API->>KYVERNO: Call validating webhook (failurePolicy: Fail)
    KYVERNO-->>API: HTTP 503 (Kyverno pod OOM crashed)
    API-->>DEV: Error: webhook denied: the server is currently unable to handle the request
    
    Note over DEV: ALL admissions failing — not just policy violations
    Note over KYVERNO: Recovery: restart Kyverno → restore normal operation
```

## 6. Real-world engineering examples

**The Kubernetes upgrade that crashed Kyverno:** A team upgraded their kind cluster from Kubernetes 1.28 to 1.30. The Kyverno version installed (3.0.x) was not compatible with Kubernetes 1.30's admission API changes. Kyverno crashed on startup. Because `failurePolicy: Fail` was set, all admission requests failed. The team could not deploy anything, including Kyverno itself. Recovery: temporarily set `failurePolicy: Ignore` by directly patching the webhook configuration; upgraded Kyverno; re-enabled `failurePolicy: Fail`. Post-incident: Kyverno excluded from its own webhook scope; version compatibility matrix checked before cluster upgrades.

**The wrong organisation name in the verifyImages policy:** A team migrated their GitHub organisation from `old-org` to `brewbase`. They updated the signing workflow and the cosign key but forgot to update the `subject` field in the Kyverno `verifyImages` policy. For 3 days after the migration, every new image deployment failed with a subject mismatch error. Post-incident: subject field in the policy driven from a ConfigMap that is updated as part of the pipeline.

**The two mutations that disagreed:** A team had both Kyverno and Gatekeeper deployed. Kyverno's `mutateDigest: true` rewrote image tags to digests. Gatekeeper's `Assign` mutation also modified the same image field, reverting the digest back to a tag. The resulting pod had an unsigned tag reference. The admission check had already passed at the time of mutation, so no error was raised. Post-incident: mutual exclusion rule — if Kyverno owns image mutation in a namespace, Gatekeeper's image mutation must be disabled for that namespace.

## 7. Technical demonstration

```bash
# Setup: broken cluster with 3 injected faults
bash labs/LAB21_cluster_rejects_everything/setup_broken_state.sh

# This introduces:
# 1. Kyverno pods OOM-killed; failurePolicy: Fail on webhook
# 2. verifyImages subject points to old-org instead of brewbase
# 3. Both Kyverno and Gatekeeper mutate image field

# --- Diagnose Fault 1: Crashed Kyverno ---
# Try to deploy
kubectl apply -f k8s/manifests/orders-api.yaml -n brewbase-production
# → Error: webhook denied: unable to handle request

# Check if it's a policy violation or a webhook availability issue
kubectl get pods -n kyverno
# → kyverno-xxx: OOMKilled

# Confirm it's availability, not policy
kubectl get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg \
  -o jsonpath='{.webhooks[0].failurePolicy}'
# → Fail

# Fix: scale up Kyverno with more memory
kubectl set resources deployment/kyverno -n kyverno \
  --limits=memory=512Mi --requests=memory=256Mi
kubectl rollout restart deployment/kyverno -n kyverno
kubectl rollout status deployment/kyverno -n kyverno

# --- Diagnose Fault 2: Wrong identity ---
kubectl apply -f k8s/manifests/orders-api.yaml -n brewbase-production
# → Error: subject "https://github.com/old-org/app/..." does not match

# Check actual identity
grep "subject\|issuer" <<< "$(kubectl get clusterpolicy brewbase-verify-images -o yaml)"
# → subject: "https://github.com/old-org/app/..."

# Fix: update to correct identity
kubectl patch clusterpolicy brewbase-verify-images --type=json \
  -p='[{"op": "replace",
        "path": "/spec/rules/0/verifyImages/0/attestors/0/entries/0/keyless/subject",
        "value": "https://github.com/brewbase/app/.github/workflows/release.yml@refs/heads/main"}]'

# --- Diagnose Fault 3: Conflicting mutations ---
# Deploy and check the resulting image reference
kubectl apply -f k8s/manifests/orders-api.yaml -n brewbase-production
kubectl get pod orders-api-xxx -n brewbase-production \
  -o jsonpath='{.spec.containers[0].image}'
# → localhost:5000/brewbase-orders-api:latest (tag, not digest — mutation conflict)

# Find conflicting mutations
kubectl get mutatingwebhookconfigurations
kubectl get assign -A

# Fix: remove Gatekeeper image mutation
kubectl delete assign brewbase-image-mutation-gatekeeper

# Verify: redeploy and check
kubectl rollout restart deployment/orders-api -n brewbase-production
kubectl get pod -n brewbase-production -o jsonpath='{.items[0].spec.containers[0].image}'
# → localhost:5000/brewbase-orders-api@sha256:abc123... (digest — Kyverno mutation working)

# --- Write incident note ---
cat > INCIDENT_NOTE_L21.md << 'EOF'
# Incident Note: Cluster Admission Failures — 2026-11-24

## Faults
1. Kyverno OOM-killed behind fail-closed webhook → all admissions rejected
2. verifyImages subject mismatch after org rename → Brewbase images rejected
3. Kyverno + Gatekeeper both mutating image field → digest reverted to tag

## Recovery actions
1. Increased Kyverno memory limits; rolling restart
2. Updated subject in verifyImages policy to new org name
3. Removed conflicting Gatekeeper image mutation

## Prevention
- Kyverno resource limits set conservatively; PodDisruptionBudget ensures 2+ replicas
- Policy source-of-truth (subject field) driven from ConfigMap updated by CI
- Policy ownership matrix: Kyverno owns image mutation in production; Gatekeeper owns tagging
EOF
```

## 8. Hands-on lab

See [labs/LAB21_cluster_rejects_everything/README.md](../labs/LAB21_cluster_rejects_everything/README.md).

**Goal:** Restore a kind cluster with a crashed policy engine, a signature policy with the wrong identity, and two engines mutating the same field. Restore deployments for Brewbase and kube-system, fix each fault, and write an incident note.

**Success criteria:**
- All three faults identified, documented and fixed
- Brewbase and kube-system workloads deploy successfully
- Policy enforcement is active after recovery (not disabled)
- Incident note with prevention actions for each fault

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Deleting the webhook to restore admission | Policy enforcement is gone | Restart the policy engine first; delete webhook only as last resort |
| Fixing only the specific workload that failed | Same error on next deployment | Fix the root cause in the policy, not in the workload |
| Restarting the cluster instead of debugging | Root cause unknown; will recur | Diagnose the specific fault before making changes |

## 10. Best practices

1. **Never deploy a single-replica policy engine with `failurePolicy: Fail`** — 3+ replicas + PodDisruptionBudget.
2. **Exclude the policy engine's own namespace from its webhook scope** — prevents the engine from blocking its own restart.
3. **Assign policy ownership clearly** — if Kyverno owns a field (image, securityContext), Gatekeeper must not also mutate it.
4. **Drive policy identity claims from pipeline-managed values** — changes to signing identity should automatically propagate to policy configuration.
5. **Test recovery procedures in staging** — if a policy engine crash blocks everything, the recovery procedure must be documented and practiced.

## 11. Knowledge check

1. A webhook with `failurePolicy: Fail` and an unavailable backing service:
   a) Silently allows all requests through
   b) Rejects all admission requests that the webhook was configured to handle
   c) Retries the request every 30 seconds until the service recovers
   d) Falls back to built-in admission control

2. The safest first step when a fail-closed webhook is preventing all admissions is:
   a) Delete the webhook configuration to restore access
   b) Restart or scale up the policy engine pods
   c) Restart the kube-apiserver
   d) Recreate the cluster from scratch

3. Two admission controllers mutating the same field on the same pod can cause:
   a) The pod to fail to schedule
   b) Unexpected final values as the last mutation overwrites the previous — potentially reverting a security fix
   c) An API server error that prevents the pod from being created
   d) A namespace conflict that requires manual resolution

4. To prevent a Kyverno crash from blocking kube-system workloads:
   a) Set `failurePolicy: Ignore` globally
   b) Exclude `kube-system` from the webhook's namespace selector and ensure Kyverno runs with 3+ replicas
   c) Deploy Kyverno in the kube-system namespace
   d) Use a separate Kyverno deployment for system namespaces

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design a Kyverno deployment configuration (Helm values) for a production cluster that: (a) uses 3 replicas, (b) excludes kube-system and kyverno namespaces from all webhook scopes, (c) sets appropriate resource requests and limits, (d) uses a PodDisruptionBudget to ensure at least 2 replicas are always available.
2. Write a runbook for responding to "cluster rejects all admissions" that covers: (a) how to diagnose whether the issue is a policy violation or webhook unavailability, (b) the step-by-step recovery procedure for a crashed Kyverno, (c) how to verify policy enforcement is restored (not just admissions working).
3. Research break-glass procedures for admission control. How can a team temporarily widen a Kyverno policy (e.g., to allow an unsigned image in an emergency) while maintaining an audit trail? Design the procedure and the technical implementation.

## 13. Lesson summary

Three fault types block admissions: crashed policy engine (fail-closed webhook), wrong signing identity in `verifyImages`, and conflicting mutations between engines. Diagnose by distinguishing webhook availability errors from policy violation errors. Recover by restarting the engine first; delete webhooks only as a last resort. Prevent recurrence: 3+ replicas, exclude system namespaces, assign clear policy ownership, drive identity claims from pipeline-managed configuration. Document and practice recovery procedures — a cluster where nothing deploys is a production incident.

## 14. Further learning

- [Kyverno troubleshooting](https://kyverno.io/docs/troubleshooting/) — webhook issues and recovery
- [Kubernetes admission webhook best practices](https://kubernetes.io/docs/reference/access-authn-authz/extensible-admission-controllers/#best-practices-and-warnings)
- [Kyverno HA deployment](https://kyverno.io/docs/installation/high-availability/) — 3-replica setup
- [Webhook failure modes](https://kubernetes.io/docs/reference/access-authn-authz/extensible-admission-controllers/#webhook-configuration) — failurePolicy reference

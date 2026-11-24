---
id: C23-L15
title: "Troubleshooting: the database that never becomes ready"
course: C23
module: C23-M4
lesson_number: 15
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

A `BrewbaseDatabaseClaim` created 20 minutes ago is still `Pending`. This lesson teaches the diagnostic hierarchy for stuck Crossplane composite resources: provider health, composition errors, managed resource status, Helm release failures, and RBAC errors.

## 2. Prerequisites

- C23-L13: Crossplane providers, managed resources and compositions

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose a stuck composite resource using Crossplane status conditions
2. Identify and fix provider package failures, RBAC errors, and composition mismatches
3. Interpret Crossplane event messages from `kubectl describe`
4. Add a monitoring alert for composite resources that are unhealthy for >10 minutes

## 4. Conceptual explanation

### The diagnostic hierarchy

When a `BrewbaseDatabaseClaim` is `Pending`, work through these layers from top to bottom:

```
1. Crossplane core health (is the Crossplane controller running?)
2. Provider health (is provider-helm Installed and Healthy?)
3. Function health (is function-patch-and-transform Healthy?)
4. XRD/Composition (is the XRD accepted? Does the composition reference the right XRD?)
5. CompositeResource conditions (what do the status conditions say?)
6. Managed Resource conditions (what does the Release say?)
7. Provider controller logs (what does provider-helm say about the Release?)
8. Underlying resource (what does the Helm release/pod say?)
```

### Common failure patterns

**1. Provider not Healthy — package pull failure**
```
Symptom: provider-helm status: Installed=True, Healthy=False
Cause: The provider image cannot be pulled (registry unreachable, image tag changed)
Diagnosis:
  kubectl describe provider provider-helm | grep -A 10 "Conditions:"
  # Shows: Message: cannot pull package: ...
Fix:
  - Check if the image tag exists: docker pull xpkg.upbound.io/crossplane-contrib/provider-helm:v0.19.0
  - If the tag was yanked, update provider-helm.yaml to a newer tag
  - If the registry is unreachable from the cluster, check egress rules
```

**2. Composition not found**
```
Symptom: Claim status shows "cannot find composition"
Cause: The composition name in the XRD defaultCompositionRef does not match any existing composition
Diagnosis:
  kubectl describe brewbasedatabaseclaim orders-db -n orders-team
  # Shows: cannot find composition: "brewbasedatabase-helm" not found
Fix:
  - kubectl get composition | grep brewbase
  - Check for typos between XRD's defaultCompositionRef and the composition name
```

**3. Function not found**
```
Symptom: Composition fails with "cannot call function"
Cause: The composition references function-patch-and-transform but the function is not installed
Diagnosis:
  kubectl describe brewbasedatabase <name>
  # Shows: cannot call function "function-patch-and-transform": not found
Fix:
  kubectl apply -f crossplane/functions/function-patch-and-transform.yaml
  kubectl wait function/function-patch-and-transform --for=condition=Healthy --timeout=120s
```

**4. RBAC error — provider cannot create resources**
```
Symptom: Release managed resource shows "forbidden" error
Cause: The provider-helm service account lacks permission to create resources in the target namespace
Diagnosis:
  kubectl describe release <release-name> -n crossplane-system
  # Shows: cannot apply patch: releases is forbidden: User "system:serviceaccount:crossplane-system:provider-helm" cannot create resource "releases"
Fix:
  - Check the ClusterRoleBinding for provider-helm
  - In production: grant the specific verbs and resources the provider needs in the specific namespaces
  - In lab: cluster-admin binding (acceptable for local kind cluster only)
```

**5. Helm chart not found or unreachable**
```
Symptom: Release managed resource shows "chart not found"
Cause: The Helm repository is unreachable from the cluster, or the chart version was yanked
Diagnosis:
  kubectl describe release <name> -n crossplane-system | grep -A 5 "Message:"
  # Shows: failed to install release: failed to pull chart: ...
Fix:
  - Check if the chart repository is accessible: helm repo add bitnami https://charts.bitnami.com/bitnami && helm search repo bitnami/postgresql
  - If the chart version was removed (DEP-27: Bitnami moved charts to OCI in 2023), update the chart source in the composition
```

**6. Kyverno policy denying the provisioned pod**
```
Symptom: PostgreSQL pod stuck in Pending; pod describe shows admission error
Cause: Kyverno policy denies the PostgreSQL Helm chart's default pod spec (runs as root)
Diagnosis:
  kubectl describe pod <postgresql-pod> -n brewbase-databases
  # Shows: Error from server: admission webhook "kyverno-resource-validating-webhook-cfg.kyverno.svc" denied the request
Fix:
  - Add Kyverno exceptions for the postgresql-* pod selector in brewbase-databases namespace
  - Or patch the composition to override the chart's security context values
```

## 5. Architecture and working principles

```mermaid
graph TD
    CLAIM["BrewbaseDatabaseClaim\nstatus: Pending"]
    CHECK1["1. Crossplane pods running?\nkubectl get pods -n crossplane-system"]
    CHECK2["2. Provider Healthy?\nkubectl describe provider provider-helm"]
    CHECK3["3. Function Healthy?\nkubectl describe function function-patch-and-transform"]
    CHECK4["4. XR conditions?\nkubectl describe brewbasedatabase <name>"]
    CHECK5["5. MR conditions?\nkubectl describe release <name>"]
    CHECK6["6. Pod running?\nkubectl get pods -n brewbase-databases"]

    CLAIM --> CHECK1 --> CHECK2 --> CHECK3 --> CHECK4 --> CHECK5 --> CHECK6

    style CLAIM fill:#c62828,color:#fff
    style CHECK6 fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The chart version that disappeared:** A platform team's composition referenced `bitnami/postgresql:12.1.0`. Bitnami moved their charts to OCI registry in 2023 (DEP-27). The old repository stopped serving new versions and eventually became unavailable for older versions. Claims started failing with "failed to pull chart." Fix: update the composition to use the OCI registry source (`oci://registry-1.docker.io/bitnamicharts/postgresql:15.5.38`). Lesson: composition dependencies (Helm chart versions) need the same dependency management as application dependencies.

**The RBAC error nobody noticed for 3 days:** A platform team's provider-helm service account had a ClusterRoleBinding to `cluster-admin`. After a security hardening pass, the binding was removed and the provider was given a more restrictive Role. The Role did not include `create` permission for `releases.helm.crossplane.io`. Claims submitted during those 3 days silently failed. Post-incident: added a Prometheus alert for `crossplane_managed_resource_exists{synced="False"}` count > 0 for >5 minutes.

**The Kyverno policy that blocked in-cluster databases:** A platform team added a cluster-wide Kyverno policy requiring non-root containers. The Bitnami PostgreSQL chart's default runs as root. All BrewbaseDatabase claims started failing. Fix: (1) add a Kyverno exception for the `brewbase-databases` namespace (the platform team's trusted namespace); (2) add the exception to the Kyverno policy, not to the composition. The exception was reviewed and approved by security.

## 7. Technical demonstration

```bash
#!/bin/bash
# crossplane_diagnose.sh — diagnostic script for a stuck Brewbase claim

CLAIM_NAME="${1:-orders-db}"
NAMESPACE="${2:-orders-team}"

echo "=== Crossplane Diagnostic: $CLAIM_NAME in $NAMESPACE ==="

echo ""
echo "--- 1. Crossplane core pods ---"
kubectl get pods -n crossplane-system --no-headers | \
  awk '{print $1, $3}'

echo ""
echo "--- 2. Provider health ---"
kubectl get provider -o custom-columns=\
"NAME:.metadata.name,INSTALLED:.status.conditions[?(@.type=='Installed')].status,HEALTHY:.status.conditions[?(@.type=='Healthy')].status"

echo ""
echo "--- 3. Function health ---"
kubectl get function -o custom-columns=\
"NAME:.metadata.name,INSTALLED:.status.conditions[?(@.type=='Installed')].status,HEALTHY:.status.conditions[?(@.type=='Healthy')].status"

echo ""
echo "--- 4. Claim status ---"
kubectl get brewbasedatabaseclaims "$CLAIM_NAME" -n "$NAMESPACE" \
  -o jsonpath='{range .status.conditions[*]}{.type}: {.status} — {.message}{"\n"}{end}'

echo ""
echo "--- 5. CompositeResource events ---"
XR_NAME=$(kubectl get brewbasedatabaseclaims "$CLAIM_NAME" -n "$NAMESPACE" \
  -o jsonpath='{.spec.resourceRef.name}' 2>/dev/null)
if [ -n "$XR_NAME" ]; then
  kubectl describe brewbasedatabase "$XR_NAME" | grep -A 3 "Events:"
else
  echo "No composite resource found yet"
fi

echo ""
echo "--- 6. Managed resource status ---"
kubectl get releases -A --no-headers 2>/dev/null | grep "$CLAIM_NAME" | \
  awk '{print $1, $2, $4}' || echo "No releases found"

echo ""
echo "--- 7. Pods in brewbase-databases ---"
kubectl get pods -n brewbase-databases --no-headers 2>/dev/null || echo "Namespace not found"
```

## 8. Hands-on lab

**Lab C23-LAB15: Fix the database that never becomes ready** (starts from a broken environment with 4 injected faults)

**Injected faults:**
1. `function-patch-and-transform` not installed
2. Composition references a non-existent XRD version
3. provider-helm service account lacks create permission on `releases` in `brewbase-databases`
4. Kyverno policy blocks non-root containers in `brewbase-databases` namespace (needs exception)

**Success criteria:**
- All 4 faults diagnosed, root causes identified, and fixes applied
- BrewbaseDatabaseClaim `orders-db` in `orders-team` namespace: Ready=True
- PostgreSQL pod running and ready in `brewbase-databases` namespace
- Incident note written for each fault (root cause, fix, prevention)
- Prometheus alert added for `synced=False` managed resources

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Checking only the claim, not the composition and provider | Miss the root cause layer | Work through the full 7-layer diagnostic hierarchy |
| Fixing the composition without checking existing claims | Existing claims may need manual re-reconciliation | Force reconciliation: `kubectl annotate brewbasedatabaseclaim <name> crossplane.io/paused=false -n <ns>` |
| Granting cluster-admin in production | Security risk | Scope the provider service account to minimum required verbs and resources |

## 10. Best practices

1. **Alert on unhealthy managed resources** — add a Prometheus alert for `crossplane_managed_resource_exists{synced="False"}` for >10 minutes; silent failures are the most dangerous.
2. **Test compositions after every Crossplane upgrade** — composition function APIs change between Crossplane minor versions.
3. **Document the diagnostic hierarchy** — write a runbook page in Backstage TechDocs so teams can self-diagnose before opening a ticket.
4. **Monitor provider and function health** — add `crossplane_provider_installed`, `crossplane_provider_healthy` to the platform dashboard.
5. **Kyverno exceptions require review** — treat Kyverno exceptions as a code review; a blanket exception for a whole namespace is acceptable only for platform-team-owned namespaces.

## 11. Knowledge check

1. When a `BrewbaseDatabaseClaim` shows `Ready=False`, the first diagnostic step is:
   a) Check the PostgreSQL pod logs
   b) Start at the top of the diagnostic hierarchy: Crossplane core pods, then provider health, then function health — working down each layer until you find the first unhealthy component, which is usually the root cause
   c) Delete the claim and recreate it
   d) Check the Backstage scaffolder logs

2. `crossplane_managed_resource_exists{synced="False"}` is a valuable alert metric because:
   a) It measures Crossplane memory usage
   b) A synced=False managed resource means Crossplane cannot reconcile the actual infrastructure to the desired state — this is a silent failure (the claim stays Pending or Degraded but no error is surfaced to the team); alerting on it catches failures before teams notice
   c) It measures the number of managed resources
   d) It fires when a provider is installing

3. The most common root cause of a provider being `Installed=True, Healthy=False` is:
   a) The provider is using too much memory
   b) The provider package image cannot be pulled — either the registry is unreachable from the cluster, the image tag was yanked, or the tag changed in a package update
   c) The provider's composition is misconfigured
   d) The provider lacks a ClusterRole

4. A Kyverno policy that blocks non-root containers in `brewbase-databases` affects Crossplane because:
   a) Crossplane itself requires root access
   b) The Bitnami PostgreSQL Helm chart's default pod spec runs as root; when Kyverno denies the pod, the Helm release fails to install, causing the managed resource to show an error, which propagates up to the composite resource and claim as `Ready=False`
   c) Kyverno blocks all Helm chart installations
   d) Crossplane compositions do not support non-root containers

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the complete Crossplane diagnostic runbook as a TechDocs page (Markdown, `docs/crossplane-diagnostics.md`). Include: the 7-layer diagnostic hierarchy, a command for each layer, expected output for each layer when healthy, and the most common error messages with their fixes. This becomes the first TechDocs page teams read when their claim is stuck.
2. Write a Prometheus alerting rule (PrometheusRule YAML) that alerts when: (a) any managed resource has been `synced=False` for >10 minutes, (b) any provider has been `Healthy=False` for >5 minutes. Set the alert severity appropriately (which is worse: a provider being unhealthy, or a managed resource being unsynced?).
3. Research Crossplane's `crossplane beta trace` CLI command. How does it show the full resource tree from a claim down to the managed resources? Write an example output for a healthy `BrewbaseDatabaseClaim` and an unhealthy one (with an error at the managed resource layer). How does this compare to working through the diagnostic hierarchy manually?

## 13. Lesson summary

A stuck `BrewbaseDatabaseClaim` has a root cause in one of seven layers: Crossplane core, provider health, function health, XRD/composition, composite resource conditions, managed resource conditions, or the underlying provisioned resource. The most common failures are: provider image pull failures (package registry unreachable), composition not found (name mismatch), RBAC errors (provider lacks permissions), and policy violations (Kyverno blocking the provisioned pod). The diagnostic tool is `kubectl describe` at each layer, working top-down. Prevention: alert on `synced=False` managed resources for >10 minutes; write a runbook in TechDocs so teams can self-diagnose before escalating.

## 14. Further learning

- [Crossplane troubleshooting guide](https://docs.crossplane.io/latest/guides/troubleshoot-crossplane/) — official reference
- [crossplane beta trace](https://docs.crossplane.io/latest/cli/command-reference/#beta-trace) — full resource tree visualization
- [Kyverno exceptions](https://kyverno.io/docs/writing-policies/exceptions/) — policy exception design

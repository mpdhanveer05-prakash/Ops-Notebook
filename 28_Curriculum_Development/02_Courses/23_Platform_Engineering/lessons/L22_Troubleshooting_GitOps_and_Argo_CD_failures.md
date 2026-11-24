---
id: C23-L22
title: "Troubleshooting: GitOps and Argo CD failures"
course: C23
module: C23-M5
lesson_number: 22
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Argo CD is the deployment engine of the Brewbase platform. When it fails — sync errors, OutOfSync applications, hook failures, RBAC blocks — services stop deploying. This lesson teaches the diagnostic hierarchy for GitOps failures and how to fix the most common Argo CD failure modes.

## 2. Prerequisites

- C23-L10: Golden path to production with GitOps and observability defaults
- C15-L29: Argo CD and GitOps

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose Argo CD sync failures using the UI, CLI, and event logs
2. Fix the most common sync error categories: Helm template errors, permission denied, hook failures, and resource conflicts
3. Force a sync and understand the risks of doing so
4. Configure an Argo CD RBAC policy that follows least privilege

## 4. Conceptual explanation

### Argo CD sync failure taxonomy

| Error category | Symptom | Root cause |
|---|---|---|
| **Helm template error** | `ComparisonError: Failed to generate manifests` | Invalid values, missing templates, Helm schema violation |
| **Permission denied (RBAC)** | `Forbidden: User "system:serviceaccount:argocd:argocd-application-controller" cannot...` | Argo CD service account lacks permission to create/update resource |
| **Resource conflict** | `Operation cannot be fulfilled: the object has been modified` | Another controller or manual edit modified the same resource |
| **Hook failure** | `Job.batch ... failed` | A sync hook (pre-sync, post-sync) job failed |
| **OutOfSync only (no error)** | Application shows OutOfSync but no error message | Live resources differ from Git; often caused by manual edits |
| **ApplicationSet not generating** | No Application created for a new service | Generator path pattern does not match the directory, or the gitops repo is unreachable |

### Diagnostic hierarchy

```
1. Argo CD UI: check Application status, error message, and events
2. argocd CLI: argocd app get <name> --hard-refresh
3. kubectl: kubectl describe application <name> -n argocd
4. Argo CD application-controller logs: kubectl logs -n argocd deployment/argocd-application-controller
5. kubectl: check the specific resource that failed (kubectl describe pod <name>)
6. Git: verify the gitops repository and commit that Argo CD is syncing from
```

### Common failure patterns and fixes

**1. Helm template error — values schema violation**
```
Error: ComparisonError: Failed to generate manifests
       helm template: Error: ... values don't meet the requirements of JSON schema
Cause: A new Kyverno policy was added, but the Helm chart values.yaml was not updated
Fix:
  - Render the chart locally: helm template my-release ./helm/brewbase-service/ --values gitops/dev/orders-api/values.yaml
  - Identify the failing field
  - Update values.yaml in the gitops repository
  - Push the fix and re-sync
```

**2. RBAC error — Argo CD cannot create a resource**
```
Error: Forbidden: User "system:serviceaccount:argocd:argocd-application-controller"
       cannot create resource "servicemonitors" in group "monitoring.coreos.com"
Cause: The Prometheus CRD was installed, but Argo CD's service account was not granted
       permissions to manage it
Fix:
  kubectl create clusterrole argocd-servicemonitors \
    --verb=get,list,watch,create,update,patch,delete \
    --resource=servicemonitors.monitoring.coreos.com
  kubectl create clusterrolebinding argocd-servicemonitors \
    --clusterrole=argocd-servicemonitors \
    --serviceaccount=argocd:argocd-application-controller
  argocd app sync orders-api
```

**3. Hook failure — post-deploy smoke test fails**
```
Error: Sync operation failed: hook "post-sync-smoke-test" failed
Cause: The post-sync Job runs a smoke test; the test found a regression in the new deployment
Diagnosis:
  kubectl get job -n orders-team-dev | grep post-sync
  kubectl logs job/<post-sync-job-name> -n orders-team-dev
Fix:
  - If the test is correct: the deployment has a regression; rollback the image
  - If the test is flaky: fix the test; set hook.argocd.argoproj.io/hook-delete-policy: HookSucceeded
  - If the test requires a stable dependency: add a sync wave (--wave -1 for dependencies)
```

**4. ApplicationSet not generating**
```
Symptom: New service pushed to gitops/dev/ but no Argo CD Application created
Diagnosis:
  kubectl logs -n argocd deployment/argocd-applicationset-controller | tail -100
  # Check for: "error generating params" or "error listing paths"
Common causes:
  - Git repository unreachable: check Forgejo credentials and Repository registration in Argo CD
  - Path pattern mismatch: ApplicationSet uses 'gitops/dev/*' but file is at 'dev/orders-api/values.yaml'
  - Parsing error in the new gitops file: a YAML syntax error in the new file causes the entire generator to fail silently
Fix:
  argocd repo list   # check if gitops repo is accessible
  kubectl describe applicationset brewbase-dev-services -n argocd  # check generator status
```

### Forcing a sync and understanding the risks

```bash
# Force a hard refresh (re-fetches Git, re-renders Helm, re-compares live state)
argocd app sync orders-api --force

# Force a sync that ignores OutOfSync status (use with caution)
argocd app sync orders-api --replace

# --replace: replaces resources instead of patching; use when a resource was manually modified
# and kubectl apply cannot reconcile the diff
# RISK: --replace on a running Deployment rolls it out; causes a brief restart
```

**When to use `--replace`:** A resource was manually modified in ways that cannot be reconciled with `kubectl apply`. For example, someone ran `kubectl edit deployment orders-api` and added fields that Argo CD's apply strategy cannot remove.

**When NOT to use `--replace`:** Never in production without understanding the rollout impact. `--replace` on a Deployment triggers a full rollout.

### Argo CD RBAC policy (least privilege for teams)

```yaml
# argocd/rbac/argocd-rbac-cm.yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: argocd-rbac-cm
  namespace: argocd
data:
  policy.default: role:readonly
  policy.csv: |
    # Platform engineers can manage all applications
    p, role:platform-admin, applications, *, */*, allow
    p, role:platform-admin, clusters, get, *, allow
    p, role:platform-admin, repositories, *, *, allow
    
    # Teams can sync their own applications (dev only)
    p, role:orders-team, applications, sync, brewbase-dev/dev-orders-*, allow
    p, role:orders-team, applications, get, brewbase-dev/dev-orders-*, allow
    
    # Group assignments
    g, platform-team, role:platform-admin
    g, orders-team, role:orders-team
```

Teams can sync their own dev applications but cannot modify production applications or other teams' applications.

## 5. Architecture and working principles

```mermaid
graph TD
    SYNC_FAIL["Argo CD sync failure\n(ComparisonError / Forbidden / HookFailed)"]
    CHECK_UI["Check Argo CD UI\n(error message on app)"]
    CHECK_APP["argocd app get --hard-refresh\n(force re-compare)"]
    CHECK_LOGS["Application-controller logs\n(root cause layer)"]
    CHECK_RESOURCE["kubectl describe failed resource\n(pod/job/deployment)"]
    CHECK_GIT["Check gitops repo\n(correct path? valid YAML?)"]
    FIX["Apply fix\n(values.yaml / RBAC / hook / path)"]
    RESYNC["Re-sync application"]

    SYNC_FAIL --> CHECK_UI --> CHECK_APP --> CHECK_LOGS --> CHECK_RESOURCE --> CHECK_GIT --> FIX --> RESYNC

    style SYNC_FAIL fill:#c62828,color:#fff
    style RESYNC fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The RBAC error that stopped all ServiceMonitor deployments:** A platform team installed the Prometheus operator after Argo CD was already managing services. The ServiceMonitor CRD was new; Argo CD's service account had not been granted permissions to manage it. All service deployments that included a ServiceMonitor failed with `Forbidden`. Teams were paged about deployment failures before the platform team identified the root cause. Post-incident: a CI check added that verifies Argo CD has RBAC permissions for all CRD groups used in golden path templates.

**The ApplicationSet silent failure:** A platform team updated the gitops repository structure from `gitops/dev/` to `services/dev/`. The ApplicationSet's directory generator was updated. However, 2 new services were pushed to the old path (`gitops/dev/`) by teams whose documentation was out of date. No Application was created for those services. The teams assumed Argo CD was slow. Post-incident: an alert added — if a Backstage entity with `lifecycle: experimental` has no Argo CD Application after 30 minutes, alert the platform team.

**The post-sync hook that caused a rollback cascade:** A team added a post-sync smoke test hook that ran `curl /health`. The health endpoint returned 503 for 10 seconds during cold start. The hook job timed out at 60 seconds (which included the 10-second cold start), so it failed. Argo CD rolled back the deployment automatically. The team received rollback alerts at 3am. Fix: add a retry loop in the smoke test script (retry 5 times with 15-second intervals); increase hook timeout to 120 seconds.

## 7. Technical demonstration

```bash
# Diagnose a failing Argo CD application
APP_NAME="dev-orders-api"

# Step 1: Get current status
argocd app get $APP_NAME

# Step 2: Get events (most recent first)
kubectl get events -n argocd \
  --field-selector involvedObject.name=$APP_NAME \
  --sort-by=.lastTimestamp | tail -20

# Step 3: Hard refresh (re-fetch Git + re-compare)
argocd app sync $APP_NAME --dry-run

# Step 4: If sync error, get the full error
kubectl describe application $APP_NAME -n argocd | grep -A 20 "Operation State:"

# Step 5: If Helm template error, render locally
argocd app manifests $APP_NAME --source=live  2>&1 | head -50

# Step 6: If RBAC error, check the resource that failed
# (from the error message, extract the resource type and check if Argo CD has permission)
kubectl auth can-i create servicemonitors.monitoring.coreos.com \
  --as=system:serviceaccount:argocd:argocd-application-controller

# Step 7: Resync after fix
argocd app sync $APP_NAME
```

## 8. Hands-on lab

**Lab C23-LAB22: Fix the Argo CD that won't sync** (starts from a broken environment with 4 injected faults)

**Injected faults:**
1. `dev-orders-api` Helm chart has a schema violation (new required field not in values.yaml)
2. `dev-inventory-api` ServiceMonitor fails with Forbidden (RBAC not configured for `monitoring.coreos.com`)
3. `dev-worker` post-sync hook failing (health check returns 503 for 15 seconds)
4. ApplicationSet not generating an application for a new service (file at wrong path)

**Success criteria:**
- All 4 faults diagnosed and fixed
- All applications in `Synced / Healthy` state
- RBAC policy added for `servicemonitors.monitoring.coreos.com`
- Post-sync hook has retry logic and increased timeout
- Incident note written for each fault

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using `--force --replace` in production | Full Deployment rollout, brief service disruption | Use `--replace` only after understanding its rollout impact; never without a rollback plan |
| Ignoring ApplicationSet silent failures | Services created but never deployed | Add an alert for Backstage entities without an Argo CD Application after 30 minutes |
| Post-sync hooks with no retry | Intermittent health check failures cause unnecessary rollbacks | Add retry loops and appropriate timeouts to all sync hooks |

## 10. Best practices

1. **Hard refresh before troubleshooting** — `argocd app sync --dry-run` forces a fresh comparison; stale cache causes false OutOfSync states.
2. **Never use `--replace` in production without a maintenance window** — it triggers a Deployment rollout; plan accordingly.
3. **Grant RBAC for every CRD group used in templates** — when a new CRD is installed (Prometheus, cert-manager, Crossplane), verify Argo CD has permissions to manage the new resource types.
4. **Sync hook retry loops** — post-sync hooks that call endpoints must handle cold-start latency; a 5-retry loop with 15-second intervals handles most transient failures.
5. **Monitor ApplicationSet generator health** — the ApplicationSet controller has its own logs; monitor for generator errors, not just application sync errors.

## 11. Knowledge check

1. `argocd app sync <name> --hard-refresh` does what compared to a normal sync?
   a) It syncs without comparing the current state
   b) It forces Argo CD to re-fetch the Git repository and re-render Helm templates, discarding any cached comparison — useful when the cache is stale and Argo CD shows an incorrect OutOfSync state
   c) It applies resources with `--force` flag
   d) It syncs all applications in the project

2. An Argo CD Forbidden error on a ServiceMonitor resource is caused by:
   a) The ServiceMonitor YAML has a syntax error
   b) Argo CD's application-controller service account does not have RBAC permissions to create/update resources of type `servicemonitors.monitoring.coreos.com` — when a new CRD is installed, its resource group must be explicitly granted to the Argo CD service account
   c) The Prometheus operator is not running
   d) Argo CD does not support custom resources

3. A post-sync hook job that calls the deployed service's `/health` endpoint fails intermittently because:
   a) Post-sync hooks run before the service is deployed
   b) Cold-start latency — the new pod takes 10-15 seconds to become ready after the hook starts; without a retry loop, the first request to `/health` returns 503 (pod not ready), and the hook fails; a retry loop with 15-second intervals handles cold-start correctly
   c) Post-sync hooks have a 10-second timeout by default
   d) The `/health` endpoint is not supported in post-sync hooks

4. An ApplicationSet with a Git directory generator fails to create an Application for a new service file because:
   a) The file has too many characters
   b) Most commonly: the file path does not match the generator's directory pattern — if the ApplicationSet watches `gitops/dev/*` but the new file is at `dev/orders-api/values.yaml`, no Application is generated; the ApplicationSet controller logs show "no matching paths"
   c) ApplicationSets only support one Application per repository
   d) The file is too recently committed

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the Argo CD diagnostic runbook as a TechDocs page. Include: the 6-layer diagnostic hierarchy with commands, the 4 most common error categories with example error messages and fixes, the RBAC check command (`kubectl auth can-i`), and when to use `--force` vs `--replace` vs neither.
2. Write a CI step in a Forgejo Actions workflow that verifies Argo CD has RBAC permissions for all CRD groups used in a Helm chart. The step should: (a) render the Helm chart, (b) extract unique apiGroup values from the rendered resources, (c) check `kubectl auth can-i create <resource>.<group> --as=system:serviceaccount:argocd:argocd-application-controller` for each group. If any check fails, the CI step fails with a list of missing permissions.
3. Research Argo CD's sync waves and sync phases. How do you control the order in which resources are deployed during a sync? Give an example where sync waves are necessary (e.g., a database migration job that must run before the application deployment). Write the annotation for a pre-sync Job that runs at wave -1.

## 13. Lesson summary

Argo CD sync failures fall into five categories: Helm template errors, RBAC permission denied, resource conflicts, hook failures, and ApplicationSet generator failures. The diagnostic hierarchy — UI → argocd CLI → kubectl describe → application-controller logs → Git — covers all common failure modes. RBAC errors are the most dangerous silent failure: when a new CRD is installed, Argo CD's service account must be explicitly granted permissions for the new resource types. Post-sync hooks require retry loops for cold-start tolerance. ApplicationSet generator failures require monitoring (`Backstage entity without Argo CD Application for >30 minutes`). Never use `--replace` in production without understanding the rollout impact.

## 14. Further learning

- [Argo CD troubleshooting guide](https://argo-cd.readthedocs.io/en/stable/faq/) — official FAQ and troubleshooting
- [Argo CD RBAC configuration](https://argo-cd.readthedocs.io/en/stable/operator-manual/rbac/) — policy reference
- [Argo CD sync waves](https://argo-cd.readthedocs.io/en/stable/user-guide/sync-waves/) — ordering resource deployment
- [ApplicationSet troubleshooting](https://argo-cd.readthedocs.io/en/stable/operator-manual/applicationset/debugging/) — generator debugging guide

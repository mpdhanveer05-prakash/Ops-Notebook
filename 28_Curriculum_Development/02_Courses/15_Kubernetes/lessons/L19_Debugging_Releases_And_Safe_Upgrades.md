---
id: C15-L19
course: C15
module: C15-M5
title: Debugging releases and safe upgrades
level: advanced
type: hands-on
estimated_minutes: 105
prerequisites: [C15-L17, C15-L18]
environment: local-k8s
cost: "Free"
tools: ["kubectl 1.32+", "kind 0.27+"]
diagrams: []
labs: [C15-LAB19]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Debugging releases and safe upgrades

## 1. Lesson introduction

A `helm upgrade` returns non-zero. The release state is `pending-upgrade` and the team is blocked: every subsequent upgrade attempt fails with "another operation is in progress". A hook Job from the previous release never completed, so Helm will not proceed. Meanwhile, a junior engineer deleted the failed release's history Secrets to "clean things up", which silently removed Helm's ability to roll back. The cluster has a live production StatefulSet, the volume claim template cannot be changed, and the new chart version renamed a label selector.

This lesson is about all of that. Real upgrade failures are messy: they combine Helm's state machine, Kubernetes immutability rules, Go template rendering, and mismatched values. You need a systematic method for diagnosing what is wrong before touching anything, and a safe upgrade procedure that makes rollbacks automatic.

**The problem this lesson solves:** running `helm upgrade` and hoping, then spending hours recovering from a half-applied release change.

## 2. Prerequisites

- [C15-L17](L17_Using_Helm_4_Charts_Releases_And_Repositories.md): Helm releases, repositories and the `helm` CLI.
- [C15-L18](L18_Building_Helm_Charts.md): chart structure, templates, `values.yaml`, named templates and helpers.

**Self-check:**

1. Where does Helm store release history? (As Secrets in the release's namespace, named `sh.helm.release.v1.<release>.<vN>`.)
2. What does `helm rollback <release> <revision>` do? (Creates a new revision that re-applies the manifests from the target revision.)
3. What is `helm template` used for? (Renders chart templates to stdout without installing anything.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose failed and stuck Helm releases: `pending-upgrade`, failed hooks, render errors, and immutable-field conflicts.
2. Detect silently ignored values and configuration drift between a release and the live cluster.
3. Design an upgrade procedure that includes rendering, diffing, waiting and automatic rollback on failure.

## 4. Conceptual explanation

### 4.1 Release states

Helm tracks each release revision as a Secret. The state of the current revision determines what operations are allowed.

| State | Meaning | Next allowed operation |
|---|---|---|
| `deployed` | The last operation succeeded | upgrade, rollback, uninstall |
| `failed` | The last operation timed out or a hook failed | rollback, upgrade (Helm 4 allows forced upgrade), uninstall |
| `pending-install` | An install is in progress | None (wait or force) |
| `pending-upgrade` | An upgrade is in progress | None (wait or force) |
| `pending-rollback` | A rollback is in progress | None (wait or force) |
| `superseded` | An older revision, replaced by a newer one | (historical; no operations) |

A release gets stuck in `pending-upgrade` when: the Helm process was killed mid-upgrade, the cluster was temporarily unreachable, or a hook timed out but Helm itself crashed before it could mark the release failed. The release Secret holds the in-progress state and blocks new operations.

**Recovering a stuck release safely:**

```bash
helm history brewbase -n brewbase
# REVISION  UPDATED   STATUS          CHART           APP VERSION
# 3         ...       deployed        brewbase-1.4.0  1.4.0
# 4         ...       pending-upgrade brewbase-1.5.0  1.5.0

# Option 1: rollback to the last known good revision
helm rollback brewbase 3 -n brewbase

# Option 2: if rollback also fails (hook problems), use --force on upgrade
helm upgrade brewbase ./chart -n brewbase --force
```

Do **not** delete release Secrets directly. Helm uses them for history. If you delete the `pending-upgrade` Secret manually, Helm loses the revision and the rollback chain is broken.

### 4.2 Render errors and --debug

Template rendering errors prevent any manifests from being applied. They appear before Helm contacts the API server.

```bash
helm upgrade brewbase ./chart -n brewbase 2>&1 | head -20
# Error: template: brewbase/templates/deployment.yaml:12:14: executing "brewbase/templates/deployment.yaml"
#   at <.Values.image.repository>: nil pointer evaluating interface {}.repository
```

Add `--debug` to see the full rendered output up to the error:

```bash
helm upgrade brewbase ./chart -n brewbase --debug --dry-run 2>&1 | less
```

Common template errors:

| Error type | Example | Fix |
|---|---|---|
| Nil pointer | `.Values.db.host` where `db` key is absent | Add `default` function or check with `if .Values.db` |
| Type mismatch | `port: {{ .Values.port }}` where port is `"8080"` (string) | Use `{{ .Values.port \| int }}` or define the type correctly |
| Missing helper | `{{- include "brewbase.labels" . }}` with no `_helpers.tpl` | Ensure `_helpers.tpl` defines the named template |

### 4.3 Silently ignored values and schema validation

Helm silently ignores unknown values keys. If you pass `--set imge.tag=1.5` (a typo), Helm accepts it and the actual `image.tag` stays at its default. The release succeeds; the wrong image is deployed.

**values.schema.json** prevents this. A JSON Schema file at the chart root is validated against the merged values before rendering:

```json
{
  "$schema": "http://json-schema.org/draft-07/schema#",
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "image": {
      "type": "object",
      "required": ["repository", "tag"],
      "properties": {
        "repository": {"type": "string"},
        "tag": {"type": "string"}
      }
    }
  }
}
```

With `additionalProperties: false`, any unknown key is a schema error and the upgrade fails fast with a clear message.

**Detecting drift between the release and the live cluster:**

After a release is deployed, someone may apply `kubectl edit` or another tool directly to the resources. The release and the cluster diverge. Detect this with:

```bash
# helm-diff plugin (install once):
helm plugin install https://github.com/databus23/helm-diff

helm diff upgrade brewbase ./chart -n brewbase -f values.yaml
# Shows what WOULD change if you ran helm upgrade now
# Lines starting with - are in the cluster but not in the chart
# Lines starting with + are in the chart but not in the cluster

# kubectl diff for the last rendered release:
helm get manifest brewbase -n brewbase | kubectl diff -f -
```

### 4.4 Immutable fields

Some Kubernetes fields cannot be changed after creation:

| Resource | Immutable field | Consequence |
|---|---|---|
| Deployment, ReplicaSet, Job | `.spec.selector` | Cannot change label selectors |
| StatefulSet | `.spec.volumeClaimTemplates` | Cannot add, remove or change PVC templates |
| Pod (via controller) | Container names, resource requests/limits on some admission controllers | Varies |

When a Helm upgrade tries to apply a change to an immutable field, the API server rejects it with `422 Unprocessable Entity`. Helm marks the release `failed`.

**Strategy for selector changes:**

1. Delete the old Deployment (this removes the ReplicaSet but orphans pods temporarily if you use `--cascade=orphan`).
2. Apply the new Deployment with the new selector.
3. Or: use a new Deployment name, migrate traffic via the Service, then remove the old Deployment.

**Strategy for StatefulSet volumeClaimTemplates:**

Kubernetes does not allow this change via patch. You must delete the StatefulSet with `--cascade=orphan` (which keeps the pods and PVCs), apply the new StatefulSet, and let the controller adopt the existing pods.

### 4.5 Hook failures and hook-delete-policy

Helm hooks run Jobs (or other resources) at defined points in the lifecycle: `pre-install`, `post-install`, `pre-upgrade`, `post-upgrade`, `pre-delete`, `post-delete`, `pre-rollback`, `post-rollback`, `test`.

A hook Job that fails causes the whole operation to fail. The Job stays in the cluster so you can inspect its logs. By default, Helm does not clean up hook resources after failure. Use `helm.sh/hook-delete-policy` annotations to control cleanup:

```yaml
metadata:
  annotations:
    "helm.sh/hook": pre-upgrade
    "helm.sh/hook-delete-policy": before-hook-creation,hook-succeeded
```

`before-hook-creation` deletes the hook resource from the previous release before creating it again. Without this, a failed pre-upgrade Job from release 3 blocks the hook Job for release 4 (Kubernetes rejects creating the same Job name).

**Diagnosing a failed hook:**

```bash
helm history brewbase -n brewbase
# Shows DESCRIPTION: pre-upgrade hook "db-migrate" failed

kubectl get jobs -n brewbase
kubectl logs job/db-migrate -n brewbase
# Check exit code and log output
```

### 4.6 Safe upgrade procedure

A production-safe upgrade has four stages:

1. **Render and validate.** `helm template` or `helm upgrade --dry-run` to catch template errors and schema violations before touching the cluster.
2. **Diff.** `helm diff upgrade` to see exactly what will change. Review all changes; look for selector changes, immutable fields, and unexpected value differences.
3. **Apply with wait and atomic.** `helm upgrade --wait --atomic --timeout 5m`. `--wait` blocks until all resources are ready. `--atomic` rolls back automatically if `--wait` times out.
4. **Verify.** Run `helm test` if tests exist; check application-level health with curl or a smoke test.

```bash
# Stage 1: render
helm template brewbase ./chart -f values.yaml > /tmp/rendered.yaml
kubectl apply --dry-run=server -f /tmp/rendered.yaml

# Stage 2: diff
helm diff upgrade brewbase ./chart -n brewbase -f values.yaml

# Stage 3: apply
helm upgrade brewbase ./chart -n brewbase -f values.yaml \
  --wait --atomic --timeout 10m \
  --history-max 10

# Stage 4: verify
helm test brewbase -n brewbase
```

**--history-max** limits the number of release Secrets retained. Without it, long-lived releases accumulate hundreds of Secrets, slowing down Helm operations.

## 5. Architecture and working principles

```mermaid
flowchart TD
    A[helm upgrade command] --> B{Render templates}
    B -->|schema/template error| FAIL1[Fail fast - no cluster contact]
    B -->|success| C{Diff with live cluster}
    C --> D{Apply to cluster}
    D -->|immutable field| FAIL2[API server 422 - release marked failed]
    D -->|hook Job fails| FAIL3[Release marked failed - Job stays for inspection]
    D -->|success| E{--wait: watch resource rollout}
    E -->|timeout| ROLLBACK[--atomic: auto-rollback to previous revision]
    E -->|all ready| SUCCESS[Release marked deployed]
```

## 6. Real-world engineering examples

**Example 1 – Migration hook with idempotency:**

A database migration hook Job runs `flask db upgrade`. On the first upgrade to v2.0, it succeeds. On the second upgrade (a hotfix), Helm tries to create the same Job again. With `before-hook-creation` policy, the old Job is deleted first; the migration runs again. The migration script uses `flask db upgrade`, which is idempotent (applies only new migrations), so running it twice is safe.

**Example 2 – Selector rename caught by diff:**

A chart refactor renames `app: brewbase-web` to `app.kubernetes.io/name: brewbase-web`. `helm diff` shows the selector change on the Deployment. The engineer catches this before applying, creates a migration plan (new Deployment name, traffic cutover), and avoids the immutable-field error.

**Example 3 – Values typo caught by schema:**

A CD pipeline runs `helm upgrade --set iamge.pullPolicy=Always`. The `values.schema.json` has `additionalProperties: false`. The upgrade fails immediately with `iamge: Additional property iamge is not allowed`. The pipeline reports the error; no incorrect image policy is deployed.

## 7. Technical demonstration

**Check release state:**

```bash
helm list -n brewbase -a
# NAME       NAMESPACE  REVISION  STATUS          CHART
# brewbase   brewbase   4         pending-upgrade brewbase-1.5.0

helm history brewbase -n brewbase
# Shows all revisions and their states
```

**Recover from pending-upgrade:**

```bash
helm rollback brewbase 3 -n brewbase
# Rollback was a success! Happy Helming!

helm list -n brewbase
# STATUS: deployed
```

**Render and server-side dry-run:**

```bash
helm template brewbase ./chart -f values.yaml \
  | kubectl apply --dry-run=server -f -
# dry run output showing what would be created/updated
```

**Atomic upgrade with automatic rollback:**

```bash
helm upgrade brewbase ./chart -n brewbase -f values.yaml \
  --wait --atomic --timeout 5m
# If rollout fails within 5 minutes:
# UPGRADE FAILED: ... rolled back release to revision 3
```

**Add values schema to a chart:**

```bash
cat > ./chart/values.schema.json << 'EOF'
{
  "$schema": "http://json-schema.org/draft-07/schema#",
  "type": "object",
  "properties": {
    "replicaCount": {"type": "integer", "minimum": 1}
  },
  "additionalProperties": false
}
EOF
helm upgrade brewbase ./chart --set unknownKey=val
# Error: values don't meet the specifications of the schema(s)
```

## 8. Hands-on lab

**C15-LAB19: Break the cluster – the release that will not upgrade**

This lab presents four seeded release problems: an upgrade stuck in `pending-upgrade`, a migration hook that fails, a renamed selector label that cannot be applied, and a mistyped value that silently disables the readiness probe.

For each problem you: identify the symptom, diagnose the root cause using `helm history`, `helm diff`, pod logs and `kubectl describe`, apply the correct fix, and verify the release reaches `deployed` state.

See [labs/LAB19_Break_The_Cluster_The_Release_That_Will_Not_Upgrade/README.md](../labs/LAB19_Break_The_Cluster_The_Release_That_Will_Not_Upgrade/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Error: another operation is in progress` | Release stuck in `pending-*` state | `helm rollback` to last good revision, or `helm upgrade --force` |
| Upgrade succeeds but wrong image is deployed | Values typo silently ignored | Add `values.schema.json` with `additionalProperties: false` |
| `cannot patch "..."` immutable field | Selector or VolumeClaimTemplate changed | Use deletion + recreate strategy; never patch immutable fields |
| Hook Job blocks upgrades | Old failed Job still exists (no `before-hook-creation` policy) | Add `before-hook-creation` to hook annotations; manually delete the stuck Job once |
| `--atomic` rolls back but the rollback also fails | The rollback target has a broken resource state | Inspect `helm history`, manually fix the resource, then rollback |
| `helm diff` shows unexpected changes | Manual `kubectl edit` applied outside Helm | Re-apply using Helm; consider enabling drift detection in a GitOps tool |
| `helm test` fails but app appears healthy | Test pod misconfigured or wrong endpoint | Inspect test pod logs: `kubectl logs -n <ns> -l helm.sh/chart=<chart>` |

## 10. Best practices

1. **Always run `helm diff upgrade` before applying** in production. Never upgrade without reviewing the changeset.
2. **Use `--atomic --wait`** for all production upgrades; never rely on "it'll probably work".
3. **Add `values.schema.json` to every chart** you own. Fail fast on typos; do not discover them in production.
4. **Set `--history-max 10`** (or similar) on every `helm upgrade` to cap Secret accumulation.
5. **Never delete release Secrets directly.** Use `helm rollback` or `helm uninstall`; manual Secret deletion breaks Helm's history.
6. **Use idempotent hook Jobs.** A hook that runs twice must produce the same result. Database migrations must be idempotent.
7. **Plan immutable-field changes in advance.** If a selector must change, the change requires a blue-green cutover, not an in-place upgrade.
8. **Pin chart versions in CI/CD.** `helm upgrade --version 1.5.2` prevents silent auto-upgrades when a chart repository updates.

## 11. Knowledge check

1. A release is in `pending-upgrade` state. What is the safest first action? (Run `helm rollback` to the last `deployed` revision. Only use `--force` if rollback itself fails.)

2. You run `helm upgrade --set database.hots=localhost`. The upgrade succeeds. The application cannot connect to the database. What happened? (The key `database.hots` is a typo; Helm silently ignored it. `database.host` retained its previous value. Use `values.schema.json` to prevent this.)

3. A pre-upgrade hook Job exits with code 1. What is the release state? (`failed`. The Job stays in the cluster for inspection; Helm does not automatically clean it up unless a `hook-delete-policy` annotation is set.)

4. A StatefulSet's `volumeClaimTemplates` must be changed. What is the correct procedure? (Delete the StatefulSet with `--cascade=orphan` to preserve pods and PVCs, then apply the new StatefulSet definition.)

5. What does `helm upgrade --atomic` do when the rollout times out? (It automatically rolls back to the previous revision and marks the new revision as `failed`.)

6. You run `helm diff upgrade` and see a Deployment selector change. Why is this significant? (Kubernetes does not allow in-place changes to Deployment selectors. The upgrade will fail with a 422 error. A migration plan is required.)

7. How do you view the actual manifests Helm last applied to the cluster? (`helm get manifest <release> -n <namespace>`)

## 12. Practical assignment

Take the Brewbase Helm chart from L18. Introduce three intentional problems:

1. Add an unknown key to `values.yaml` and attempt an upgrade (before adding a schema).
2. Create a `values.schema.json` that marks the unknown key as invalid; verify the upgrade now fails fast.
3. Stage a pre-upgrade hook Job that exits with code 1; run the upgrade; inspect the Job logs; fix the hook; run the upgrade again.

Document each failure with the exact error message and the fix applied. Record the `helm history` output before and after each fix.

## 13. Lesson summary

Helm release failures fall into four categories: stuck state machines (`pending-*`), render errors (template nil pointers, type errors), API rejections (immutable fields, missing CRDs), and hook failures (Jobs that exit non-zero). `helm history` and `helm diff` are the primary diagnostic tools. Silent value typos are caught by `values.schema.json`. A safe upgrade procedure always includes a dry-run diff, `--wait --atomic`, and a post-upgrade verification step. Never delete release Secrets manually; always use Helm's own rollback command.

## 14. Further learning

- Helm documentation: [Hooks](https://helm.sh/docs/topics/charts_hooks/) and [Chart Tests](https://helm.sh/docs/topics/chart_tests/)
- [helm-diff plugin](https://github.com/databus23/helm-diff)
- [JSON Schema for Helm values](https://helm.sh/docs/topics/charts/#schema-files)
- Next in module: continue with C15-M6 (Security); or revisit [C15-L18](L18_Building_Helm_Charts.md) for advanced template patterns.

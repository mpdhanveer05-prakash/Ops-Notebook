---
id: C23-L11
title: "Troubleshooting: the template that worked last month"
course: C23
module: C23-M3
lesson_number: 11
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Golden path templates break — after Backstage upgrades, Git token expiry, policy changes, or GitOps path drift. This lesson teaches how to diagnose template failures caused by platform changes and how to fix services that were created with a broken template.

## 2. Prerequisites

- C23-L10: Golden path to production with GitOps and observability defaults

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose template failures caused by platform upgrades, token scopes, policy changes, and GitOps path drift
2. Fix the template and the services it already created
3. Add automated template tests to the platform's CI

## 4. Conceptual explanation

### Common template failure patterns

**1. Action renamed after a Backstage upgrade**
```
Symptom: Template step fails with "Action 'publish:gitea' not found"
Cause: The action was renamed or moved to a new package in a Backstage upgrade
Log: "Template error: No scaffolder action found with id 'publish:gitea'"
Fix:
  - Check the new action name in the Backstage changelog
  - Update the template YAML: 'publish:gitea' → 'publish:forgejo' (or the new name)
  - Test with dry-run before publishing
```

**2. Git host token scope expiry**
```
Symptom: Publish step fails with 403 Forbidden
Cause: The Forgejo token used by the scaffolder expired or had its repo:write scope revoked
Log: "Failed to publish: Request failed with status code 403: Forbidden"
Fix:
  - Create a new Forgejo token with repo:write scope
  - Update the FORGEJO_TOKEN in the Backstage Kubernetes Secret
  - Restart Backstage
```

**3. Generated chart violating a new policy**
```
Symptom: New services deploy but pod never starts; kubectl get pod shows Pending
Cause: A new Kyverno policy was added after the template was written; the generated chart does not comply
Log (kubectl describe pod): "denied by kyverno: ... require-non-root-container: ... runAsNonRoot must be set to true"
Fix:
  - Update the skeleton's values.yaml to pass the new policy
  - Test with: kubectl apply --dry-run=server -f rendered-chart.yaml
  - Run the template regression test against the updated policy
  - Fix already-generated services (see section below)
```

**4. ApplicationSet path conventions**
```
Symptom: New service not picked up by Argo CD; application never created
Cause: Template creates the GitOps file at the wrong path (e.g., gitops/services/ instead of gitops/dev/)
Log (Argo CD): No new Application created for the new service
Fix:
  - Check the ApplicationSet's directory generator path pattern
  - Update the template step to write the file to the correct path
  - Manually create the GitOps file for already-created services
```

### Fixing services created with a broken template

When the template was broken for N days, N services may have been created with the broken template. The fix must be applied to all of them.

**Scale fix approach:**
1. Query the Backstage catalog for services created after the breakage started: `GET /api/catalog/entities?filter=kind=Component,spec.lifecycle=experimental`
2. For each service, open an automated PR that applies the fix
3. Use a script that creates PRs via the Forgejo API

```python
# fix_broken_services.py
import requests

FORGEJO_URL = "http://localhost:3001"
FORGEJO_TOKEN = "your-token"
HEADERS = {"Authorization": f"token {FORGEJO_TOKEN}"}

def create_fix_pr(repo_name, fix_content):
    # Get current file
    resp = requests.get(
        f"{FORGEJO_URL}/api/v1/repos/brewbase/{repo_name}/contents/helm/brewbase-service/values.yaml",
        headers=HEADERS
    )
    file_sha = resp.json()["sha"]

    # Create fix branch
    requests.post(
        f"{FORGEJO_URL}/api/v1/repos/brewbase/{repo_name}/git/refs",
        headers=HEADERS,
        json={"ref": "refs/heads/fix/security-context", "sha": resp.json()["commit"]["sha"]}
    )

    # Update file
    import base64
    requests.put(
        f"{FORGEJO_URL}/api/v1/repos/brewbase/{repo_name}/contents/helm/brewbase-service/values.yaml",
        headers=HEADERS,
        json={
            "message": "fix: add non-root security context (platform fix)",
            "content": base64.b64encode(fix_content.encode()).decode(),
            "sha": file_sha,
            "branch": "fix/security-context"
        }
    )

    # Open PR
    requests.post(
        f"{FORGEJO_URL}/api/v1/repos/brewbase/{repo_name}/pulls",
        headers=HEADERS,
        json={
            "title": "[Platform Fix] Add non-root security context",
            "body": "This PR applies a security context fix from the platform team. Required to pass Kyverno policy.",
            "head": "fix/security-context",
            "base": "main"
        }
    )
    print(f"PR opened for {repo_name}")

# Services created with the broken template (from catalog query)
AFFECTED_SERVICES = ["loyalty-api", "analytics-service", "coupon-api"]
FIX_VALUES = """
securityContext:
  runAsNonRoot: true
  runAsUser: 1000
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities:
    drop: [ALL]
"""

for service in AFFECTED_SERVICES:
    create_fix_pr(service, FIX_VALUES)
```

### Template regression tests in CI

```yaml
# .forgejo/workflows/template-regression-test.yaml
name: Template regression test
on:
  push:
    paths:
      - 'templates/**'
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Render template skeleton
        run: |
          # Substitute test values into the skeleton
          export SERVICE_NAME=test-service
          export OWNER=orders-team
          envsubst < templates/brewbase-nodejs-service/skeleton/helm/brewbase-service/values.yaml \
            > /tmp/rendered-values.yaml

      - name: Helm lint
        run: |
          helm lint templates/brewbase-nodejs-service/skeleton/helm/brewbase-service/ \
            --values /tmp/rendered-values.yaml

      - name: Kyverno dry-run
        run: |
          helm template test-release templates/brewbase-nodejs-service/skeleton/helm/brewbase-service/ \
            --values /tmp/rendered-values.yaml > /tmp/rendered-manifest.yaml
          kubectl apply --dry-run=server -f /tmp/rendered-manifest.yaml
          # Kyverno webhook evaluates policies in dry-run mode

      - name: Dockerfile lint
        run: hadolint templates/brewbase-nodejs-service/skeleton/Dockerfile
```

## 5. Architecture and working principles

```mermaid
graph TD
    BREAK["Template failure\n(upgrade / token / policy / path)"]
    DIAGNOSE["Diagnose\n(scaffolder logs, action ID, error message)"]
    FIX_TEMPLATE["Fix template\n(update action, token, skeleton, path)"]
    FIX_SERVICES["Fix existing services\n(automated PRs via Forgejo API)"]
    ADD_TEST["Add regression test\n(Helm lint + Kyverno dry-run in CI)"]
    PUBLISH["Publish fixed template\n(dry-run first)"]

    BREAK --> DIAGNOSE --> FIX_TEMPLATE --> PUBLISH
    FIX_TEMPLATE --> FIX_SERVICES
    PUBLISH --> ADD_TEST

    style BREAK fill:#c62828,color:#fff
    style ADD_TEST fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The Backstage upgrade that broke all templates:** A platform team upgraded Backstage by 3 minor versions. The `publish:gitea` action had been renamed to `publish:forgejo` in the new version. All 4 templates broke simultaneously. Because there were no regression tests, the break was discovered by a developer trying to create a service 2 days after the upgrade. Post-incident: template regression tests added to CI; Backstage upgrade procedure updated to include running all templates in a dry-run before promoting the upgrade.

**The Kyverno policy that broke 3 services:** A security team added a new Kyverno policy (`require-read-only-root-filesystem`) on a Monday. By Thursday, 3 teams had run the golden path template and their services were stuck in Pending. The template had generated charts without `readOnlyRootFilesystem: true`. Post-incident: (1) template skeleton updated; (2) automated PRs opened for the 3 affected services; (3) Kyverno dry-run added to the template regression test.

**The GitOps path drift:** A platform team changed the Argo CD ApplicationSet to monitor `gitops/services/dev/` instead of `gitops/dev/`. The template still wrote files to `gitops/dev/`. For 2 weeks, new services were created in Git but never deployed by Argo CD. The teams assumed Argo CD was slow. Post-incident: an alert added — if a Backstage catalog entity has `lifecycle: experimental` for >30 minutes without a corresponding Argo CD Application, alert the platform team.

## 7. Technical demonstration

```bash
# Diagnose template failure from Backstage logs
kubectl logs -n backstage deployment/backstage --tail=200 | \
  grep -i 'scaffolder\|template\|action\|error' | tail -50

# Check scaffolder action registry
# In the Backstage portal: Settings > Scaffolder > Available actions
# Or via API:
curl http://localhost:7007/api/scaffolder/v2/actions | \
  python3 -c "import json,sys; [print(a['id']) for a in json.load(sys.stdin)['actions']]"

# Check if a specific action exists
curl http://localhost:7007/api/scaffolder/v2/actions | \
  python3 -c "
import json, sys
actions = json.load(sys.stdin)['actions']
ids = [a['id'] for a in actions]
print('publish:gitea' in ids)   # check old name
print('publish:forgejo' in ids)  # check new name
"

# Test Helm chart against Kyverno policies (kind cluster)
helm template test-release ./skeleton/helm/brewbase-service/ \
  --set image.tag=test > /tmp/test-manifest.yaml
kubectl apply --dry-run=server -f /tmp/test-manifest.yaml
# If Kyverno is running, it evaluates policies in dry-run mode
```

## 8. Hands-on lab

**Lab C23-LAB11: New services fail to appear** (starts from a broken environment)

After a simulated platform upgrade, the template fails at publish, generated charts are rejected by a new policy, and Argo CD never picks up the new service.

**Success criteria:**
- Template runs without errors after fix
- Generated chart passes Kyverno policies in dry-run
- Argo CD picks up and syncs the new service
- Automated PRs opened for 3 services created with the broken template
- Template regression test pipeline added to the platform repository
- Incident note written with root cause, fix, and prevention action for each of the 3 faults

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| No template regression test | Breaking changes in Backstage upgrades or policy changes discovered by developers, not platform CI | Add Helm lint + Kyverno dry-run to CI for all template changes |
| Fix applied to template but not existing services | 10 services created with the broken template remain broken | Use the Backstage catalog to identify affected services; automate fix PRs |
| GitOps path change without template update | New services created but never deployed | Test the full end-to-end golden path (T0→T5) after any platform configuration change |

## 10. Best practices

1. **Test templates after every Backstage upgrade** — run a dry-run of all templates before promoting a Backstage version to production.
2. **Add Kyverno dry-run to template regression CI** — catch policy violations in the skeleton before they reach developers.
3. **Use the catalog to find affected services** — when the template was broken for N days, query the catalog by `createdAt` to find all affected services.
4. **Automate fix PRs** — a manual fix for 10 services takes hours; a script takes minutes.
5. **Write an incident note for every template breakage** — template failures affect all teams; they deserve a blameless postmortem (C22-L11).

## 11. Knowledge check

1. When a Backstage scaffolder action is renamed in a minor version bump, the template fails with:
   a) A Kubernetes admission error
   b) "No scaffolder action found with id 'old-action-name'" — the template YAML references the old action ID which no longer exists; fix by updating the template YAML to the new action name
   c) A Helm chart validation error
   d) A PostgreSQL connection error

2. The correct approach for fixing services that were created with a broken template is:
   a) Ask each team to manually fix their services
   b) Query the Backstage catalog to identify affected services (by creation date and lifecycle), then run a script that opens automated fix PRs via the Forgejo API for all of them
   c) Delete the affected services and ask teams to re-run the template
   d) Create a new template version and ask teams to migrate

3. `kubectl apply --dry-run=server` is valuable in a template regression test because:
   a) It validates the Kubernetes YAML syntax only
   b) It sends the manifest to the actual API server, which runs all admission webhooks (including Kyverno policies) without creating resources — catching policy violations before they block real deployments
   c) It deploys the service to a test namespace automatically
   d) It checks if the container image exists in the registry

4. An alert that fires when a Backstage catalog entity has `lifecycle: experimental` for >30 minutes without an Argo CD Application catches:
   a) Services that need TechDocs
   b) GitOps path drift — when the template creates a service in Git but Argo CD never picks it up (wrong file path, misconfigured ApplicationSet), the service is permanently stuck in a limbo state
   c) Services with no Prometheus metrics
   d) Template runs that fail before catalog registration

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the complete template regression test CI workflow for the Brewbase platform. It should run on every PR that modifies the `templates/` directory and check: (a) skeleton Nunjucks rendering with test values, (b) Helm lint, (c) Kyverno dry-run against the cluster (or a kind cluster in CI), (d) Dockerfile lint with hadolint. Write the Forgejo Actions YAML.
2. Design the Backstage upgrade procedure for the Brewbase platform. What steps must happen before, during, and after each Backstage minor version bump? Include: checking plugin compatibility, running template dry-runs, testing the full golden path end-to-end, and rolling back if tests fail.
3. Research how the Backstage scaffolder handles concurrency (multiple developers running templates simultaneously). What are the limits? Can two developers create services with the same name at the same time? What happens if a template step fails midway — is the partially-created repository cleaned up? How should the platform team handle "orphaned" repositories created by failed template runs?

## 13. Lesson summary

Golden path templates break in predictable ways: Backstage upgrade renames an action, a Git token expires, a new Kyverno policy invalidates the skeleton, or the Argo CD ApplicationSet path changes. The diagnostic hierarchy — scaffolder logs, action registry, Helm lint, Kyverno dry-run, GitOps path — covers all common failure modes. After fixing the template, fix the services it already created by querying the catalog and automating fix PRs. Prevention: template regression tests in CI (Helm lint + Kyverno dry-run), Backstage upgrade procedure with template dry-runs, and an alert on T0→T5 time exceeding the target.

## 14. Further learning

- [Backstage upgrade helper](https://backstage.github.io/upgrade-helper/) — version-to-version diff tool
- [Backstage scaffolder actions reference](https://backstage.io/docs/features/software-templates/builtin-actions) — built-in actions
- [Kyverno CLI dry-run](https://kyverno.io/docs/kyverno-cli/) — `kyverno apply` for offline policy evaluation

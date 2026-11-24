---
id: C23-L07
title: "Troubleshooting: the portal that shows nothing"
course: C23
module: C23-M2
lesson_number: 7
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

A Backstage portal that shows an empty catalog, blank TechDocs, or missing Kubernetes data is a tool that teams stop using. This lesson teaches how to diagnose and fix the most common failures: catalog ingestion errors, plugin authorisation failures, and docs build breakages — before they erode trust in the platform.

## 2. Prerequisites

- C23-L06: TechDocs, Kubernetes visibility and portal plugins

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose catalog ingestion, plugin authorisation, and docs build failures from Backstage logs and entity status
2. Restore the portal without losing catalog data
3. Add checks that catch descriptor and configuration errors before they reach the portal

## 4. Conceptual explanation

### Diagnostic hierarchy for portal failures

When the portal shows nothing, follow this sequence:

1. **Backend health**: Is the Backstage backend running? (`kubectl get pods -n backstage`)
2. **Catalog processor logs**: Did the discovery succeed? (`kubectl logs -n backstage deployment/backstage | grep -i 'catalog\|error\|warn'`)
3. **Entity status**: For a specific entity, what does the catalog processor report?
4. **Plugin-specific**: Is the Kubernetes/Argo CD/TechDocs plugin throwing errors?

### Catalog ingestion failures

**Problem: discovery location returns 404**
```
Symptom: Catalog shows 0 entities despite config
Log: "Failed to read location 'https://localhost:3001/brewbase/orders-api/raw/branch/main/catalog-info.yaml': Not Found (404)"
Cause: Repository was renamed; Git branch name changed; Forgejo organisation renamed
Fix: Update the catalog provider `repository` filter or the entity's `backstage.io/source-location` annotation
```

**Problem: wrong entity kind reference**
```
Symptom: Entity shown as orphaned; relation not resolved
Log: "Entity not found: group:orders-team (referenced in Component:orders-api)"
Cause: The Group entity 'orders-team' was not registered in the catalog
Fix: Register the Group entity in the catalog (org data provider or manual YAML)
```

**Problem: catalog refresh loop**
```
Symptom: Entity keeps flipping between Present and Not Present
Log: "Failed to process entity: ... Retrying"
Cause: The catalog-info.yaml has a syntax error; or the referenced file (OpenAPI spec) is unreachable
Fix: Validate catalog-info.yaml with `backstage-cli catalog validate`; check the referenced URL is reachable
```

### Kubernetes plugin failures

**Token expiry:**
```
Symptom: Kubernetes tab shows "Error: Unauthorized"
Log: "401 Unauthorized: token has expired"
Fix: Rotate the ServiceAccount token; update the Kubernetes Secret; restart Backstage
kubectl create token backstage -n backstage --duration=8760h
kubectl patch secret backstage-k8s-token --type=merge \
  -p '{"data":{"token":"'$(kubectl create token backstage -n backstage --duration=8760h | base64 -w0)'"}}'
kubectl rollout restart deployment/backstage -n backstage
```

**Missing RBAC:**
```
Symptom: Kubernetes tab shows pods for some namespaces, not others
Log: "403 Forbidden: pods is forbidden: User 'system:serviceaccount:backstage:backstage' cannot list resource 'pods' in namespace 'brewbase-production'"
Fix: Add the missing namespace to the ClusterRoleBinding (or use ClusterRole + ClusterRoleBinding for all namespaces)
```

### TechDocs build failures

**Missing MkDocs plugin:**
```
Symptom: TechDocs tab shows "No docs found" for a service
Log: "ERROR - Config file 'mkdocs.yml' does not exist. Did you set the wrong path?"
OR: "Module 'techdocs_core' is not installed"
Fix: (1) Ensure mkdocs.yml is at the repo root; (2) Add 'techdocs-core' to plugins in mkdocs.yml
```

**Environment variable substitution:**
```
Symptom: Backstage starts but cannot connect to PostgreSQL; logs show literal "${POSTGRES_HOST}"
Cause: The environment variable is not set; app-config.yaml shows the template, not the value
Fix: Verify the Kubernetes Secret or environment variable is mounted correctly; check with
kubectl exec -n backstage <pod> -- env | grep POSTGRES
```

### Descriptor validation in CI

Add a CI step that validates all `catalog-info.yaml` files before they are merged:

```yaml
# .forgejo/workflows/validate-catalog.yaml
name: Validate catalog descriptors
on: [push, pull_request]
jobs:
  validate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Backstage CLI
        run: npm install -g @backstage/cli
      - name: Validate catalog descriptors
        run: |
          find . -name 'catalog-info.yaml' -exec \
            backstage-cli catalog validate --file {} \;
```

## 5. Architecture and working principles

```mermaid
graph TD
    SYMPTOM["Symptom: portal shows nothing"]
    BACKEND["Check: backend healthy?\nkubectl get pods -n backstage"]
    CATLOG["Check: catalog logs\nprocessing errors?"]
    ENTITY["Check: entity status\norphaned references?"]
    PLUGIN["Check: plugin-specific\ntoken expired? RBAC missing?"]
    DOCS["Check: TechDocs build\nmkdocs.yml valid?"]
    FIX["Apply fix\nvalidate in CI"]

    SYMPTOM --> BACKEND --> CATLOG --> ENTITY --> PLUGIN & DOCS --> FIX

    style SYMPTOM fill:#c62828,color:#fff
    style FIX fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The renamed organisation:** A platform team renamed their Forgejo organisation from `brewbase-dev` to `brewbase`. The catalog discovery was configured to crawl `brewbase-dev`. All 32 entities disappeared from the catalog on the next refresh cycle. Teams could not find their services. Post-incident: (1) catalog provider updated; (2) catalog CI validation added; (3) a Backstage alert configured to notify the platform team when entity count drops >20% in one refresh cycle.

**The token expiry incident:** A GCC's Backstage Kubernetes plugin stopped working mid-week when the ServiceAccount token expired. Because there was no alert on the token expiry, it was discovered by a developer who could not see pod status during an incident. Post-incident: a PrometheusRule alerts when `time() > token_expiry_time - 86400` (1 day before expiry).

**The TechDocs build that broke on upgrade:** After a Backstage minor version bump, TechDocs stopped building for 15 services. The `techdocs-core` MkDocs plugin had a new required configuration. The fix required updating all 15 `mkdocs.yml` files. The correct prevention: a TechDocs CI job in every service repository that builds docs on every PR; a breaking change would have failed immediately.

## 7. Technical demonstration

```bash
# Diagnostic runbook for "portal shows nothing"

# Step 1: Check backend health
kubectl get pods -n backstage
kubectl logs -n backstage deployment/backstage --tail=100

# Step 2: Check catalog refresh logs
kubectl logs -n backstage deployment/backstage --tail=500 | \
  grep -E 'catalog|ERROR|WARN' | tail -50

# Step 3: Check entity status via Backstage API
# (requires the Backstage backend to be reachable)
curl -s http://localhost:7007/api/catalog/entities?filter=kind=Component | \
  python3 -c "
import json, sys
entities = json.load(sys.stdin)
for e in entities:
  status = e.get('metadata', {}).get('annotations', {}).get('backstage.io/managed-by-location', 'unknown')
  owner = e.get('spec', {}).get('owner', 'NO OWNER')
  print(f'{e[\"metadata\"][\"name\"]}: owner={owner}, location={status}')
"

# Step 4: Validate catalog-info.yaml files locally
npx @backstage/cli catalog validate --file ./catalog-info.yaml

# Step 5: Check Kubernetes plugin token
kubectl exec -n backstage deployment/backstage -- \
  wget -qO- https://kind-control-plane:6443/api/v1/namespaces/brewbase-production/pods \
  --header "Authorization: Bearer $(cat /var/run/secrets/k8s-token/token)" \
  2>&1 | python3 -c "import json, sys; d=json.load(sys.stdin); print(d.get('status', 'ok'))"
```

## 8. Hands-on lab

**Lab C23-LAB07: Empty catalog, blank docs, no pods** (starts from a broken environment)

A setup script breaks the portal: discovery points at a renamed organisation, two descriptors use invalid references, the Kubernetes plugin token lacks permissions, and TechDocs builds fail.

**Success criteria:**
- All 4 Brewbase service entities visible in the catalog
- TechDocs renders for orders-api
- Kubernetes tab shows pod status for orders-api
- Catalog CI validation job added to the orders-api Forgejo workflow
- Incident note written: root cause, fix, and prevention action for each of the 4 faults

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| No alert on catalog entity count drop | All entities disappear silently (renamed org, broken discovery) | Monitor entity count in the Backstage API; alert if it drops >20% in one cycle |
| TechDocs not built in CI | Breaking TechDocs builds discovered by users | Add a `mkdocs build` step in every service's CI pipeline |
| Kubernetes plugin token not in monitoring | Token expires silently; plugin fails during an incident | Add a PrometheusRule or cron job that alerts before token expiry |

## 10. Best practices

1. **Validate catalog-info.yaml in CI** — catch descriptor errors before they reach the portal; a failed CI step is better than a silent catalog failure.
2. **Build TechDocs in CI** — verify docs build on every PR; a docs build failure should fail the PR.
3. **Monitor entity count** — alert on a sudden drop in catalog entities; this is the first signal of a discovery configuration failure.
4. **Document the token rotation procedure** — the Kubernetes plugin token must be rotated; write the runbook and schedule it before it expires for the first time.
5. **Test the portal with a non-admin user** — many failures are only visible to users without platform team permissions; create a test user and validate all portal features before demos.

## 11. Knowledge check

1. When the Backstage catalog shows 0 entities after a Forgejo organisation rename, the root cause is:
   a) The PostgreSQL database was wiped
   b) The catalog discovery configuration still references the old organisation name, so the provider returns 0 results and all entities are removed at the next refresh
   c) Backstage does not support Forgejo after a rename
   d) The catalog requires a manual restart after any Git server configuration change

2. The catalog processor log message "Entity not found: group:orders-team (referenced in Component:orders-api)" means:
   a) The orders-api component does not have an owner
   b) The Component entity references a Group entity (`orders-team`) that has not been registered in the catalog — either the Group YAML is missing or the org provider is not configured
   c) The orders-team has been disbanded
   d) The catalog-info.yaml for orders-api has a syntax error

3. The correct prevention for silent TechDocs build failures is:
   a) Check the portal daily to see if docs are rendering
   b) Add a `mkdocs build` step to every service's CI pipeline that fails the build if TechDocs cannot compile — catching failures at PR time, before they affect the portal
   c) Run TechDocs builds manually every week
   d) Store TechDocs in a separate repository from the service code

4. `backstage-cli catalog validate` is useful for:
   a) Checking if the Backstage portal is running correctly
   b) Validating `catalog-info.yaml` descriptor syntax and entity references before they are pushed to Git — catching errors that would cause catalog ingestion failures
   c) Validating the Backstage app-config.yaml
   d) Testing the Kubernetes plugin connectivity

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Backstage health monitoring script that runs every 5 minutes and alerts if: (a) catalog entity count drops >20% in one cycle, (b) any entity with `lifecycle: production` is orphaned (no owner), (c) any Kubernetes plugin shows "Unauthorized." Use the Backstage REST API (`/api/catalog/entities`) and POST to a Slack webhook.
2. Design the CI/CD validation pipeline for the Brewbase platform. What checks should run on every PR that modifies a service repository? Include: catalog descriptor validation, TechDocs build check, Helm chart linting, and Kyverno policy dry-run. Write the Forgejo Actions workflow YAML.
3. Research the Backstage plugin maintenance lifecycle. How does the Backstage core team decide to maintain a plugin (move it to `@backstage/` scope) versus leaving it as community-maintained? What is the process for a community plugin to become an official Backstage plugin? What should a GCC platform team do with a critical community plugin that has not been updated in 12 months?

## 13. Lesson summary

Portal failures are organisational failures: when developers cannot trust the portal, they stop using it. The diagnostic hierarchy — backend health, catalog logs, entity status, plugin-specific — applies to any Backstage failure. Catalog ingestion failures most commonly come from renamed repositories or organisations, invalid entity references, and unreachable URLs. Kubernetes plugin failures are almost always token expiry or missing RBAC. TechDocs failures come from missing `techdocs-core` or broken environment variable substitution. Prevention: validate `catalog-info.yaml` in CI, build TechDocs in CI, alert on entity count drops, rotate the Kubernetes token before it expires.

## 14. Further learning

- [Backstage troubleshooting guide](https://backstage.io/docs/tutorials/quickstart-app-auth) — official debugging reference
- [Backstage catalog API](https://backstage.io/docs/features/software-catalog/software-catalog-api) — REST API for monitoring
- [TechDocs local preview](https://backstage.io/docs/features/techdocs/cli) — `npx @techdocs/cli serve`

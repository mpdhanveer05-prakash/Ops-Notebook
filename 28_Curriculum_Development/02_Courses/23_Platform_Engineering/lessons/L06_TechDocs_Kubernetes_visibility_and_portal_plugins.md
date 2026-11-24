---
id: C23-L06
title: "TechDocs, Kubernetes visibility and portal plugins"
course: C23
module: C23-M2
lesson_number: 6
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A portal that only shows what exists is a catalog. A portal that shows docs, live workload status, and deployment state becomes the central tool teams use every day. This lesson adds three capabilities to the Brewbase portal: TechDocs (docs-as-code), the Kubernetes plugin (live pod status), and the Argo CD plugin (sync state).

## 2. Prerequisites

- C23-L05: The software catalog and ownership model
- C15-L20: Kubernetes core concepts

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Publish docs-as-code for Brewbase with TechDocs, including runbooks and ADRs
2. Configure the Kubernetes plugin to show Brewbase workloads from kind
3. Install and configure a CI and an Argo CD plugin and evaluate plugin maintenance risk
4. Decide which information belongs in the portal versus its source tool

## 4. Conceptual explanation

### TechDocs: docs-as-code

TechDocs renders MkDocs-based documentation from a Git repository and serves it in the Backstage portal. Teams write docs in Markdown, commit alongside code, and the portal shows the rendered output.

**Setup:**
1. Add `mkdocs.yml` and `docs/` directory to the service repository
2. Add `backstage.io/techdocs-ref` annotation to `catalog-info.yaml`
3. Configure TechDocs to build and store docs (local for dev, S3/GCS for production)

```yaml
# In catalog-info.yaml
metadata:
  annotations:
    backstage.io/techdocs-ref: dir:.  # build from the repo root
```

```yaml
# mkdocs.yml in the service repository
site_name: Brewbase Orders API
docs_dir: docs/
nav:
  - Home: index.md
  - Architecture: architecture.md
  - Runbooks:
    - Database failover: runbooks/db-failover.md
    - Re-queue stuck orders: runbooks/requeue.md
  - ADRs:
    - ADR-001 Use PostgreSQL: adrs/001-postgresql.md
```

**Two build strategies:**
- **Local build**: The Backstage backend builds docs at catalog refresh time (simple, requires MkDocs CLI in the backend image)
- **External build** (recommended for production): CI builds and pushes docs to an object store; Backstage reads from the store

For the kind lab: local build.

### Kubernetes plugin

The Kubernetes plugin shows live pod, deployment, and rollout status for a Brewbase service directly in its portal page — without opening kubectl or the Kubernetes dashboard.

**Configuration:**
```yaml
# app-config.yaml
kubernetes:
  serviceLocatorMethod:
    type: 'multiTenant'
  clusterLocatorMethods:
    - type: 'config'
      clusters:
        - url: https://kind-control-plane:6443
          name: kind-brewbase
          authProvider: 'serviceAccount'
          skipTLSVerify: true
          skipMetricsLookup: true
          serviceAccountToken: ${KIND_SA_TOKEN}
```

**ServiceAccount for the Kubernetes plugin (least-privilege):**
```yaml
# backstage-k8s-reader.yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: backstage-k8s-reader
rules:
  - apiGroups: [""]
    resources: [pods, services, configmaps, limitranges, resourcequotas]
    verbs: [get, list, watch]
  - apiGroups: [apps]
    resources: [deployments, replicasets, statefulsets, daemonsets]
    verbs: [get, list, watch]
  - apiGroups: [autoscaling]
    resources: [horizontalpodautoscalers]
    verbs: [get, list, watch]
  - apiGroups: [batch]
    resources: [jobs, cronjobs]
    verbs: [get, list, watch]
  - apiGroups: [argoproj.io]
    resources: [rollouts]
    verbs: [get, list, watch]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: backstage-k8s-reader
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: backstage-k8s-reader
subjects:
  - kind: ServiceAccount
    name: backstage
    namespace: backstage
```

**ServiceAccount token (Kubernetes 1.24+):** Generate a time-limited token with `kubectl create token backstage -n backstage --duration=8760h`. Store in a Kubernetes Secret and mount into the Backstage deployment. Rotate annually (C23-L07 covers this failure mode).

### Argo CD plugin

The Argo CD plugin shows the sync state of an Argo CD application in the service's portal page. It is a community-maintained plugin.

```yaml
# app-config.yaml
argocd:
  baseUrl: http://argocd-server.argocd.svc:443
  token: ${ARGOCD_TOKEN}
  appLocatorMethods:
    - type: 'config'
      instances:
        - name: argocd
          url: http://argocd-server.argocd.svc:443
          token: ${ARGOCD_TOKEN}
```

```yaml
# catalog-info.yaml annotation
annotations:
  argocd/app-name: brewbase-orders-api
```

### Plugin selection criteria

Community plugins vary in maintenance quality. Before installing any community plugin:

| Criterion | Check |
|---|---|
| **Maintenance** | Last release < 6 months ago; PRs responded to |
| **Permissions** | Does it require cluster-admin? (red flag) |
| **Compatibility** | Does it declare a compatible Backstage version range? |
| **Code quality** | Does it use the new backend system? |

### Portal as a single pane vs. link hub

A common mistake: adding a link to every tool (Jira, PagerDuty, Grafana, Jenkins) instead of integrating the data. A portal full of links is a glorified bookmark manager.

**Rule of thumb:**
- **Show data in the portal** if: the data is contextual (specific to this service), the user needs it immediately in an incident or during development, and the source tool has a stable API
- **Link to the source tool** if: the data requires the full tool context (Grafana for ad-hoc metric queries; Jira for ticket management); users need to act in the tool, not just read

## 5. Architecture and working principles

```mermaid
graph TD
    REPO["Service Git repo\n(docs/ + mkdocs.yml)"]
    TECHDOCS["TechDocs builder\n(MkDocs → HTML)"]
    PORTAL["Backstage portal\n(TechDocs rendered)"]
    KIND["kind cluster\n(live pods)"]
    K8SPLUGIN["Kubernetes plugin\n(ClusterRoleBinding)"]
    ARGOCD["Argo CD\n(sync state)"]
    ARGOPLUGIN["Argo CD plugin\n(community)"]

    REPO --> TECHDOCS --> PORTAL
    KIND --> K8SPLUGIN --> PORTAL
    ARGOCD --> ARGOPLUGIN --> PORTAL

    style PORTAL fill:#1565c0,color:#fff
    style K8SPLUGIN fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The runbook that reduced MTTR:** A Brewbase team added their stuck-orders runbook to TechDocs. During the next incident, the IC opened the service page in the portal and clicked directly to the runbook. MTTR: 8 minutes (previous average: 22 minutes). The docs were in the repo for months; the portal surfaced them at the right moment.

**The Kubernetes plugin token that expired:** A GCC team configured the Kubernetes plugin with a 365-day token. On day 366, all Kubernetes plugin pages showed "Unauthorized." The outage lasted 2 hours while the team rotated the token and redeployed. Fix: automate token rotation (Kubernetes Secret with an expiry annotation that triggers a renewal job).

**The community plugin that stopped working:** A team installed a community CI plugin. After a Backstage minor version bump, the plugin stopped compiling. The plugin had not been updated in 8 months. The fix: fork the plugin or remove it. They removed it and replaced it with a link to their CI tool. Lesson: community plugins have a maintenance risk proportional to their age and inactivity.

## 7. Technical demonstration

```bash
# Step 1: Add TechDocs to orders-api

mkdir -p orders-api/docs
cat > orders-api/docs/index.md <<EOF
# Brewbase Orders API

The Orders API manages the creation and processing of coffee orders.

## Architecture
...

## Runbooks
- [Stuck orders runbook](runbooks/requeue.md)
EOF

cat > orders-api/mkdocs.yml <<EOF
site_name: Brewbase Orders API
docs_dir: docs/
plugins:
  - techdocs-core
nav:
  - Home: index.md
EOF

# Update catalog-info.yaml annotation
# Add: backstage.io/techdocs-ref: dir:.

# Step 2: Configure Kubernetes plugin ServiceAccount
kubectl apply -f backstage-k8s-reader.yaml

# Generate token (valid for 1 year)
KIND_SA_TOKEN=$(kubectl create token backstage -n backstage --duration=8760h)
kubectl create secret generic backstage-k8s-token \
  --from-literal=token=${KIND_SA_TOKEN} \
  -n backstage

# Step 3: Verify Kubernetes plugin
# In Backstage portal: orders-api > Kubernetes tab
# Should show: 2/2 pods running, deployment healthy

# Step 4: Install Argo CD plugin
# npm install --save @roadiehq/backstage-plugin-argo-cd-backend
# (Follow plugin's installation guide for the new backend system)
```

## 8. Hands-on lab

**Lab C23-LAB06: Docs and live workload status in the portal**

Add TechDocs to two Brewbase services, connect the Kubernetes plugin to kind using a read-only ServiceAccount with a time-limited token, and add Argo CD status.

**Success criteria:**
- Service page for orders-api shows TechDocs with ≥2 pages (index + runbook)
- Kubernetes tab shows pod status and deployment health for orders-api
- Argo CD sync state shown for orders-api (synced / healthy)
- ServiceAccount uses least-privilege RBAC (no cluster-admin)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Kubernetes plugin using cluster-admin ServiceAccount | The plugin has write access to the entire cluster; a misconfigured plugin could modify resources | Use the least-privilege ClusterRole from this lesson |
| TechDocs build missing `techdocs-core` MkDocs plugin | Docs build fails silently | Add `techdocs-core` to `mkdocs.yml` plugins list |
| Community plugin installed without compatibility check | Plugin breaks on next Backstage version bump | Check the plugin's `peerDependencies` for compatible Backstage version range |

## 10. Best practices

1. **Docs-as-code from day one** — requiring documentation in the repo (runbooks, ADRs) makes it a gate for the golden path, not an afterthought.
2. **Rotate the Kubernetes plugin token** — set a calendar reminder or automate rotation; a stale token causes a silent plugin failure.
3. **Evaluate community plugins before installing** — check last release date, Backstage version compatibility, and open issue count; a plugin that is not actively maintained will block your Backstage upgrades.
4. **Show data, not links** — integrate Kubernetes and Argo CD data into the portal; use links only for tools that require their own UI context.
5. **Keep TechDocs with the code** — a runbook that is not in the service's repository becomes stale; docs-as-code is the only sustainable approach.

## 11. Knowledge check

1. The TechDocs `backstage.io/techdocs-ref: dir:.` annotation tells Backstage to:
   a) Build TechDocs from a separate documentation repository
   b) Build the documentation from the `docs/` directory in the same repository as the catalog-info.yaml file — the docs live alongside the code
   c) Download TechDocs from an external CDN
   d) Generate documentation from the service's OpenAPI spec

2. The correct RBAC level for the Backstage Kubernetes plugin ServiceAccount is:
   a) `cluster-admin` — the plugin needs to see all resources
   b) Read-only access to pods, deployments, services, and related resources — the plugin shows status, it does not modify resources; cluster-admin is a security risk
   c) Admin access only to the `backstage` namespace
   d) No RBAC needed if the kind cluster is local

3. The main risk of installing a community Backstage plugin is:
   a) Higher costs for the Backstage Cloud plan
   b) The plugin may not be updated when Backstage releases a new version, causing compilation failures or breaking changes that block your Backstage upgrades until you remove or fork the plugin
   c) Community plugins do not support the new backend system
   d) Community plugins cannot be used with PostgreSQL

4. Data should be shown directly in the portal (not linked to the source tool) when:
   a) The source tool has a mobile app
   b) The data is contextual to the specific service, immediately useful during development or incidents, and the source tool has a stable API — the user needs to see it without switching tools
   c) The source tool charges per API call
   d) The portal team prefers to build integrations

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Add TechDocs to all 4 Brewbase services. For orders-api, write: (a) an architecture page, (b) a runbook for stuck orders (from C22-L09), (c) an ADR for why PostgreSQL was chosen. Verify all three pages render in the portal.
2. The Kubernetes plugin token expires after 1 year. Design an automated token rotation process: (a) a Kubernetes CronJob that creates a new token 7 days before expiry, (b) updates the `backstage-k8s-token` Secret, (c) triggers a rolling restart of the Backstage deployment to pick up the new token. Write the CronJob YAML and the token rotation script.
3. Research the difference between the Backstage Kubernetes plugin and the Kubernetes Dashboard (deprecated in C23 — DEP-07). Why was the Kubernetes Dashboard archived? What security vulnerabilities did it introduce? How does the Backstage plugin solve the same problem more securely?

## 13. Lesson summary

TechDocs renders docs-as-code from a service's Git repository into the portal, surfacing runbooks and architecture docs at the moment they are needed. The Kubernetes plugin shows live workload status using a least-privilege read-only ServiceAccount with a time-limited token that must be rotated annually. The Argo CD plugin (community-maintained) shows sync state. Community plugins carry a maintenance risk — check compatibility before installing, and prefer plugins that use the new backend system. The rule for portal data: show contextual, immediately-useful data inline; link to tools that require their own UI for action.

## 14. Further learning

- [Backstage TechDocs](https://backstage.io/docs/features/techdocs/) — official reference
- [Backstage Kubernetes plugin](https://backstage.io/docs/features/kubernetes/) — plugin configuration
- [ServiceAccount tokens (Kubernetes 1.24+)](https://kubernetes.io/docs/reference/access-authn-authz/service-accounts-admin/#bound-service-account-token-volume) — token API

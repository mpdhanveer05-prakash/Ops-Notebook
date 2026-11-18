---
id: C15-L29
course: C15
module: C15-M9
title: GitOps principles and Argo CD
level: advanced
type: hands-on
estimated_minutes: 165
prerequisites: [C15-L18, C15-L16, C09-L09]
environment: local-k8s
cost: "Free. kind on Docker Engine, public images and the public Argo CD manifests; a local Git server runs inside the cluster, no account needed."
tools: ["kind v0.33.0", "kubectl matching the cluster minor", "Argo CD v3.6.1", "git", "Docker Engine on Ubuntu 24.04"]
diagrams: [C15-D21]
labs: [C15-LAB29]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# GitOps principles and Argo CD

## 1. Lesson introduction

The Brewbase platform team has a pipeline that ends with `helm upgrade --install` against the production cluster. It works until a Thursday when an engineer scales `orders-api` to 8 replicas by hand during a rush, forgets to tell anyone, and the next pipeline run quietly puts it back to 3. Two weeks later the pipeline fails because someone rotated the cluster credentials it stores, and nobody notices for a day because the cluster still looks fine. Meanwhile the CI system holds an administrator credential for production, so a leaked CI token would be a leaked production.

All three problems have the same cause. The pipeline **pushes** changes into the cluster at one moment in time, and then nothing watches whether the cluster still matches what was pushed. Nobody can answer the question "what is supposed to be running right now?" except by reading the last pipeline log.

**GitOps** answers that question permanently. The desired state of the cluster lives in a Git repository. A program running inside the cluster continuously compares the repository with the live objects and makes them match. Changing production becomes a pull request. Undoing a change becomes a `git revert`. A manual change made with `kubectl` is detected and, if you choose, reverted within seconds.

In this lesson you learn the four GitOps principles, why pull-based reconciliation differs from push-based deployment, and how Argo CD implements it. You install Argo CD, deploy Brewbase from a repository, order deployments with sync waves and hooks, manage many environments with an ApplicationSet, and restrict teams with projects.

**The problem this lesson solves:** a cluster whose real state nobody can state with certainty, and a deployment credential with far too much reach.

## 2. Prerequisites

- C15-L18 and C15-L16: you can read a Kustomize overlay and a Helm chart, because Argo CD renders both.
- [C09-L09](../../09_Git_And_GitHub/lessons/): branches, commits, pull requests and `git revert`.
- [C11-L17](../../11_CI_CD/lessons/): what a CI pipeline does and where deployment fits in it. This lesson does not re-teach pipelines.
- A machine with Docker Engine, `kind`, `kubectl` and `git` (Ubuntu 24.04 recommended).

**Self-check:**

1. What does `kubectl apply` do when an object already exists with different field values? (It computes a patch from the last-applied configuration and the new manifest and applies it; fields not mentioned in the manifest are left alone.)
2. What does `kubectl kustomize overlays/dev` print? (The fully rendered YAML of the base plus the overlay's patches, without applying anything.)
3. What does `git revert <commit>` produce? (A new commit that undoes the changes of the named commit; history is kept.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the four OpenGitOps principles and contrast pull-based reconciliation with push-based CI deployment, including where credentials live and how far a compromise reaches.
2. Install Argo CD and deploy applications from Git with Application resources, sync policies, pruning and self-heal.
3. Order deployments with sync waves and hooks and interpret the health and sync status of an application.
4. Manage many applications and environments with the app-of-apps pattern and ApplicationSet generators.
5. Restrict teams with Argo CD Projects and RBAC.

## 4. Conceptual explanation

### 4.1 The four OpenGitOps principles

OpenGitOps is a vendor-neutral definition written by a CNCF working group. It says a system is GitOps when it follows four principles:

1. **Declarative.** The desired state is expressed declaratively. Kubernetes manifests, Helm charts rendered from values and Kustomize overlays all qualify, because they describe *what* should exist, not the steps to create it.
2. **Versioned and immutable.** The desired state is stored in a way that enforces immutability and keeps a complete version history. Git does this: a commit is identified by a hash of its content, and history cannot be rewritten without anyone noticing if you protect the branch.
3. **Pulled automatically.** Software agents automatically pull the desired state from the source. Nobody pushes into the cluster from outside.
4. **Continuously reconciled.** Software agents continuously observe the actual state and try to apply the desired state. This is the control-loop idea from Kubernetes itself, applied one level up: Kubernetes reconciles Pods toward a Deployment; a GitOps agent reconciles the Deployment toward Git.

The word to remember is *continuously*. A pipeline that applies manifests on every merge satisfies the first two principles but not the last two. The difference shows when something changes the cluster *without* a commit.

### 4.2 Push versus pull

In **push-based** delivery a CI job runs `kubectl apply` or `helm upgrade` against the cluster. In **pull-based** delivery an agent *inside* the cluster fetches the repository and applies it. Compare them on the points that matter in production.

| Question | Push (CI runs kubectl/helm) | Pull (in-cluster agent) |
|---|---|---|
| Where is the cluster credential? | In the CI system, usable by every pipeline that can read the secret | Inside the cluster, held by the agent's ServiceAccount |
| What must be reachable? | The API server must accept connections from CI runners | Nothing inbound: the agent makes outbound connections to Git |
| Blast radius of a leaked CI token | Whatever the CI credential may do in every cluster it deploys to | Write access to the Git repository (still serious, but reviewable and revertible); no direct cluster access |
| Manual change with `kubectl edit` | Stays until the next pipeline run, unseen | Detected as drift; can be reverted automatically |
| Who knows what is deployed? | The last pipeline log | The repository, plus a live comparison |
| Rollback | Re-run an old pipeline, hoping its inputs still exist | Revert the commit; the agent converges |
| Cost | Simple to start | An extra component to run, upgrade and secure |

Pull is not free. You operate the agent, learn its model of ordering and health, and handle secrets differently, because a manifest in Git must not contain a plain-text password (lesson C15-L30 covers that). Push is not wrong either: a small team with one cluster and a trustworthy pipeline can run happily on it. GitOps pays off as the number of environments, clusters and people grows, and whenever audit questions such as "who changed this, when, and why" matter.

A common hybrid keeps CI responsible for *building and testing* an image and then committing the new image tag into the GitOps repository. CI needs write access to a Git repository, not to the cluster. [C11-L17](../../11_CI_CD/lessons/) covers the CI side.

### 4.3 What Argo CD is

**Argo CD** is a CNCF graduated project that implements pull-based continuous delivery for Kubernetes. You install it into a cluster, then create **Application** resources that say "take the manifests at this Git path and keep them applied to that namespace". Version 3.6.1 was the current release when this lesson was written (November 2026); the lab pins it.

Its components, all running in the `argocd` namespace:

| Component | Job |
|---|---|
| `argocd-server` | The API server and web UI; also what the `argocd` CLI talks to. Handles login, RBAC decisions and SSO |
| `argocd-repo-server` | Clones repositories, caches them and **renders manifests** by running Helm, Kustomize or plain-directory logic. It does not talk to your cluster |
| `argocd-application-controller` | The reconciler. It compares rendered manifests with live objects, computes sync and health status and performs syncs. Runs as a StatefulSet and holds the cluster credentials |
| `argocd-applicationset-controller` | Generates Application objects from templates and generators (section 4.9) |
| `argocd-redis` | A cache for rendered manifests and cluster state; not a source of truth |
| `argocd-dex-server`, `argocd-notifications-controller` | Optional: SSO connector and notification sender |

The split matters for debugging. A manifest that fails to *render* (bad Helm values, broken Kustomize) fails in the repo-server and shows up as a "ComparisonError" on the Application. A manifest that renders but is rejected by the API server fails during the sync operation in the application-controller.

Argo CD's own state is stored as Kubernetes objects: Applications, ApplicationSets and AppProjects are custom resources (CRDs, which lesson C15-L32 explains), and repository and cluster credentials are Secrets. There is no separate database.

### 4.4 The Application resource

An Application is the unit Argo CD manages. This is the one Brewbase uses for its development environment:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: brewbase-dev
  namespace: argocd
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: default
  source:
    repoURL: http://gitserver.gitops.svc.cluster.local:8080/fleet.git
    targetRevision: HEAD
    path: apps/brewbase/overlays/dev
  destination:
    server: https://kubernetes.default.svc
    namespace: brewbase-dev
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

Read it part by part.

- `metadata.namespace: argocd`. Applications live in Argo CD's namespace, not the target namespace.
- The **finalizer** `resources-finalizer.argocd.argoproj.io` makes deleting the Application also delete the objects it manages (a *cascading* delete). Without it, deleting the Application leaves the workload running but unmanaged. Choose deliberately: for a production database you probably want the non-cascading behaviour.
- `project` names an AppProject, the policy boundary of section 4.10. `default` allows everything and is for labs only.
- `source` says where the manifests come from. Argo CD detects the tool: a directory with `kustomization.yaml` is rendered with Kustomize, a directory with `Chart.yaml` with Helm, anything else is read as plain YAML. Helm charts can also come from a Helm repository or an OCI registry, and `source.helm.valueFiles` or `source.helm.parameters` supply values. `targetRevision` can be a branch, a tag, a commit hash or `HEAD`.
- `destination` is a cluster (`server`, or the `name` of a registered cluster) plus a namespace. `https://kubernetes.default.svc` means the cluster Argo CD itself runs in.
- `syncPolicy`: with no `automated` block, Argo CD only *reports* differences and waits for someone to press Sync. With `automated`, it syncs by itself whenever Git and the cluster differ.

The two flags under `automated` are the heart of GitOps behaviour:

- **`prune: true`**: when an object disappears from Git, delete it from the cluster. Without prune, removed manifests leave orphans behind and the cluster slowly stops matching Git.
- **`selfHeal: true`**: when the *cluster* changes without a Git change (someone edits or deletes a managed object), revert it. Without selfHeal, automated sync reacts only to new Git commits and hand-made drift stays until the next commit.

Each flag trades safety for convergence. Teams often enable prune only after they have rehearsed deleting things through Git, and enable selfHeal everywhere except where a controller legitimately changes a field (section 4.7 shows the fix).

### 4.5 Sync status and health status

Argo CD reports two independent facts about every Application and every resource inside it, and confusing them is the most common beginner error.

- **Sync status** answers "does the live object match Git?" Values: `Synced`, `OutOfSync`, `Unknown`.
- **Health status** answers "is the live object working?" Values: `Healthy`, `Progressing` (still rolling out), `Degraded` (failed, for example a Deployment that cannot progress), `Suspended` (for example a paused Rollout or a suspended CronJob), `Missing` (the object does not exist in the cluster) and `Unknown`.

All four combinations occur. `Synced` and `Degraded` means: the cluster matches Git exactly, and what Git describes is broken (a bad image tag). `OutOfSync` and `Healthy` means: someone changed a field by hand and the workload still runs. Argo CD derives health from built-in checks for core kinds. A Deployment is healthy when its rollout completes; a Service of type LoadBalancer when an address is assigned; an Ingress when it has a load-balancer address. For custom resources you can supply a **custom health check** written in Lua (section 4.7).

In Argo CD 3.x the health of each resource is no longer stored in the Application's status by default; tools that read `.status.resources[].health` should use the API or CLI instead. Section 4.11 collects this and the other 3.0 changes.

### 4.6 Sync waves, phases and hooks

A sync is not one big `kubectl apply`. Argo CD applies resources in an order you can control, which matters when a Namespace must exist before the objects in it, a CRD before its custom resources, or a database migration before the new version.

A sync runs in **phases**: `PreSync`, then `Sync`, then `PostSync` (and `SyncFail` if something failed). Inside a phase, resources are grouped into **waves** by the annotation `argocd.argoproj.io/sync-wave`. The default wave is `0`; lower numbers (including negative ones) go first. Argo CD applies all resources of a wave, **waits until they are healthy**, then moves to the next wave. Within one wave it orders by kind (Namespaces first, then CRDs and so on) and then by name.

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: brewbase-platform
  annotations:
    argocd.argoproj.io/sync-wave: "-1"   # the namespace goes in before everything else
```

A **hook** is a resource (usually a Job) that runs at a phase boundary rather than being a permanent part of the application. You mark it with `argocd.argoproj.io/hook: PreSync` (or `Sync`, `PostSync`, `SyncFail`) and say when to delete it with `argocd.argoproj.io/hook-delete-policy`: `HookSucceeded`, `HookFailed` or `BeforeHookCreation`. Typical uses: a `PreSync` database migration Job, a `PostSync` smoke test that calls the new version, a `SyncFail` Job that posts a message. If a PreSync hook fails, the sync stops before anything changes, which is exactly what a migration gate should do.

Waves wait for **health**, so a Deployment in wave 1 that never becomes healthy blocks wave 2 forever (until the sync times out or is terminated). That is a feature, and also the first thing to check when a sync "hangs".

**Sync options** tune behaviour per Application (`spec.syncPolicy.syncOptions`) or per resource (an annotation `argocd.argoproj.io/sync-options`). The ones you will use:

| Option | Effect |
|---|---|
| `CreateNamespace=true` | Create the destination namespace if it does not exist |
| `ServerSideApply=true` | Use server-side apply instead of client-side. Needed for very large objects (client-side apply stores the whole object in an annotation, which has a 256 KiB limit, and big CRDs exceed it) and useful when several controllers own different fields |
| `PruneLast=true` | Delete pruned objects only after everything else is healthy |
| `ApplyOutOfSyncOnly=true` | Apply only resources that are out of sync; faster for applications with thousands of objects |
| `Replace=true` | Use `kubectl replace` semantics; destructive, a last resort |
| `Prune=false` (resource annotation) | Never prune this object, for example a PersistentVolumeClaim |

### 4.7 Drift, diffing, health customisations and ignored fields

**Drift** is any difference between Git and the live cluster. Argo CD finds it by *normalising* both sides and diffing them. Normalising matters, because the API server adds defaults, status and annotations that are not in your YAML; Argo CD uses a three-way diff and, for server-side-apply applications, the managed-fields data, so ordinary defaulting does not show up as drift.

Some drift is legitimate. A HorizontalPodAutoscaler changes `spec.replicas` of a Deployment; if Git says `replicas: 3` and selfHeal is on, Argo CD and the HPA would fight forever. You tell Argo CD to ignore that field:

```yaml
spec:
  ignoreDifferences:
    - group: apps
      kind: Deployment
      jsonPointers:
        - /spec/replicas
  syncPolicy:
    syncOptions:
      - RespectIgnoreDifferences=true
```

`jsonPointers`, `jqPathExpressions` and `managedFieldsManagers` select what to ignore. `RespectIgnoreDifferences=true` makes the sync itself skip those fields instead of only hiding them in the diff. You can set the same rules globally for a kind in `argocd-cm` under `resource.customizations.ignoreDifferences.<group>_<kind>`. The better fix, where possible, is to omit the field from Git completely: if you never set `replicas` on a Deployment that an HPA owns, there is nothing to fight over.

**Custom health checks** teach Argo CD to judge your own CRDs. They live in `argocd-cm` under a key such as `resource.customizations.health.example.com_BrewbaseShop`, and contain a short Lua script that receives the object as `obj` and returns a table with `status` and `message`:

```lua
hs = {}
if obj.status ~= nil and obj.status.phase == "Ready" then
  hs.status = "Healthy"
  hs.message = "shop is ready"
else
  hs.status = "Progressing"
  hs.message = "waiting for the shop controller"
end
return hs
```

Without such a check, a custom resource is simply reported as healthy once it exists, which hides a controller that is stuck. Lesson C15-L32 builds a CRD you can write a health check for.

### 4.8 Polling, webhooks and refresh

Argo CD learns about new commits by **polling**: the repo-server checks each repository about every three minutes by default (`timeout.reconciliation` in `argocd-cm`, with a random jitter so repositories are not all hit at once). A **webhook** from the Git provider to `/api/webhook` triggers an immediate refresh instead. Detecting drift in the *cluster* does not wait for the poll: the controller watches live objects, so a manual `kubectl scale` is noticed and healed within seconds to a few tens of seconds. In the lab you can force a Git re-read with `kubectl annotate application <name> -n argocd argocd.argoproj.io/refresh=hard --overwrite`.

### 4.9 App-of-apps and ApplicationSets

One Application per service and per environment multiplies quickly: three services in three environments is nine objects, and creating them by hand defeats the purpose.

**App-of-apps** solves it with recursion. You create one Application, usually named `root`, that points at a Git directory containing *other Application manifests*. Argo CD syncs the root, which creates the child Applications, and those sync their own paths. Bootstrapping a whole cluster becomes one `kubectl apply -f root.yaml`; everything else comes from Git. Adding a service is a commit that adds a file.

An **ApplicationSet** generates Applications from a template and a list of parameters, and keeps them in step with the list. The parameters come from **generators**:

| Generator | Produces one Application per... | Use it for |
|---|---|---|
| `list` | element in a list you write | A fixed set of environments |
| `git` (directories) | directory matching a pattern in a repository | "Every folder under `apps/` is an app" |
| `git` (files) | JSON/YAML file matching a pattern | Per-app configuration files |
| `cluster` | cluster registered in Argo CD (optionally by label) | The same add-ons on every cluster |
| `matrix` | combination of two generators | clusters x applications |
| `merge` | merged output of generators, overriding by key | Defaults plus per-environment overrides |
| `pullRequest`, `scmProvider` | open pull request or repository | Preview environments per pull request |

This ApplicationSet creates `brewbase-dev` and `brewbase-staging` from two list elements:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: brewbase
  namespace: argocd
spec:
  generators:
    - list:
        elements:
          - env: dev
          - env: staging
  template:
    metadata:
      name: "brewbase-{{env}}"
    spec:
      project: default
      source:
        repoURL: http://gitserver.gitops.svc.cluster.local:8080/fleet.git
        targetRevision: HEAD
        path: "apps/brewbase/overlays/{{env}}"
      destination:
        server: https://kubernetes.default.svc
        namespace: "brewbase-{{env}}"
      syncPolicy:
        automated: {prune: true, selfHeal: true}
        syncOptions: [CreateNamespace=true]
```

Replacing the `list` with a `git` directories generator over `apps/brewbase/overlays/*` would create an Application for every overlay folder anyone adds; no change to the ApplicationSet is needed. An ApplicationSet also deletes the Applications whose element disappears, so removing a generator element is a **deletion** and deserves the same care as a prune. Set `spec.syncPolicy.preserveResourcesOnDeletion: true` on production sets if you want the workloads to survive such a mistake.

### 4.10 Projects and RBAC

Every Application belongs to an **AppProject**. A project is the policy boundary for a team:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: team-orders
  namespace: argocd
spec:
  description: Orders team workloads
  sourceRepos:
    - http://gitserver.gitops.svc.cluster.local:8080/fleet.git
  destinations:
    - server: https://kubernetes.default.svc
      namespace: "orders-*"
  clusterResourceWhitelist: []          # no cluster-scoped kinds (no ClusterRole, no CRD)
  namespaceResourceBlacklist:
    - group: ""
      kind: ResourceQuota
  roles:
    - name: deployer
      description: Sync only
      policies:
        - p, proj:team-orders:deployer, applications, sync, team-orders/*, allow
```

`sourceRepos` limits which repositories the team's Applications may read; `destinations` limits which clusters and namespaces they may write to; `clusterResourceWhitelist` and the namespace allow/deny lists limit which *kinds* they may create. An Application whose manifests include a ClusterRoleBinding is refused when the project does not allow that kind, which stops one team's repository from granting itself cluster-admin. This is the Argo CD equivalent of the namespaced RBAC you built in C15-L20, applied to *what Argo CD may deploy on a team's behalf*.

**Argo CD RBAC** (a separate layer) controls what *users* may do in Argo CD. It lives in the `argocd-rbac-cm` ConfigMap as Casbin-style lines of the form `p, <subject>, <resource>, <action>, <object>, <allow|deny>` and group mappings `g, <sso-group>, role:<name>`. Resources include `applications`, `applicationsets`, `projects`, `repositories`, `clusters`, `logs` and `exec`; actions include `get`, `create`, `update`, `delete`, `sync`, `override`, `action`. `policy.default` sets what a user with no matching line may do (set it explicitly: `role:readonly` gives read-only access, an empty value gives none). Local users and the `admin` account are meant for bootstrap; day-to-day access goes through **SSO** (OIDC directly, or via the bundled Dex) so that people sign in with the company identity and groups drive roles. The initial administrator password is generated into the Secret `argocd-initial-admin-secret`; change it, then delete that Secret and disable the `admin` user once SSO works.

### 4.11 Argo CD 3.x: defaults and upgrade notes

Argo CD 3.0 changed several defaults, and instructions written for 2.x may not match. The ones that affect this lesson:

| Change in 3.0 | What you notice |
|---|---|
| **Annotation-based resource tracking** is the default | Objects carry the `argocd.argoproj.io/tracking-id` annotation instead of the `app.kubernetes.io/instance` label, so Helm charts and operators that use that label no longer collide with Argo CD. Set `application.resourceTrackingMethod` to `label` to go back |
| RBAC on sub-resources | `update` and `delete` on an Application no longer cascade to its managed resources; grant `update/*` or `delete/*` explicitly |
| Logs RBAC | The `logs, get` permission is always enforced |
| Default resource exclusions | Controller-generated kinds such as Endpoints and Leases are excluded from tracking |
| Status fields ignored when diffing | Status is ignored for all kinds, so controllers writing status do not cause drift |
| Health not stored in the Application | Use the API or CLI to read per-resource health |
| Legacy repository config removed | Repositories defined in `argocd-cm` must be Secrets |
| Dex SSO subject | RBAC subjects use `federated_claims.user_id` instead of `sub` |
| ApplicationSet nested selectors | `applyNestedSelectors` is ignored; nested selectors always apply |

Upgrade from 2.x one minor at a time, reading each minor's upgrade page, and apply the full manifest set (not only the image tag). Argo CD can manage itself through an Application, which is convenient and also dangerous: a broken change to the Application that deploys Argo CD can stop the very agent that would repair it. Keep Argo CD's own installation in a separate, rarely-changed path, and know the manual `kubectl apply` that recovers it.

## 5. Architecture and working principles

### 5.1 The reconciliation loop in detail

```mermaid
%% C15-D21 Pull-based GitOps reconciliation with Argo CD
%% Used in: C15-L29. Alt text: A developer pushes a commit to Git; the Argo CD repo-server renders manifests, the application-controller diffs them against the live cluster and syncs, while a manual kubectl change is detected and healed.
flowchart LR
  dev["Developer<br/>pull request merged"] -->|git push| git[("Git repository<br/>desired state")]
  subgraph cluster["Kubernetes cluster"]
    repo["argocd-repo-server<br/>clone, cache, render<br/>Helm / Kustomize / YAML"]
    ctrl["argocd-application-controller<br/>diff, sync, health"]
    api["API server<br/>live objects"]
    srv["argocd-server<br/>UI, CLI, RBAC"]
  end
  repo -->|pull, about every 3 min or webhook| git
  repo -->|rendered manifests| ctrl
  ctrl -->|watch live state| api
  ctrl -->|apply, prune| api
  oops["Engineer runs<br/>kubectl scale"] -.->|manual change = drift| api
  ctrl -.->|selfHeal reverts| api
  srv --- ctrl
```

*Figure 29.1: Argo CD pulls the desired state from Git and continuously reconciles the cluster; drift made by hand is detected and reverted.*

How to read the figure:

1. A change is merged to Git. That is the only action a human takes to change the cluster.
2. The repo-server polls Git (or is nudged by a webhook), clones the repository and renders the manifests for each Application path with Helm, Kustomize or plain YAML. It caches the result.
3. The application-controller receives the rendered manifests and compares them with the live objects it watches through the Kubernetes API.
4. If they differ and automated sync is on, the controller applies the manifests wave by wave and prunes objects that left Git.
5. If an engineer changes a managed object by hand (dashed arrow), the watch notices the divergence and, with `selfHeal`, the controller restores the Git version.
6. `argocd-server` is only the front door for people and tools; reconciliation does not depend on it.

*Alt text: A developer pushes to Git; Argo CD's repo-server renders manifests, its controller diffs and syncs against the cluster API, and a manual kubectl change is detected as drift and reverted by self-heal.*

### 5.2 A repository layout that Argo CD can use

The lab repository (`fleet`) has this shape. The layout is a convention, not a requirement, but it separates three concerns:

```text
fleet/
  bootstrap/                      # what the root Application syncs: Applications and ApplicationSets
    platform-addons.yaml
    brewbase-appset.yaml
  platform/                       # cluster-wide add-ons (namespaces, shared config)
    platform.yaml
  apps/
    brewbase/
      base/                       # environment-neutral manifests
      overlays/
        dev/                      # replicas, labels, image tag for dev
        staging/
```

Everything under `apps/` and `platform/` is ordinary Kubernetes configuration that works without Argo CD (`kubectl kustomize apps/brewbase/overlays/dev` renders it). Argo CD-specific objects stay in `bootstrap/`. Keeping the two apart means you could replace the delivery tool without rewriting the application configuration, and lesson C15-L30 reuses the same layout idea with Flux.

### 5.3 What happens during one sync

1. The controller computes the *target state* (Git, rendered) and the *live state* and diffs them.
2. It builds a sync plan: phases, then waves within each phase, then kind order within each wave.
3. PreSync hooks run first; a failure stops the sync.
4. For each wave it applies the resources (server-side or client-side per sync options) and waits for them to become healthy.
5. If `prune` applies, it deletes live objects that belong to the Application (identified by the tracking annotation) but no longer exist in Git. The tracking annotation is why an object Argo CD did not create is never pruned.
6. PostSync hooks run after everything is healthy. The Application ends `Synced`, with health aggregated from its resources: the *worst* resource health becomes the Application health.

### 5.4 Where the trust boundaries are

- **Git is the control plane.** Whoever can merge to the tracked branch can change production. Protect the branch (required reviews, signed commits where you can), and treat CODEOWNERS on `apps/` and `bootstrap/` as production access control. C21 covers signing and policy.
- **The application-controller is highly privileged.** In the default installation it can create and delete almost anything in the cluster it manages. AppProjects restrict what *Applications* may do; they do not shrink the controller's own permissions. In a multi-cluster set-up, the central instance holds credentials for every cluster, so it becomes a high-value target.
- **The repo-server executes tools on repository content.** Helm and Kustomize render untrusted input; third-party plugins widen this. Keep it patched and restrict which repositories projects can use.
- **Secrets cannot sit in Git as plain text.** Lesson C15-L30 shows SOPS, Sealed Secrets and the External Secrets Operator.

## 6. Real-world engineering examples

These are illustrative scenarios, not claims about named companies.

**Example 1: the surprise scale-up.** A Brewbase on-call engineer scales `orders-api` to 8 replicas to survive a promotion. With selfHeal on and the value only in the pipeline, the cluster would revert to 3 replicas within seconds and the incident would worsen. The fix is process, not tooling: the engineer opens an emergency pull request changing replicas (or, better, the team has an HPA and Git does not set `replicas` at all). GitOps converts the unwritten rule "do not edit production by hand" into a mechanical one, which is uncomfortable for the first emergency and valuable for every later audit.

**Example 2: an add-on rollout to forty clusters.** A platform team keeps `cert-manager`, a metrics agent and a policy engine on every cluster. A `cluster` generator in an ApplicationSet creates one Application per registered cluster, and a `matrix` of clusters by add-on list creates the full grid. A new cluster registered with the label `env=prod` gets the production add-on set within minutes, with no pipeline edit.

**Example 3: a bad migration.** A `PreSync` hook Job runs the `orders-api` schema migration. It fails on a constraint violation. Because PreSync failure stops the sync, the old Deployment keeps serving, and the Application shows `OutOfSync` and `Degraded` with the failed Job's logs one click away. Without the hook, the new pods would have rolled out against an unmigrated schema.

**Example 4: the compromised CI token.** An attacker steals a token from the CI system. In a push model it may carry a cluster administrator credential. In a pull model the same token can at most push a commit to a branch, which branch protection and review should stop, and every such commit is visible in history with an author.

## 7. Technical demonstration

All commands are for **Linux (Ubuntu 24.04) with Docker Engine**. The lab automates exactly this; here you see the intent of each step. Outputs show the *shape* of what you will see; names, ages and hashes differ on your machine.

**Step 1: create the cluster and a Git server.** `setup.sh` runs `kind create cluster` with a config that maps a NodePort to `localhost:8080`, deploys `gitserver.py` (a 90-line smart-HTTP Git server) and creates a local working copy of the `fleet` repository.

```bash
kubectl --context kind-c15-gitops -n gitops get pods
```

```text
NAME                         READY   STATUS    RESTARTS   AGE
gitserver-...                1/1     Running   0          1m
```

**Step 2: push the repository.** The Git server creates a bare repository on first use.

```bash
cd labs/LAB29_Brewbase_From_Git_With_Argo_CD/.work/fleet
git push -u origin main
```

**Step 3: install Argo CD at a pinned version.** `--server-side` avoids the annotation-size limit that large CRDs hit under client-side apply; `--force-conflicts` lets the re-run of a script take over fields.

```bash
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.1/manifests/install.yaml
kubectl -n argocd get pods
```

```text
NAME                                                READY   STATUS    RESTARTS   AGE
argocd-application-controller-0                     1/1     Running   0          90s
argocd-applicationset-controller-...                1/1     Running   0          90s
argocd-dex-server-...                               1/1     Running   0          90s
argocd-notifications-controller-...                 1/1     Running   0          90s
argocd-redis-...                                    1/1     Running   0          90s
argocd-repo-server-...                              1/1     Running   0          90s
argocd-server-...                                   1/1     Running   0          90s
```

**Step 4: bootstrap with the root Application.** This is the only `kubectl apply` of an application object in the whole lab.

```bash
kubectl apply -f files/root-app.yaml
kubectl -n argocd get applications
```

```text
NAME              SYNC STATUS   HEALTH STATUS
root              Synced        Healthy
platform-addons   Synced        Healthy
brewbase-dev      Synced        Healthy
brewbase-staging  Synced        Healthy
```

The root Application synced the `bootstrap/` folder, which contained one Application and one ApplicationSet. The ApplicationSet generated two more Applications. Look at the generated object to see the template filled in: `kubectl -n argocd get application brewbase-dev -o yaml`.

**Step 5: watch ordering.** `platform-addons` contains a Namespace in wave -1, a ConfigMap in wave 0 and a PostSync Job. The Namespace must exist before the ConfigMap can be created in it:

```bash
kubectl -n argocd get application platform-addons -o jsonpath='{range .status.operationState.syncResult.resources[*]}{.kind}/{.name} {.syncPhase} wave {.syncWave}{"\n"}{end}'
```

The output lists each resource with its phase and wave; the hook Job appears with phase `PostSync` and is deleted after it succeeds (`HookSucceeded`).

**Step 6: self-heal.** Scale the dev deployment by hand and watch Argo CD undo it:

```bash
kubectl -n brewbase-dev scale deployment web --replicas=5
kubectl -n brewbase-dev get deployment web -w
```

```text
NAME   READY   UP-TO-DATE   AVAILABLE   AGE
web    1/1     1            1           3m
web    1/5     1            1           3m      <- your change
web    1/1     1            1           3m      <- reverted by selfHeal
```

**Step 7: change and revert through Git.**

```bash
sed -i 's/count: 1/count: 3/' apps/brewbase/overlays/dev/kustomization.yaml
git commit -am "Scale dev web to 3" && git push
kubectl -n argocd annotate application brewbase-dev argocd.argoproj.io/refresh=hard --overwrite
kubectl -n brewbase-dev get deployment web          # READY 3/3 after the sync
git revert --no-edit HEAD && git push
kubectl -n argocd annotate application brewbase-dev argocd.argoproj.io/refresh=hard --overwrite
kubectl -n brewbase-dev get deployment web          # READY 1/1 again
```

The rollback is a normal commit. The repository now records the change, the reason (the commit messages) and the undo.

**Step 8 (optional): the UI.** `kubectl -n argocd port-forward svc/argocd-server 8081:443`, open `https://localhost:8081` (accept the self-signed certificate) and log in as `admin` with the password from `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d`. The resource tree shows Application, Deployment, ReplicaSet and Pods with their health.

## 8. Hands-on lab

**Lab C15-LAB29: Brewbase from Git with Argo CD** (`labs/LAB29_Brewbase_From_Git_With_Argo_CD/`, tier `local-k8s`, free, about 60 to 90 minutes).

You install Argo CD on a kind cluster, push a GitOps repository containing platform add-ons and Brewbase per environment, bootstrap everything with an app-of-apps `root` Application, generate the dev and staging Applications with an ApplicationSet, make a manual `kubectl` change and watch self-heal revert it, then change and revert the replica count through Git.

Success criteria (also what `check.sh` verifies): Argo CD deployments are available; `root`, `platform-addons`, `brewbase-dev` and `brewbase-staging` are `Synced` and `Healthy`; dev runs 1 replica and staging 2; selfHeal is enabled; and the repository history contains a revert commit while the cluster matches Git. The lab is `automation: full` for CI on Ubuntu 24.04 (needs Docker, kind v0.33.0 and kubectl).

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| Application `OutOfSync` forever although you did not change anything | A controller or the API server mutates a field Git also sets (HPA and `replicas`, defaulted fields, injected sidecars) | `argocd app diff` or the UI diff; add `ignoreDifferences` for the field, or remove it from Git |
| Application shows `ComparisonError` | Rendering failed in the repo-server: bad Kustomize path, Helm values error, repository unreachable | `kubectl -n argocd get application <name> -o jsonpath='{.status.conditions}'`; `kubectl -n argocd logs deploy/argocd-repo-server` |
| Sync "hangs" on `Progressing` | A resource in an earlier wave never becomes healthy (image pull failure, readiness probe) and later waves wait | Look at the first non-healthy resource in the resource tree; fix the workload, not Argo CD |
| `one or more objects failed to apply ... annotation too long` | Client-side apply on a huge CRD | Add `ServerSideApply=true` to `syncOptions` |
| Objects stay after deleting their manifest | `prune` is off, or the object is not tracked by this Application | Enable prune; or check `argocd.argoproj.io/tracking-id` on the object |
| Application deleted and the workload vanished | The cascading finalizer is set | Remove the finalizer first (or delete with the non-cascading option) when you only want to stop managing it |
| `selfHeal` keeps reverting a change a controller makes | Two writers own one field | Let the controller own it and ignore the field |
| App from a private repository stays `Unknown` | No repository credential registered | Create a repository Secret (label `argocd.argoproj.io/secret-type: repository`) with URL and credentials |
| After upgrading to 3.x, label-based tooling stops finding resources | Tracking switched from labels to annotations | Update the tooling, or set `application.resourceTrackingMethod: label` |
| New commit not picked up | Polling interval, or the branch is not the `targetRevision` | Hard-refresh the Application; configure a webhook; check `targetRevision` |

A debugging order that works: **Git** (is the commit there and on the right branch?), **render** (can the repo-server build it? try `kubectl kustomize` or `helm template` locally), **diff** (what exactly differs?), **sync** (which resource failed to apply, with what API error?), **health** (is what was applied actually working?).

## 10. Best practices

- Separate **application source code** repositories from the **GitOps configuration** repository. An application commit should not trigger a cluster change; a deliberate configuration commit should.
- Protect the tracked branch and require review for `bootstrap/` and anything cluster-scoped.
- Use one Application per deployable unit and per environment, generated by ApplicationSets rather than copied by hand.
- Enable `prune` and `selfHeal` where the team accepts Git as the only way to change things, and keep a documented break-glass path (a way to pause automated sync on one Application) for incidents.
- Never let an HPA and Git both own `replicas`.
- Give each team an AppProject that limits repositories, destinations and cluster-scoped kinds; keep `default` project empty of real workloads in production.
- Prefer SSO plus group-based roles to local accounts; disable `admin` after bootstrap.
- Pin versions: the Argo CD release, chart versions and image tags (or digests). A floating `latest` makes Git history lie about what ran.
- Keep Argo CD's own installation separate from what it manages, and rehearse recovering it.
- Monitor Argo CD itself (the application-controller exposes Prometheus metrics) and alert on Applications that are `OutOfSync` or `Degraded` for longer than a few minutes.

## 11. Knowledge check

1. Which of these are among the four OpenGitOps principles? (a) Declarative (b) Pulled automatically (c) Encrypted at rest (d) Continuously reconciled (e) Written in YAML.
2. A CI pipeline runs `kubectl apply` on every merge to `main`. Which principle(s) does it fail, and what visible symptom shows it?
3. List two credentials-and-reachability advantages of pull over push.
4. Which Argo CD component renders Helm charts and Kustomize overlays, and which one decides what is OutOfSync?
5. An Application shows **Synced** and **Degraded**. What does that tell you about Git, and what does it tell you about the cluster?
6. What is the difference between `prune: true` and `selfHeal: true`? Give one event that each one reacts to.
7. Scenario: a Deployment in sync wave 1 never becomes ready, and the Services in wave 2 are never created. Is this a bug? What do you inspect first?
8. Why would a database migration be a `PreSync` hook rather than a normal Job in the Sync phase?
9. An HPA manages `replicas` and Argo CD keeps resetting it. Give two ways to fix the conflict and say which is better.
10. Scenario: you want an Application automatically created for every new folder under `apps/brewbase/overlays/`. Which ApplicationSet generator? What happens when someone deletes a folder?
11. What can an AppProject stop that Argo CD RBAC cannot (and vice versa)?
12. Predict: in Argo CD 3.x, what tracking mechanism marks resources an Application owns, and why does it matter for a Helm chart that sets `app.kubernetes.io/instance`?

Answers are in `exercises/L29_answers.md`.

## 12. Practical assignment

**Brief.** The Brewbase platform team wants to add a *production* environment to the GitOps repository you built in the lab, with different rules from dev and staging.

Using the lab cluster and repository:

1. Add `apps/brewbase/overlays/production` with 3 replicas and the label `environment: production`.
2. Add an AppProject `brewbase-prod` that allows only the `fleet` repository and only the destination namespace `brewbase-production`, forbids all cluster-scoped kinds, and defines a read-only role `viewer`.
3. Add an ApplicationSet (or extend the existing one) so that `brewbase-production` is generated, belongs to `brewbase-prod`, has `automated` sync **without** `prune` and with `selfHeal`, and keeps its workloads if the Application is deleted.
4. Add a `PreSync` hook Job to the production overlay that prints `running pre-flight checks` and succeeds, and a `PostSync` hook that prints a smoke message.
5. Demonstrate that the project is enforced: add a `ClusterRole` to the production path, show that the Application reports a permission error, then remove it.
6. Write a short change note (five to ten lines) explaining why production has no prune and what an engineer should do to remove an object deliberately.

**Acceptance criteria**

- `brewbase-production` is `Synced` and `Healthy`, belongs to project `brewbase-prod`, and `kubectl -n brewbase-production get deployment web` shows 3 ready replicas.
- The Application's `syncPolicy.automated` has `selfHeal: true` and no `prune: true`.
- The ClusterRole attempt is visible in the Application's conditions or operation state as refused by the project (capture the message).
- All changes arrived through Git commits with meaningful messages; no object was created with `kubectl apply` except the root Application from the lab.
- The change note names a safe procedure for deleting an object (for example, a reviewed pull request that also temporarily enables prune or uses a one-off sync with prune).

Hints are in `exercises/L29_hints.md` and a reference solution in `exercises/L29_solution.md`.

## 13. Lesson summary

- GitOps means declarative, versioned, pulled and continuously reconciled desired state; the last word separates it from "CI applies on merge".
- Pull-based delivery keeps cluster credentials inside the cluster, needs no inbound access, detects drift and makes rollback a revert, at the cost of running an agent and handling secrets differently.
- Argo CD splits work between the repo-server (render), the application-controller (diff, sync, health), the ApplicationSet controller (generate) and the API server (people and tools).
- An Application is source plus destination plus sync policy; `prune` removes what left Git, `selfHeal` reverts hand-made drift; sync status and health status are separate questions.
- Sync waves and hooks order deployments and gate them; waves wait for health.
- App-of-apps bootstraps from one object; ApplicationSets generate Applications from lists, Git directories, clusters and combinations.
- AppProjects limit repositories, destinations and kinds per team; Argo CD RBAC limits users; SSO replaces local accounts.
- Argo CD 3.x defaults to annotation tracking, stricter RBAC for sub-resources and logs, and ignores status in diffs; read the upgrade page for each minor.

## 14. Further learning

Optional, free resources:

- **Argo CD documentation** (Argo Project, CNCF graduated): https://argo-cd.readthedocs.io/en/stable/ . Read "Core Concepts", "Sync Options" and the 2.14 to 3.0 upgrade page.
- **OpenGitOps principles** (OpenGitOps, CNCF): https://opengitops.dev/ . The short, vendor-neutral definition behind this lesson.
- **Flux documentation** (Flux project, CNCF graduated): https://fluxcd.io/flux/ . The alternative implementation, taught in the next lesson.

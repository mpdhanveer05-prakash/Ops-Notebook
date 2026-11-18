---
id: C15-L30
course: C15
module: C15-M9
title: Flux, environment promotion and secrets in GitOps
level: advanced
type: hands-on
estimated_minutes: 165
prerequisites: [C15-L29, C15-L22]
environment: local-k8s
cost: "Free. kind on Docker Engine (native Linux), public images, an in-cluster Git server; no accounts."
tools: ["kind v0.33.0", "Flux 2.10.0 (flux CLI and controllers)", "SOPS v3.13.3", "age v1.3.2", "kubectl", "git"]
diagrams: [C15-D22]
labs: [C15-LAB30]
deprecations: [DEP-08]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Flux, environment promotion and secrets in GitOps

## 1. Lesson introduction

Brewbase now has an Argo CD installation that deploys dev and staging from one repository. Three questions are still open.

First, **promotion**. The `orders-api` image tag in dev changes ten times a week. How does a tested version reach staging and then production, who approves it, and how do you know staging runs exactly what dev proved? Copying a tag by hand between folders works until somebody copies the wrong one.

Second, **secrets**. The database password must reach the cluster, but a password in a Git repository is a password in every clone, every backup and every future leak. GitOps wants *everything* in Git, and security wants *secrets* nowhere near it.

Third, **diagnosis**. When reconciliation stops, the cluster does not shout. A path typo, a missing key or a values mistake leaves objects frozen at their last good state while Git moves on. Learning to read the controller's own evidence, quickly, is the difference between a five-minute fix and an afternoon.

This lesson teaches Flux, the other major GitOps implementation, which makes a good vehicle for all three. You bootstrap Flux against a Git server, reconcile Kustomizations and HelmReleases with dependencies, design a repository and a pull-request promotion flow, keep secrets encrypted in Git with SOPS and age, diagnose four kinds of failure, and finish by comparing Flux with Argo CD so you can justify a choice.

**The problem this lesson solves:** promoting changes safely between environments, keeping secrets out of plain text, and restoring a GitOps cluster that has silently stopped reconciling.

## 2. Prerequisites

- C15-L29: the four GitOps principles, push versus pull, drift and self-heal. Argo CD vocabulary is used for comparison.
- C15-L22: Secrets, their encoding and why base64 is not encryption.
- Comfort with Kustomize overlays and Helm values (C15-L16 to C15-L18).
- A Linux machine with Docker Engine, kind, kubectl and git. The lab needs the host to reach the kind node's container IP, which works on native Linux and WSL2 with Docker Engine but not on Docker Desktop.

**Self-check:**

1. Why is a Kubernetes Secret in a manifest file not safe to commit? (Its values are only base64-encoded, which anyone can reverse; the file would expose them to everyone who can read the repository and to its whole history.)
2. What does a Helm `values.schema.json` do? (It validates supplied values against a JSON Schema before rendering; `helm install` fails with a clear error when a value has the wrong type.)
3. What does `selfHeal` do in Argo CD? (It reverts changes made directly in the cluster so the live state returns to Git.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Bootstrap Flux and reconcile Kustomizations and HelmReleases from Git and OCI sources, with dependencies between them.
2. Design a repository layout and a pull-request-based promotion flow from dev to staging to production.
3. Store encrypted secrets in Git with SOPS and age and decrypt them in-cluster.
4. Diagnose failing reconciliations: source errors, dependency order, missing CRDs and decryption failures.
5. Compare Argo CD and Flux and justify a choice for a given team.

## 4. Conceptual explanation

### 4.1 Flux in one paragraph, and what changed in its history

**Flux** is a set of Kubernetes controllers, called the **GitOps Toolkit**, that implement the same four principles you met for Argo CD. It was created at Weaveworks, which coined the term GitOps. Weaveworks the company **shut down in early 2024** (DEP-08), and instructions or blog posts from before then sometimes imply Flux's future was uncertain. It was not: Flux is a **CNCF graduated project**, governed by its maintainers under the CNCF, and it keeps shipping releases (2.10.0 appeared on 26 October 2026, the version this lesson uses). Weave Net, the Weaveworks CNI plugin, is a different product and is archived; do not confuse the two.

Flux differs from Argo CD in shape. Argo CD is one application with a UI and an `Application` object per deployment. Flux is a *toolkit of small controllers*, each owning a few custom resources, composed by you. There is no built-in dashboard; the `flux` CLI, `kubectl` and optional add-on UIs show state.

### 4.2 The controllers

| Controller | Custom resources | Job |
|---|---|---|
| source-controller | `GitRepository`, `OCIRepository`, `HelmRepository`, `HelmChart`, `Bucket` | Fetch artifacts (Git commits, OCI artifacts, Helm charts) and publish them as versioned tarballs inside the cluster |
| kustomize-controller | `Kustomization` | Build a path from a source with Kustomize, apply it, optionally prune, health-check and decrypt SOPS files |
| helm-controller | `HelmRelease` | Install and upgrade Helm releases from a chart source with values; roll back on failure if configured |
| notification-controller | `Provider`, `Alert`, `Receiver` | Send events to chat or webhooks, and receive webhooks that trigger reconciliation |
| image-reflector-controller | `ImageRepository`, `ImagePolicy` | Scan a registry for tags and pick the newest that matches a policy |
| image-automation-controller | `ImageUpdateAutomation` | Write the chosen tag back into Git as a commit |

The last two are optional; you add them at bootstrap with `--components-extra=image-reflector-controller,image-automation-controller`. Every Flux object carries the `interval` at which it is re-evaluated, and a `status.conditions` list whose `Ready` condition tells you whether it is working. **Reading `Ready` and its message is the main diagnostic skill in this lesson.**

An important difference from the Argo CD model: Flux objects *reference each other*. A `Kustomization` names a `sourceRef` (a `GitRepository`); a `HelmRelease` names a chart whose `sourceRef` points at a `GitRepository`, `HelmRepository` or `OCIRepository`. The source-controller fetches once and many consumers use the same artifact.

### 4.3 Sources: Git, OCI and Helm

```yaml
apiVersion: source.toolkit.fluxcd.io/v1
kind: GitRepository
metadata:
  name: fleet
  namespace: flux-system
spec:
  interval: 1m
  url: https://git.example.com/brewbase/fleet
  ref:
    branch: main
  secretRef:
    name: git-credentials     # only for private repositories
```

- **GitRepository** polls a branch, tag, semver range or commit. Each new commit becomes a new artifact with a revision such as `main@sha1:...`.
- **OCIRepository** pulls a configuration bundle from an OCI registry. CI publishes it with `flux push artifact oci://registry.example.com/brewbase/fleet:1.4.0 --path=./deploy --source=... --revision=...` and the cluster consumes a tag or semver range. This lets a *build artifact*, rather than a branch, be the thing that is promoted, and it works with registries that already have access control and signing (C21 covers signing with cosign and verification of OCI sources).
- **HelmRepository** points at a classic chart repository or, with `type: oci`, an OCI registry that hosts charts. A `HelmRelease` then references the chart by name and a version or semver range.

Choose Git when humans review changes as pull requests; choose OCI when a pipeline produces immutable, signed bundles per release and you want clusters to consume those.

### 4.4 Kustomization and HelmRelease

Do not confuse the Flux `Kustomization` (`kustomize.toolkit.fluxcd.io/v1`) with the Kustomize `kustomization.yaml` file (`kustomize.config.k8s.io`). The Flux object *tells the controller what to build and apply*; the file inside the path, if present, says how Kustomize builds it. When the path has no `kustomization.yaml`, kustomize-controller generates one that includes every YAML file there, which the lab relies on.

```yaml
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: apps-dev
  namespace: flux-system
spec:
  interval: 30s            # how often to re-check source and cluster
  dependsOn:
    - name: infra-config   # do not start until infra-config is Ready
  path: ./apps/dev
  prune: true              # delete objects removed from Git
  wait: true               # Ready only when applied objects are healthy
  timeout: 3m
  sourceRef:
    kind: GitRepository
    name: flux-system
  decryption:
    provider: sops
    secretRef:
      name: sops-age
```

- `dependsOn` orders whole Kustomizations: the dependency must be `Ready` first. This is the Flux counterpart of Argo CD sync waves, but at the granularity of a *Kustomization* rather than a resource.
- `prune` removes objects that left Git; Flux records what each Kustomization applied in an inventory in its status. It reverts drift every `interval` without an extra "self-heal" switch: drift correction is the default behaviour, and `suspend: true` is the explicit pause.
- `wait: true` or a `healthChecks` list makes readiness include the health of what was applied, such as Deployments or HelmReleases. Without it, `Ready` means only "applied".
- `retryInterval` and `timeout` control how a failing reconciliation is retried.
- `serviceAccountName` makes the controller **impersonate** that account while applying. This is Flux's multi-tenancy model: a team's Kustomization can only do what that ServiceAccount's RBAC allows (compare Argo CD's AppProjects).

```yaml
apiVersion: helm.toolkit.fluxcd.io/v2
kind: HelmRelease
metadata:
  name: web
  namespace: dev
spec:
  interval: 30s
  chart:
    spec:
      chart: ./charts/web
      reconcileStrategy: Revision
      sourceRef: {kind: GitRepository, name: flux-system, namespace: flux-system}
  values:
    replicaCount: 1
    image: {tag: 1.27-alpine}
```

The HelmRelease asks helm-controller to run Helm **inside the cluster** and keep the release matching. A chart from Git uses a path; a chart from a `HelmRepository` uses a name and `version`. You can add `install.remediation.retries`, `upgrade.remediation` with `strategy: rollback`, `dependsOn` on other HelmReleases, and `valuesFrom` to read values from a ConfigMap or Secret. If the values do not match the chart's schema or a template fails, the HelmRelease goes `Ready=False` with Helm's error message in the condition.

### 4.5 Bootstrapping

`flux bootstrap git` installs the controllers and makes the cluster manage *itself* from a repository:

```bash
flux bootstrap git --url=https://git.example.com/brewbase/fleet \
  --branch=main --path=clusters/production \
  --token-auth --username=flux --password="$GIT_TOKEN"
```

It (1) creates the `flux-system` namespace and installs the controllers, (2) commits the controller manifests (`gotk-components.yaml`) and a `GitRepository` plus `Kustomization` pair (`gotk-sync.yaml`) into `clusters/production/flux-system/` in your repository, (3) applies them, so from then on the cluster pulls its own configuration, *including Flux's own upgrade manifests*. "Against any Git server" is the point: the `git` bootstrap command works with GitHub, GitLab, Gitea, a company server or the lab's tiny server, using SSH keys (the default, creating a deploy key) or HTTP basic or token authentication. There are shortcuts, `flux bootstrap github` and `flux bootstrap gitlab`, that also create the repository and deploy key through the provider's API.

Bootstrap is idempotent: run it again with a newer CLI and it upgrades the controllers through a commit. Upgrading Flux is therefore a pull request that changes `gotk-components.yaml`.

### 4.6 The Flux CLI: your diagnostic kit

| Command | What it tells you |
|---|---|
| `flux check` | Cluster prerequisites and controller health |
| `flux get sources git` / `flux get kustomizations` / `flux get helmreleases -A` | One line each: `READY`, `MESSAGE` with the last error, `REVISION` |
| `flux reconcile source git flux-system` | Fetch now, instead of waiting for the interval |
| `flux reconcile kustomization apps-dev --with-source` | Re-apply now |
| `flux events --for Kustomization/apps-dev` | Kubernetes events for one object |
| `flux logs --kind=Kustomization --name=apps-dev --since=10m` | Controller log lines filtered to one object |
| `flux tree kustomization apps-dev` | The objects a Kustomization manages |
| `flux diff kustomization apps-dev --path ./apps/dev` | What *would* change, comparing local files with the cluster |
| `flux suspend` / `flux resume` | Pause and resume reconciliation of one object |
| `flux trace deployment web -n dev` | Which Kustomization or HelmRelease owns an object, and from which Git revision |

Each of `get`, `events` and `logs` answers a different question: `get` says *whether* it is failing, `events` says *what happened last*, `logs` says *how the controller got there*.

### 4.7 Repository layouts

A repository layout answers "where does a change go?". The Flux project's reference example uses one repository with three top-level concerns, which this lesson and the lab follow:

```text
fleet/
  clusters/            # one folder per cluster: the Kustomizations that wire everything
    lab/
      flux-system/     # written by flux bootstrap
      infrastructure.yaml
      apps.yaml
  infrastructure/      # shared platform: CRDs, ingress/gateway, cert-manager, policies
    crds/
    config/
  apps/                # workloads, one folder per environment (base + overlays, or HelmReleases)
    dev/
    staging/
    production/
  charts/              # charts that live with the repo (optional)
```

Two shapes are common:

- **Monorepo** (the one above): everything in one repository. Simple to search and to change across layers; one access-control surface, so use CODEOWNERS and path-based review rules.
- **Repository per team or per concern**: a platform repository and one repository per product team, each with its own `GitRepository` and Kustomization. Gives teams autonomy and clean permissions at the price of more wiring and harder cross-cutting changes.

Whichever you choose, the **environments are folders, not branches**.

**The environment-branches anti-pattern.** It is tempting to keep `dev`, `staging` and `production` branches and "promote" by merging. It looks like Git workflow and fails in practice: merges carry unrelated changes along with the one you wanted, environment differences (replica counts, hostnames) make every merge conflict, a hotfix must be applied to several branches by hand, branches drift apart without anyone noticing, and there is no single place to see what differs between environments. With folders on one branch, `diff apps/staging apps/production` is the answer to "how do they differ?", and a promotion is an ordinary, reviewable change.

### 4.8 Promotion by pull request

The unit of promotion is a *version*: an immutable image tag (better, a digest) or chart version. A promotion flow for Brewbase:

```mermaid
%% C15-D22 GitOps repository layout and promotion flow
%% Used in: C15-L30. Alt text: CI builds an image and opens a pull request that bumps the tag in the dev folder; after merge Flux applies dev, then a promotion pull request copies the same tag to staging and later production, each reviewed and applied by Flux from its own folder.
flowchart LR
  ci["CI: build, test,<br/>push image<br/>orders-api:1.8.3"] -->|bot PR: tag 1.8.3| dev
  subgraph repo["Git repository (one branch: main)"]
    dev["apps/dev<br/>tag 1.8.3"]
    stg["apps/staging<br/>tag 1.8.2"]
    prod["apps/production<br/>tag 1.8.1"]
  end
  dev -->|PR: promote 1.8.3<br/>after dev checks pass| stg
  stg -->|PR + approval: promote 1.8.3<br/>after staging checks pass| prod
  subgraph cl["Cluster(s) running Flux"]
    f1["Kustomization apps-dev"]
    f2["Kustomization apps-staging"]
    f3["Kustomization apps-production"]
  end
  dev -.->|pulled, applied| f1
  stg -.->|pulled, applied| f2
  prod -.->|pulled, applied| f3
```

*Figure 30.1: One branch, one folder per environment. A version moves forward by a pull request that copies the tag from one folder to the next.*

How to read the figure:

1. CI builds and tests `orders-api` and pushes `1.8.3` to the registry. It then opens a pull request (or commits, for dev only) that changes the tag in `apps/dev`.
2. After merge, Flux's dev Kustomization pulls the new revision and applies it. Checks run against dev.
3. When dev checks pass, a *promotion pull request* sets the same tag in `apps/staging`. Reviewers see exactly one line change.
4. After staging checks pass, a second pull request, with an approval rule, updates `apps/production`.
5. Each environment's Kustomization pulls only its own folder, so nothing reaches production without a production-folder change.
6. Because the repository records which tag each environment runs, `git log apps/production` is the production change history.

*Alt text: CI opens a pull request bumping the image tag in the dev folder; later pull requests copy the same tag to staging and production folders on one branch, and Flux Kustomizations pull and apply each folder.*

**Image update automation** can write the first step for you: an `ImageRepository` scans the registry, an `ImagePolicy` selects the newest tag matching `semver: 1.x`, and an `ImageUpdateAutomation` commits the new tag into files that carry a marker comment such as `# {"$imagepolicy": "flux-system:orders-api:tag"}`. Use it for dev and let humans or pipelines promote onward. Where the pipeline already knows the version (it just built it), a plain CI job that commits the tag is simpler and easier to audit than polling a registry.

**What makes a promotion trustworthy:** the same artifact (tag or digest) in each folder; automated checks tied to each step (a smoke test, an analysis from lesson C15-L31); required reviewers on the production folder; and never rebuilding the image per environment.

### 4.9 Secrets in GitOps

Three families of solutions exist, and each answers "where does the real secret live?" differently.

| Approach | Where the secret lives | Git contains | Trade-off |
|---|---|---|---|
| **SOPS** (with age or a cloud KMS) | Encrypted in Git; decryption key in the cluster | Encrypted values, readable keys and structure | Diffs stay reviewable (only values are encrypted); you must protect and back up the decryption key; rotation means re-encrypting files |
| **Sealed Secrets** | Encrypted `SealedSecret` in Git; private key held by a controller in the cluster | Ciphertext only the target cluster's controller can open | Simple developer flow with `kubeseal`; ciphertext is cluster-bound, so a new cluster needs the old key or re-sealing |
| **External Secrets Operator (ESO)** | In an external store (cloud secret manager, Vault, OpenBao) | An `ExternalSecret` that names the store entry, never the value | No ciphertext in Git at all, rotation happens in the store; adds an external dependency and trust in the store's access policy |

Which to choose: a small team on one cluster with no secret manager gets the fastest start from SOPS or Sealed Secrets. An organisation that already has a cloud secret manager or Vault should prefer ESO so that secrets have one home, one audit log and one rotation process. Many teams combine them: ESO for application credentials, SOPS for the few bootstrap secrets (such as the token ESO itself needs). Lesson C15-L22 covered encryption of Secrets at rest in etcd; that protects the cluster's copy, not the Git copy.

**SOPS with age, step by step.** age is a small modern file-encryption tool with simple keys; SOPS encrypts the *values* of a YAML file and leaves the keys readable.

```bash
age-keygen -o age.agekey                      # private key file; the public key is printed and starts with "age1"
export AGE_PUB=$(age-keygen -y age.agekey)    # derive the public key later
sops --encrypt --age "$AGE_PUB" \
     --encrypted-regex '^(data|stringData)$' \
     secret.yaml > orders-db.enc.yaml
```

`--encrypted-regex` limits encryption to `data` and `stringData`, so the Secret's `metadata` stays plain and Kustomize and reviewers can still read the name and namespace. The result contains `ENC[AES256_GCM,...]` values and a `sops:` block listing the recipients. Commit `orders-db.enc.yaml`; never commit `age.agekey` or `secret.yaml`.

In the cluster the private key becomes a Secret that kustomize-controller reads:

```bash
kubectl -n flux-system create secret generic sops-age --from-file=age.agekey=age.agekey
```

The Kustomization of section 4.4 names it under `decryption.secretRef`. On every reconcile, kustomize-controller decrypts `*.enc.yaml` in memory and applies the plain Secret. Verify with `kubectl -n dev get secret orders-db -o jsonpath='{.data.password}' | base64 -d`. A `.sops.yaml` file at the repository root with `creation_rules` can store the recipients and regex so people just run `sops --encrypt --in-place file.yaml`.

**Operating it safely.** Keep the private key in a password manager or secret manager as well as in the cluster; losing it makes every encrypted file in Git unreadable. Use **several recipients** (an operator key plus the cluster key) so one person leaving does not strand the data. To rotate, generate a new key, add it as a recipient, re-encrypt (`sops updatekeys`), switch the cluster Secret, then remove the old recipient; and rotate the *secret values* too if the old key may have leaked, because old commits still hold values encrypted to the old key.

### 4.10 Argo CD and Flux compared

Both are CNCF graduated, both implement the four principles, and either is a defensible choice. The differences are in shape and philosophy.

| Topic | Argo CD | Flux |
|---|---|---|
| Shape | One application with API server, UI and CLI | Toolkit of controllers and CRDs, CLI and optional UIs |
| UI | Built-in web UI with a live resource tree; strong for visibility and for onboarding | No official dashboard; third-party or cloud-vendor UIs; observability through Prometheus and the CLI |
| Unit of deployment | `Application` (source, destination, sync policy) | `Kustomization` or `HelmRelease` plus a `source` object |
| Multi-tenancy | AppProjects (allowed repos, destinations, kinds) and Argo RBAC | Kubernetes-native: impersonated ServiceAccounts, namespaced objects, standard RBAC |
| Helm handling | Renders charts to manifests, then applies them itself; Helm release objects are not created, so `helm list` shows nothing | Runs real Helm releases in-cluster through helm-controller: `helm list` works, Helm hooks and rollback semantics are Helm's own |
| Multi-cluster | One central instance can manage many clusters (it holds their credentials) | Typically one Flux per cluster pulling its own path, or a hub using kubeconfig references; credentials stay local |
| Ordering | Sync waves and hooks inside one Application | `dependsOn` between Kustomizations and HelmReleases, health checks |
| Drift behaviour | Detect and show by default; `selfHeal` to revert | Reconciles back every interval by default; `suspend` to pause |
| Generating many apps | ApplicationSet generators | Kustomize overlays, `postBuild` variable substitution, or templating around Flux objects |
| Image automation | Argo CD Image Updater, a separate component | Built-in image reflector and automation controllers |
| Scale | Controller sharding for very large fleets | Controller scaling per cluster; each cluster reconciles independently |

**A practical way to choose.** If people want to *see* deployments, operate many clusters from one place and have a UI for non-experts, lean toward Argo CD. If the team prefers Kubernetes-native building blocks, real Helm releases, per-cluster autonomy and strong namespace-based tenancy, lean toward Flux. Both are fine for one team with a few environments, and moving between them later is mostly rewriting the wiring objects: the application manifests, charts and overlays are shared. Pick one per platform and avoid running both on the same objects.

## 5. Architecture and working principles

### 5.1 How a change flows through the controllers

1. You push a commit. **source-controller** polls the `GitRepository` every `interval`, sees a new revision, packages the repository content as an artifact (a tarball served inside the cluster over HTTP) and records the revision in the `GitRepository` status. `flux reconcile source git` triggers this immediately.
2. **kustomize-controller** watches that artifact. For each `Kustomization` whose `sourceRef` changed (and also on its own `interval`, to correct drift) it: downloads the artifact; waits for every `dependsOn` entry to be `Ready`; builds the `path` with Kustomize; decrypts SOPS files with the referenced key; performs a **server-side dry-run apply** to catch schema and API errors before changing anything; applies the objects; prunes inventory entries that disappeared; and, with `wait` or `healthChecks`, waits for readiness.
3. If the applied set contains a `HelmRelease`, **helm-controller** notices it, asks source-controller for the chart artifact, renders it with the merged values, and runs `helm install` or `helm upgrade` in-cluster, updating the HelmRelease status with the result.
4. Each controller updates `status.conditions` on its object. `Ready=True` means "the last attempt succeeded and what I manage is healthy (if I check)". `Ready=False` carries a **reason** and a **message** with the underlying error, and `Stalled` or `Reconciling` conditions describe retry state.

Two consequences: when something stops reconciling, *the last good state keeps running*, so the cluster looks healthy while Git has moved on; and every failure has a named owner. A path or dependency problem is the kustomize-controller's; a chart or values problem is the helm-controller's; a fetch problem is the source-controller's.

### 5.2 Dependencies and the CRD-ordering problem

A custom resource cannot be created before its CRD exists. If both sit in one Kustomization, kustomize-controller applies CRDs and Namespaces first, then the rest, so that works. But when CRDs and the resources that use them live in **different** Kustomizations (typical: platform installs a CRD, a team creates instances), you must say so with `dependsOn`:

```yaml
# infra-crds installs the CRD; infra-config creates ShopBanner objects and must wait for it
spec:
  dependsOn:
    - name: infra-crds
```

Get the direction wrong and you create a **deadlock**: `infra-config` fails its dry-run with a message like `no matches for kind "ShopBanner" in version "brewbase.example.com/v1"`, while `infra-crds`, if it depends on `infra-config`, waits for it forever. The lab seeds exactly this. Also remember that `dependsOn` only waits for *Ready*, so a dependency that is Ready but `wait: false` may not yet be healthy; use `wait: true` for dependencies others rely on.

The same ordering rule applies to controllers that install CRDs through a HelmRelease (cert-manager, Prometheus Operator, Gateway API implementations): put the HelmRelease in an earlier Kustomization, mark it `wait: true`, and make the Kustomization that creates `Certificate` or `ServiceMonitor` objects depend on it.

### 5.3 Where decryption sits

SOPS decryption happens inside kustomize-controller, at build time, using the private key in the Secret named by `decryption.secretRef` (key name ending in `.agekey` for age). The plain Secret exists only in memory and in the cluster API. Consequences:

- The key Secret is the one thing you must create *outside* GitOps (it cannot be in Git unencrypted). Treat it as a bootstrap step in your cluster-build runbook.
- If the key Secret is missing or wrong, **every Kustomization that decrypts fails**, even for files that are not encrypted, because decryption is configured per Kustomization. Objects already applied keep running.
- Only values are encrypted, so pull-request reviewers can see that a secret changed, and which keys, without seeing values.

### 5.4 Reading a failure: a short catalogue

| `flux get` message (shape) | Owner | What it means | First action |
|---|---|---|---|
| `kustomize build failed: ... no such file or directory` or `path not found` | kustomize-controller | The `path` does not exist in the fetched revision | Compare `spec.path` with the folders in Git; `flux logs --kind=Kustomization --name=...` |
| `dependency 'flux-system/x' is not ready` | kustomize-controller | A Kustomization this one depends on is not Ready | Fix the dependency first; check for cycles |
| `... dry-run failed ... no matches for kind` | kustomize-controller | CRD not installed yet, or wrong `apiVersion` | Order with `dependsOn`; `kubectl get crd` |
| `... failed to decrypt ... secret ... not found` or `no matching keys` | kustomize-controller | Missing or wrong SOPS key | `kubectl -n flux-system get secret sops-age`; check the `sops:` recipients |
| `Helm install failed ... values don't meet the specifications of the schema` | helm-controller | Wrong type or value | `kubectl describe helmrelease`; fix values in Git |
| `HelmChart ... not ready` / `unable to fetch chart` | source-controller | Chart path, version or repository wrong | `flux get sources chart -A` |
| `failed to checkout and determine revision` | source-controller | Git unreachable, wrong URL, branch or credentials | `flux get sources git`; test the URL from inside the cluster |

Work the layers in order: **source** (is the revision fetched?), **kustomization** (does it build and dry-run?), **helmrelease** (does the chart render and install?), **workload** (are Pods healthy? that is ordinary Kubernetes debugging, C15-L27).

## 6. Real-world engineering examples

These are illustrative scenarios, not claims about named companies.

**Example 1: a promotion gone wrong in the branch model.** A team that promotes by merging `staging` into `production` discovers, on the day of a hotfix, that `production` contains three commits for features nobody approved. They revert, hotfix the branch, and spend a day reconciling branches. Moving to folders on one branch, a hotfix is a one-line change in `apps/production`, and the history shows precisely which tags each environment ran.

**Example 2: the lost key.** A platform engineer rebuilds a cluster after a disaster test. Flux comes up from Git within minutes, and every namespace that uses SOPS secrets fails with a decryption error. The age private key was only in the old cluster. The postmortem adds the key to the team's secret manager, adds a second recipient, and a line to the cluster-rebuild runbook: *step 3, create `sops-age`*. (C15-L35 returns to this when it separates what Git restores from what it does not.)

**Example 3: a platform team using ESO.** A bank-style organisation requires that application secrets live only in its secret manager with audited access. Git holds `ExternalSecret` objects naming paths; no ciphertext exists in any repository, and rotation happens in the manager. SOPS is used for exactly one secret, the credential that lets the operator read the manager.

**Example 4: a failed upgrade held by `dependsOn`.** A new cert-manager version fails its HelmRelease upgrade. Because the Kustomization that creates `Certificate` objects depends on the cert-manager one, Flux stops applying new certificates instead of creating objects against a broken controller. Helm rolls the release back (`upgrade.remediation.strategy: rollback`), and the alert in notification-controller tells the on-call channel.

## 7. Technical demonstration

Commands are for **Linux with Docker Engine** and mirror `setup.sh` and `solution.sh`. Outputs show shape only.

**Step 1: install the CLI tools at pinned versions.**

```bash
curl -fsSL https://github.com/fluxcd/flux2/releases/download/v2.10.0/flux_2.10.0_linux_amd64.tar.gz | tar -xz flux
flux --version
```

**Step 2: check the cluster and bootstrap.** The Git URL must work from your shell and from Pods, so the lab uses the kind node's container IP and a NodePort.

```bash
flux check --pre
flux bootstrap git --url=http://172.18.0.2:30080/fleet.git --branch=main --path=clusters/lab \
  --interval=30s --token-auth --username=lab --password=lab --allow-insecure-http=true --silent
flux get sources git
```

```text
NAME         REVISION          SUSPENDED   READY   MESSAGE
flux-system  main@sha1:...     False       True    stored artifact for revision 'main@sha1:...'
```

`--allow-insecure-http` exists because the lab server speaks plain HTTP; never use it for a real repository. The IP is illustrative; `docker inspect c15-flux-control-plane` shows yours.

**Step 3: add structure through Git** (clone the repository, add `infrastructure/`, `apps/` and `clusters/lab/*.yaml`, commit and push). Within a minute:

```bash
flux get kustomizations
```

```text
NAME          REVISION        SUSPENDED   READY   MESSAGE
apps-dev      main@sha1:...   False       True    Applied revision: main@sha1:...
apps-staging  main@sha1:...   False       True    Applied revision: main@sha1:...
flux-system   main@sha1:...   False       True    Applied revision: main@sha1:...
infra-config  main@sha1:...   False       True    Applied revision: main@sha1:...
infra-crds    main@sha1:...   False       True    Applied revision: main@sha1:...
```

**Step 4: encrypt a secret.**

```bash
age-keygen -o age.agekey
sops --encrypt --age "$(age-keygen -y age.agekey)" --encrypted-regex '^(data|stringData)$' secret.yaml > apps/dev/orders-db.enc.yaml
head -12 apps/dev/orders-db.enc.yaml
```

```text
apiVersion: v1
kind: Secret
metadata:
    name: orders-db
    namespace: dev
type: Opaque
stringData:
    password: ENC[AES256_GCM,data:...,iv:...,tag:...,type:str]
sops:
    age:
        - recipient: age1...
```

**Step 5: promote by pull request.** Change `image.tag` in `apps/staging/release.yaml` from `1.26-alpine` to `1.27-alpine` on a branch, open a pull request (the lab's server has no review UI, so the branch merge stands in for it), merge, then `flux reconcile source git flux-system` and `flux get helmreleases -A`. Check the result with `kubectl -n staging get deployment web -o jsonpath='{.spec.template.spec.containers[0].image}'`.

**Step 6: diagnose.** The lab's setup script injects four faults. A typical investigation:

```bash
flux get kustomizations                                  # which are Ready=False, and the message
flux events --for Kustomization/infra-config             # last events
flux logs --kind=Kustomization --name=infra-config --since=10m
kubectl -n staging describe helmrelease web              # Helm's own error
kubectl -n flux-system get secret sops-age               # is the key there?
```

## 8. Hands-on lab

**Lab C15-LAB30: Break the cluster: Flux will not reconcile** (`labs/LAB30_Break_The_Cluster_Flux_Will_Not_Reconcile/`, tier `local-k8s`, free, 75 to 100 minutes, broken start).

`setup.sh` creates the kind cluster and in-cluster Git server, bootstraps Flux, commits a healthy baseline with a SOPS-encrypted secret and two HelmReleases, then pushes a "tidy-up" commit and deletes the decryption key. Four faults result: a wrong Kustomization path, a CRD ordering deadlock, a missing decryption key and a HelmRelease values error. You restore reconciliation using `flux` CLI evidence. Validation: every Kustomization and HelmRelease is Ready, the SOPS secret is decrypted in-cluster, and staging has two replicas. `check.sh` fails after setup and passes after `solution.sh`. Automation level: `full` (Ubuntu 24.04 with Docker, native Linux).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Nothing changes after a push | Polling interval, wrong branch, or a suspended object | `flux reconcile source git ...`; `flux get kustomizations` shows `SUSPENDED` |
| Everything `Ready` but a new value is not live | The path does not include the file you changed, or the kustomization.yaml in the path omits it | `flux tree kustomization <name>`; check `resources:` |
| Prune deleted something it should not | `prune: true` with a path change that dropped objects | Preview with `flux diff`; keep stateful objects in a separate Kustomization with `prune: false` or label them `kustomize.toolkit.fluxcd.io/prune: disabled` |
| `dependency not ready` forever | Cycle or a dependency that cannot succeed | Draw the `dependsOn` graph; fix the leaf failure first |
| HelmRelease flaps between install and rollback | Remediation retries on a permanently broken chart | Fix the chart; use `flux suspend helmrelease` while you work |
| Decryption error after a cluster rebuild | The age key was not re-created | Restore `sops-age` from the secret manager |
| Secret value committed in plain text | Encrypted the wrong file, or committed `secret.yaml` | Rotate the secret value (history keeps the old one); add `*.yaml` guards and a pre-commit hook such as a secret scanner (C21) |
| `flux bootstrap` hangs or fails against a private server | Credentials or `--allow-insecure-http` | Check `--token-auth`, username and password; read the CLI's error |

## 10. Best practices

- Environments are **folders on one branch**; promote by changing a version, never by merging branches.
- Promote an **immutable** artifact (a tag you never overwrite, or a digest); never rebuild for each environment.
- Give CODEOWNERS or required reviewers to `apps/production` and `clusters/`.
- Keep each Kustomization small and focused (infrastructure, add-ons, one per application group) so failures are isolated and `dependsOn` is meaningful. Make shared dependencies `wait: true`.
- Use `healthChecks` or `wait` so Ready means *working*, not only *applied*.
- Encrypt with **multiple recipients**; store the private key in two places; rehearse rebuilding the key Secret.
- Put alerts on `Ready=False` for more than a few intervals (notification-controller `Alert`, or Prometheus metrics from the controllers).
- Use Flux's `serviceAccountName` impersonation for team Kustomizations so a tenant cannot apply cluster-scoped objects.
- Pin Flux itself: upgrade by a pull request that changes the bootstrap manifests, and read the release notes (2.10 changed default RBAC for `serviceaccounts/token` and moved notification APIs to `v1`).

## 11. Knowledge check

1. Which Flux controller owns each of these failures: (a) Git URL unreachable, (b) `dependsOn` never satisfied, (c) Helm schema validation error?
2. A Kustomization has `Ready=True` but `wait: false`. What does Ready actually promise?
3. Why is an environment branch model a poor way to promote? Give two concrete failures.
4. Write the Flux resource (or describe it) that makes `apps-dev` run only after `infra-config` is healthy.
5. You encrypted `secret.yaml` with SOPS and age. Which files may be committed: `secret.yaml`, `orders-db.enc.yaml`, `age.agekey`? Where does the private key go in the cluster, and who reads it?
6. Scenario: after rebuilding the cluster, every Kustomization that uses SOPS fails, but none of the YAML in Git changed. What happened and what do you do?
7. Compare Sealed Secrets and External Secrets Operator on where the secret value lives.
8. Predict: a CRD sits in `infrastructure/crds` and a custom resource in `infrastructure/config`, and `infra-crds` has `dependsOn: infra-config`. What do `flux get kustomizations` lines say for each?
9. What does `flux reconcile kustomization apps-dev --with-source` do that `flux reconcile kustomization apps-dev` does not?
10. State two differences between how Flux and Argo CD handle Helm charts.
11. Which would you recommend to a six-person team running two clusters, who want a visible UI for product managers? Give reasons and one risk of your choice.
12. After the Weaveworks shutdown, what is the status of Flux, and which Weaveworks product is archived?

Answers are in `exercises/L30_answers.md`.

## 12. Practical assignment

**Brief.** Extend the repository from the lab (after you have repaired it) into a production-ready promotion setup.

1. Add `apps/production` with a HelmRelease `web` (3 replicas, tag `1.26-alpine`) and a Kustomization `apps-production` in `clusters/lab/apps.yaml` that depends on `apps-staging`, uses `wait: true`, and decrypts with `sops-age`.
2. Add a second SOPS-encrypted secret `payments-key` in the production namespace, encrypted for **two** age recipients (generate a second key). Prove that either private key alone can decrypt it with `sops --decrypt`.
3. Perform a promotion by pull-request style change: update production's tag to match staging (`1.27-alpine`) in a branch, merge, and show `flux get helmreleases -A` and `git log --oneline -- apps/production`.
4. Seed and fix one new fault of your choice (for example a wrong `sourceRef` name), capturing the `flux get` message, the `flux logs` line that explained it, and the fix commit.
5. Write a half-page "Argo CD or Flux?" recommendation for a team of your choosing, using at least four rows of the comparison table.

**Acceptance criteria**

- All Kustomizations and HelmReleases are Ready, including `apps-production` with 3 ready replicas.
- `payments-key.enc.yaml` lists two age recipients in its `sops:` block and no plain-text value appears in the repository (`git grep` for the password finds nothing).
- The promotion is visible as a single reviewable change to `apps/production` with the same tag as staging.
- The fault write-up quotes the actual message from the Flux CLI and the fix commit hash.
- The recommendation names a risk of the chosen tool.

Hints: `exercises/L30_hints.md`. Reference solution: `exercises/L30_solution.md`.

## 13. Lesson summary

- Flux is a CNCF graduated toolkit of controllers (source, kustomize, helm, notification, image automation) that continues after Weaveworks' 2024 shutdown; the CLI and `status.conditions` are your instruments.
- `GitRepository`, `OCIRepository` and `HelmRepository` fetch; `Kustomization` and `HelmRelease` apply; `dependsOn`, `wait` and `healthChecks` order and verify.
- `flux bootstrap git` works against any Git server and puts Flux's own manifests under Git control.
- Use folders per environment on one branch; promote an immutable version by a reviewed change; avoid environment branches.
- SOPS with age keeps values encrypted in Git and the key in the cluster; Sealed Secrets and ESO are alternatives with different homes for the secret.
- Diagnose by layer: source, kustomization, helmrelease, workload; read `Ready` messages, `flux events` and `flux logs`.
- Argo CD and Flux differ in UI, tenancy model, Helm handling and multi-cluster shape; choose by team needs, not by fashion.

## 14. Further learning

Optional, free resources:

- **Flux documentation** (Flux project, CNCF graduated): https://fluxcd.io/flux/ . Start with "Core Concepts" and the monorepo guide.
- **OpenGitOps principles** (OpenGitOps, CNCF): https://opengitops.dev/ . The vendor-neutral definition both tools implement.
- **Argo CD documentation** (Argo Project, CNCF graduated): https://argo-cd.readthedocs.io/en/stable/ . For the comparison, read about ApplicationSets and RBAC.

---
id: C15-L16
course: C15
module: C15-M5
title: Kustomize - bases, overlays and components
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C15-L08]
environment: local-k8s
cost: "Free. A single-node kind cluster and the Kustomize built into kubectl."
tools: ["kind v0.33.0", "kubectl (built-in Kustomize)", "kubectl diff -k", "optionally the standalone kustomize CLI"]
diagrams: [C15-D13]
labs: [C15-LAB16]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Kustomize - bases, overlays and components

## 1. Lesson introduction

Brewbase runs in three environments. In dev, every service has one replica and uses small resource requests. In staging it has two replicas and the next image tag. In prod it has three replicas, real resource requests, a PodDisruptionBudget and quieter logging. The first attempt at managing this is copying the YAML three times. Within a month the copies drift: someone fixes a probe in prod and forgets dev, a new environment variable exists in two of three places, and nobody can say what actually differs between staging and prod without a long `diff`.

**Kustomize** solves this by **patching instead of templating**. You keep one plain, valid set of manifests (the **base**) and describe each environment as an **overlay** that says only what changes: the namespace, replica counts, image tags, config values, a few patches. The tool combines them into complete YAML you can read, diff and apply. It is built into `kubectl` (`kubectl kustomize`, `kubectl apply -k`, `kubectl diff -k`), so there is nothing to install and no template language to learn.

In this lesson you restructure Brewbase's manifests into a base with `dev`, `staging` and `prod` overlays, change images, replicas, labels and configuration, use strategic-merge and JSON 6902 patches, add an optional PodDisruptionBudget with a **component**, and check every change with `kubectl kustomize` and `kubectl diff -k` before applying it.

**The problem this lesson solves:** one set of manifests for many environments, with differences that are small, explicit and reviewable.

## 2. Prerequisites

- [C15-L08](L08_Jobs_CronJobs_And_DaemonSets.md) and the workload lessons before it: Deployments, Services, ConfigMaps, labels and selectors.
- Comfort reading Kubernetes YAML and applying it with `kubectl apply -f`.
- A kind cluster (C15-L01).

**Self-check:**

1. Which fields of a Deployment can you not change after creation? (`spec.selector`, among others.)
2. What does `kubectl apply -f dir/` do with every file in `dir`? (Applies each manifest.)
3. What is a strategic-merge patch conceptually? (A partial manifest merged onto an object by keys such as container name.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Structure manifests as a base with `dev`, `staging` and `prod` overlays using `kustomization.yaml`.
2. Change images, replicas, labels and configuration per environment with generators, transformers and patches.
3. Apply strategic-merge and JSON 6902 patches and reuse optional features with components.
4. Render and diff overlays before applying them with `kubectl kustomize` and `kubectl diff -k`.

## 4. Conceptual explanation

### 4.1 The idea: base, overlay, rendered output

A **kustomization** is a directory with a file named `kustomization.yaml`. The file lists what to include (`resources`) and what to change. Running `kubectl kustomize <dir>` reads it, loads the resources, applies the changes and prints the **final YAML** to standard output. Nothing is sent to the cluster. `kubectl apply -k <dir>` renders and applies in one step.

A **base** is a kustomization whose resources are your normal manifests. An **overlay** is a kustomization that lists a base (or another overlay) as a resource and adds changes:

```text
brewbase/
  base/
    kustomization.yaml
    web.yaml
    orders-api.yaml
    inventory-api.yaml
  components/
    pdb/
      kustomization.yaml        # kind: Component
      pdb.yaml
  overlays/
    dev/kustomization.yaml
    staging/kustomization.yaml
    prod/kustomization.yaml
```

The base is valid on its own: you can `kubectl apply -k base`. That is a good property: base manifests stay readable and testable, and every overlay is small. The diagram shows the layers.

```mermaid
%% C15-D13 Kustomize base overlays and components
%% Used in: C15-L16. Alt text: A base directory with plain manifests and a kustomization feeds three overlays, dev, staging and prod; the prod overlay also includes an optional pdb component; each overlay applies namespace, replicas, image, patch and generator changes and kubectl kustomize renders one complete set of manifests that kubectl apply sends to the cluster.
flowchart LR
    subgraph base["base/ (plain manifests, valid on their own)"]
        b1["web.yaml, orders.yaml, inventory.yaml"]
        b2["kustomization.yaml: resources, configMapGenerator, labels"]
    end
    subgraph comp["components/pdb/ (optional feature)"]
        c1["kind: Component: adds a PodDisruptionBudget"]
    end
    subgraph dev["overlays/dev"]
        d1["namespace brewbase-dev, replicas 1"]
    end
    subgraph stg["overlays/staging"]
        s1["namespace brewbase-staging, replicas 2, new image tag"]
    end
    subgraph prod["overlays/prod"]
        p1["namespace brewbase-prod, replicas 3, resources patch, JSON 6902 patch, ConfigMap merge"]
    end
    base --> dev
    base --> stg
    base --> prod
    comp -.->|"components: ../../components/pdb"| prod
    dev --> r["kubectl kustomize: rendered YAML for one environment"]
    stg --> r
    prod --> r
    r --> a["kubectl diff -k, then kubectl apply -k"]
    a --> cl["Cluster: one namespace per environment"]
```

*Figure C15-D13: one base, three overlays, an optional component, one rendering step before apply.*

1. The base holds plain manifests and a `kustomization.yaml` that lists them.
2. Each overlay's `kustomization.yaml` names the base in `resources`.
3. The overlay sets environment-specific fields (namespace, replicas, image tags) with built-in transformers.
4. Patches change anything the transformers cannot, selecting the target object by name, kind or label.
5. A component is an optional bundle of resources and patches that an overlay opts into (here, the PodDisruptionBudget for prod).
6. `kubectl kustomize` renders the overlay to complete YAML, `kubectl diff -k` compares it to the cluster, and `kubectl apply -k` applies it.

*Alt text: A base feeds dev, staging and prod overlays; an optional pdb component feeds prod; each overlay is rendered by kubectl kustomize, diffed and applied to a namespace per environment.*

### 4.2 `kustomization.yaml`: the common fields

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: brewbase-prod
namePrefix: ""
resources:
  - ../../base
labels:
  - pairs: {environment: prod}
    includeSelectors: false
images:
  - name: hashicorp/http-echo
    newTag: "1.0"
replicas:
  - name: web
    count: 3
```

- **`resources`**: files or directories (bases, overlays) to include. A directory must contain its own `kustomization.yaml`.
- **`namespace`**: sets `metadata.namespace` on every namespaced resource (and fixes references that Kustomize knows about, such as a ServiceAccount subject). The namespace object itself is not created; add a `Namespace` resource, or create it yourself.
- **`namePrefix` / `nameSuffix`**: prepend or append to every resource name; references (a Deployment's ConfigMap, a Service's selector is not a name reference but a label) are updated where Kustomize knows how.
- **`labels`**: adds labels to all resources. With `includeSelectors: true` the labels are also added to selectors and pod templates. **Be careful:** adding a label to a Deployment's `spec.selector` changes an *immutable* field, and `kubectl apply` will fail on an existing Deployment. The default for the `labels` field is `includeSelectors: false`, which is the safe choice. (The older `commonLabels` field always touched selectors and is deprecated for exactly this reason; `commonAnnotations` adds annotations.)
- **`images`**: rewrites image names and tags (and digests) in any container spec, without patching: `name` is the image to match, `newName` and `newTag` the replacements. One line per image per environment is the usual way to promote a release.
- **`replicas`**: sets the replica count of a named Deployment or StatefulSet.

### 4.3 Generators and the hash suffix

A ConfigMap normally lives in a manifest. With a **generator** Kustomize builds it from values:

```yaml
configMapGenerator:
  - name: brewbase-config
    literals:
      - LOG_LEVEL=info
      - MENU_SIZE=small
secretGenerator:
  - name: brewbase-db
    literals:
      - password=labonly
```

The generated object is named with a **content hash**: `brewbase-config-5k8d2m6f7h` (the suffix differs with the content). Kustomize rewrites every reference to the name in the same kustomization (an `envFrom` or a volume in a Deployment), so the Deployment points at the hashed name. The consequence is the main reason to use generators: **changing a config value changes the name, which changes the Deployment's pod template, which triggers a rollout**. With a hand-written ConfigMap, editing the data does nothing to running pods until someone restarts them. Old ConfigMaps are not deleted by `kubectl apply`; prune them with `kubectl apply -k --prune` and labels, or let GitOps tooling prune (C15-L29).

An overlay can **merge** into a base's generator by using the same name with `behavior: merge` (add or override keys) or `behavior: replace` (replace the whole object):

```yaml
configMapGenerator:
  - name: brewbase-config
    behavior: merge
    literals:
      - LOG_LEVEL=warn
```

Set `generatorOptions: {disableNameSuffixHash: true}` when you need a stable name (for example a ConfigMap that something outside the kustomization refers to), and accept that config changes then do not trigger rollouts by themselves.

**Secrets.** `secretGenerator` literals put the secret value into a file in Git: acceptable for labs, wrong for real credentials. Use external secret mechanisms (C15-L22, C15-L30: Sealed Secrets, SOPS, External Secrets) and keep only references in the repository.

### 4.4 Patches: strategic merge versus JSON 6902

Transformers cover common changes. For everything else you use **patches**. Both kinds go in the `patches:` field; the older `patchesStrategicMerge` and `patchesJson6902` fields are deprecated in favour of it.

**Strategic merge patch.** A partial manifest. Kustomize finds the object by `apiVersion`, `kind` and `metadata.name`, and merges your fields in, using list *merge keys* (a container list is merged by container `name`, so you need only the container you change):

```yaml
patches:
  - path: resources-prod.yaml          # or an inline `patch: |-` string
```

```yaml
# resources-prod.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders-api
spec:
  template:
    spec:
      containers:
        - name: api
          resources:
            requests: {cpu: 200m, memory: 128Mi}
            limits: {memory: 256Mi}
```

Everything not mentioned stays as in the base. This is the right tool for "add or change a few fields". To delete a field set it to `null`; to delete a list element use the `$patch: delete` directive.

**JSON 6902 patch.** A list of explicit operations (`add`, `replace`, `remove`, `copy`, `move`, `test`) on JSON paths, with a **target** because the patch itself does not name the object:

```yaml
patches:
  - target:
      kind: Deployment
      name: orders-api
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/args/1
        value: -text=orders-prod
      - op: add
        path: /metadata/annotations/team
        value: orders
```

The path `/containers/0/args/1` uses **positional indexes**, which is the weakness: if the base reorders the list, the patch silently changes the wrong element or fails. Use JSON 6902 when you must edit a specific list index, remove a list entry or change a field that strategic merge cannot express (for example, a CRD with no merge keys). Use strategic merge otherwise.

**Targets.** In a patch with a `target` you can select by `group`, `version`, `kind`, `name`, `namespace` (regular expressions are allowed in names), `labelSelector` and `annotationSelector`, so one patch can change every Deployment with a given label.

### 4.5 Components

An overlay is a *complete variant*; a **component** is an *optional feature* that several overlays can pick up independently. It is a directory with a `kustomization.yaml` of `kind: Component` (`apiVersion: kustomize.config.k8s.io/v1alpha1`) containing resources and patches:

```yaml
# components/pdb/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1alpha1
kind: Component
resources:
  - pdb.yaml
```

An overlay opts in with:

```yaml
components:
  - ../../components/pdb
```

Typical components: a debug sidecar added to selected Deployments, an HPA, a PodDisruptionBudget, a network policy set, monitoring annotations. Overlays are a tree (one parent); components are mixins, so "prod plus HPA plus PDB, staging plus HPA only" is possible without duplicating anything.

### 4.6 Rendering and diffing before you apply

```bash
kubectl kustomize overlays/prod               # print the final YAML; nothing is applied
kubectl kustomize overlays/prod | kubectl apply --dry-run=server -f -   # validate against the API server
kubectl diff -k overlays/prod                 # what would change in the cluster?
kubectl apply -k overlays/prod
```

`kubectl diff` exits **0** when there is no difference, **1** when there are differences, and above 1 when it failed, so it works as a pipeline gate. After a successful apply, `kubectl diff -k` must be empty; if it is not, something else changes the objects (a controller, an admission webhook, or a field Kustomize and the live object treat differently), and that is worth understanding before you trust the overlay. To compare two *environments*, diff their renderings: `diff <(kubectl kustomize overlays/staging) <(kubectl kustomize overlays/prod)` shows exactly where they differ, which is the audit you could not do with copied YAML.

**Versions.** `kubectl` embeds a copy of Kustomize; `kubectl version` prints its "Kustomize Version". The embedded copy can lag behind the standalone `kustomize` CLI, so a newer feature may work with `kustomize build` and not with `kubectl kustomize`. Pick one for your pipelines and pin its version; for this course the kubectl-embedded Kustomize is enough.

### 4.7 Kustomize or Helm?

| | Kustomize | Helm (C15-L17 to L19) |
|---|---|---|
| Model | Patch plain YAML | Template YAML with values |
| Base stays valid YAML | Yes | No (templates) |
| Parameterisation | Only what patches and transformers can reach | Anything you template |
| Packaging and distribution | Git directories | Versioned chart archives, OCI registries, dependencies |
| Release tracking, rollback | None (apply only; GitOps adds it) | Releases with history and rollback |
| Best for | Your own apps across environments; last-mile changes | Third-party software and reusable packages |

They combine well: install a third-party chart with Helm, or render it with `helm template`, and apply a Kustomize overlay on top for your last-mile changes. Argo CD and Flux (C15-L29, L30) support both natively. A rule of thumb that works: **Kustomize for your own services, Helm for software you consume**, and Helm for your own services when you must publish them as a versioned package for other teams.

## 5. Architecture and working principles

### 5.1 What Kustomize does internally

Rendering is a pipeline that runs entirely on your machine:

1. **Load** the resources named in `resources` (files, and for directories their own `kustomization.yaml`, recursively), plus components.
2. **Generate** ConfigMaps and Secrets and add them to the set, computing their hash suffixes.
3. **Apply patches** in the order listed, each selecting its targets in the *current* set of objects.
4. **Apply transformers**: namespace, name prefix and suffix, labels, annotations, images, replicas. Kustomize knows which fields hold names, selectors and image references for core kinds, and updates references accordingly (a Deployment's ConfigMap name, a Service account name).
5. **Emit** the resulting objects as one multi-document YAML stream, sorted in an order that applies cleanly (namespaces and CRDs first).

Because the output is plain YAML, you can inspect, diff, lint (`kubeconform`) and apply it with any tool. Kustomize does not talk to the cluster, and it does not know about Helm releases, rollbacks or history: that is `kubectl` and, later, GitOps.

### 5.2 Why the order of fields in the overlay does not matter, but the order of patches does

In `kustomization.yaml`, the fields describe a set of *what to do*; Kustomize applies them in its own fixed order (generators, patches, then transformers). Within `patches`, entries apply in the order you list them, and later patches see the results of earlier ones. If one patch renames a Deployment and a later patch targets the old name, the later one finds nothing: keep patches independent of each other.

### 5.3 Overlay-of-overlay

An overlay may name another overlay as a resource (`../staging`) to reuse its changes, which is legitimate for "prod is staging plus these differences" but creates coupling: a change to staging then changes prod. Prefer overlays that all point at the base directly, and share optional features with components.

### 5.4 Where patches go wrong

| Failure | Cause | Remedy |
|---|---|---|
| `no matches for Id Deployment.v1.apps/orders-api` | Patch names an object that is not in the set (a name change by `namePrefix`, a typo) | Check the rendered output of the base; patches match the name **before** the prefix is applied |
| `conflict: add operation does not apply: doc is missing path` | JSON 6902 `add` to a path whose parent does not exist | Add the parent first or use strategic merge |
| Patch applied to the wrong container | Positional index or an unnamed list | Strategic merge by container `name` |
| `field is immutable` on apply | A `labels` entry with `includeSelectors: true` changed a selector | Use `includeSelectors: false` or recreate the Deployment deliberately |
| ConfigMap name still has an old hash in a Deployment | Reference is in a field Kustomize does not know (a CRD) | Add a `configurations` entry (name reference config), or disable the suffix |
| Rollout does not happen after changing config | `disableNameSuffixHash: true` or a hand-written ConfigMap | Use a generator with the hash, or annotate the pod template with the config checksum |

## 6. Real-world engineering examples

**Promotion by one line.** The Brewbase pipeline builds `orders-api:1.8.3` and opens a pull request that changes one line in `overlays/staging/kustomization.yaml`: `images: ... newTag: "1.8.3"`. The diff is exactly one line, reviewers see exactly what moves, and after a soak period the same change goes into `overlays/prod`. Rollback is `git revert`.

**The drift audit.** Before an audit, an engineer runs `diff <(kubectl kustomize overlays/staging) <(kubectl kustomize overlays/prod)`. The output lists replicas, images, a resource patch and the PDB, and nothing else, which is the proof that the environments differ only where intended.

**The label that broke a deploy.** A team adds `commonLabels: {team: orders}` to a base. The next apply to a live cluster fails with an immutable selector error on every Deployment, because the label was added to the selectors too. The fix is the `labels` field with `includeSelectors: false`, and a pre-merge `kubectl diff -k` in the pipeline.

**The silent config.** A developer edits a hand-written ConfigMap and expects the service to pick up `LOG_LEVEL=debug`; the pods still log at info. Moving to `configMapGenerator` makes every config change a rollout, which is what they actually wanted.

## 7. Technical demonstration

All commands run on Linux with `kubectl` (the lab cluster is `c15-lab16`). Outputs vary by version; shapes only.

### 7.1 A base

```yaml
# base/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - web.yaml
  - orders-api.yaml
  - inventory-api.yaml
labels:
  - pairs: {app.kubernetes.io/part-of: brewbase}
    includeSelectors: false
configMapGenerator:
  - name: brewbase-config
    literals:
      - LOG_LEVEL=info
      - MENU_SIZE=small
```

Each of the three files holds a Deployment (one replica, `hashicorp/http-echo` image, `envFrom` the generated ConfigMap, a readiness probe) and a Service. Render it:

```bash
kubectl kustomize base | head -40
kubectl kustomize base | grep -E "^kind|^  name|configMapRef" | head
```

You see the Deployments and Services, and a `ConfigMap` named `brewbase-config-<hash>`, and the Deployments' `configMapRef` using the same hashed name.

### 7.2 An overlay for prod

```yaml
# overlays/prod/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: brewbase-prod
resources:
  - ../../base
components:
  - ../../components/pdb
images:
  - name: hashicorp/http-echo
    newTag: "1.0"
replicas:
  - {name: web, count: 3}
  - {name: orders-api, count: 3}
  - {name: inventory-api, count: 2}
labels:
  - pairs: {environment: prod}
    includeSelectors: false
configMapGenerator:
  - name: brewbase-config
    behavior: merge
    literals: [LOG_LEVEL=warn]
patches:
  - path: resources-prod.yaml
  - target: {kind: Deployment, name: orders-api}
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/args/1
        value: -text=orders-prod
```

```bash
kubectl kustomize overlays/prod | grep -E "namespace:|replicas:|image:|LOG_LEVEL|kind: PodDisruptionBudget"
```

Expect `brewbase-prod` on every resource, replicas 3, 3 and 2, the tag `1.0`, `LOG_LEVEL: warn` and a PodDisruptionBudget (from the component). The dev overlay has none of the PDB and uses one replica each.

### 7.3 Diff, apply, diff again

```bash
kubectl create namespace brewbase-prod
kubectl diff -k overlays/prod ; echo "exit code $?"     # 1: everything is new
kubectl apply -k overlays/prod
kubectl diff -k overlays/prod ; echo "exit code $?"     # 0: the cluster matches the overlay
```

Change a value (`LOG_LEVEL=error` in the prod generator) and run `kubectl diff -k` again: it shows a **new ConfigMap name** and Deployments whose `envFrom` changed, which is the rollout trigger in plain sight. Apply, and watch `kubectl -n brewbase-prod rollout status deployment/orders-api`.

### 7.4 Comparing environments

```bash
diff <(kubectl kustomize overlays/dev) <(kubectl kustomize overlays/prod)
```

The output is the complete, reviewable list of differences. If something appears that you did not intend (a different probe, a different port), the overlay is doing too much or the base is inconsistent.

## 8. Hands-on lab

**C15-LAB16: Brewbase in three environments with Kustomize** (local-k8s, free, 75-90 minutes). Folder: `labs/LAB16_Brewbase_In_Three_Environments_With_Kustomize/`. `setup.sh` creates a kind cluster and gives you flat manifests (`~/c15-lab16/plain/`, the three Brewbase stand-in services). You convert them into `~/c15-lab16/kustomize/` with a base, dev, staging and prod overlays and a prod-only PodDisruptionBudget component, render all three, deploy dev and prod to separate namespaces, and show that `kubectl diff -k` is empty after apply and that the overlays differ only where intended. The scripts were written without Docker or kubectl and not run; in particular the Kustomize rendering was not executed during authoring. **SIM-K8S** simulations on the website will let you practise rendering without a cluster.

## 9. Common mistakes and troubleshooting

| Mistake | Effect | Remedy |
|---|---|---|
| Copying manifests per environment | Drift | Base plus overlays |
| `commonLabels` or `includeSelectors: true` on live Deployments | Immutable selector error | `labels` with `includeSelectors: false` |
| JSON 6902 patch with positional index on an unstable list | Wrong element patched | Strategic merge by name |
| Overlay chains (prod includes staging) | Coupled environments | All overlays on the base; components for sharing |
| Hand-written ConfigMap, no rollout on change | Stale config | `configMapGenerator` |
| Real secrets in `secretGenerator` | Credentials in Git | External secret tooling |
| Applying without diffing | Surprises | `kubectl diff -k` in every pipeline |
| Forgetting that `namespace:` does not create the namespace | `namespaces not found` | Create it or add a Namespace resource |
| Assuming the standalone CLI and `kubectl kustomize` behave identically | Features missing | Pin one, check `kubectl version` |

## 10. Best practices

- Keep the base valid and minimal; put only environment differences in overlays.
- Prefer `images`, `replicas` and `namespace` transformers over patches whenever they can express the change.
- Use strategic merge patches; use JSON 6902 only for list indexes and removals.
- Use components for optional features instead of overlay chains.
- Use generators for config so changes roll out; keep real secrets out of Git.
- Gate pull requests with `kubectl kustomize` (does it render?), `kubeconform` or `--dry-run=server` (is it valid?), and `kubectl diff -k` (what changes?).
- Promote by changing image tags in overlays through pull requests; roll back with `git revert`.
- Pin the Kustomize version used by CI and by developers.
- Keep directory layout conventional: `base/`, `overlays/<env>/`, `components/`.

## 11. Knowledge check

1. What does `kubectl kustomize overlays/prod` do, and what does it not do?
2. Why is it useful that the base is valid on its own?
3. A `configMapGenerator` creates `brewbase-config`. What is the name in the cluster, and why does changing a literal trigger a rollout?
4. Show the overlay lines that set the `orders-api` replica count to 3 and the image tag for `hashicorp/http-echo` to `1.0`.
5. When would you choose a JSON 6902 patch over a strategic merge patch, and what is its main risk?
6. What goes wrong if you add `commonLabels` to a base for Deployments that already run, and what is the safe alternative?
7. (Read the YAML) A prod overlay lists `components: [../../components/pdb]`. What does the rendered prod output contain that dev lacks, and how would you prove the difference with one command?
8. What do the exit codes 0, 1 and 2 of `kubectl diff -k` mean, and how do you use them in a pipeline?
9. After `kubectl apply -k overlays/prod`, `kubectl diff -k overlays/prod` still shows changes. Name two possible reasons.
10. Give two reasons to choose Helm instead of Kustomize and two reasons for the opposite, and explain how both can be used together.
11. Why does `namespace: brewbase-prod` in an overlay not create the namespace?

Answers: `exercises/L16_answers.md`.

## 12. Practical assignment

**Scenario.** The Brewbase team keeps three copies of its manifests. You are asked to replace them with one base and overlays and prove the environments differ only as intended.

**Task.** Complete C15-LAB16. Create `~/c15-lab16/kustomize/` with `base/`, `components/pdb/` and `overlays/{dev,staging,prod}/` such that: dev has 1 replica per service in namespace `brewbase-dev`; staging has 2 replicas, image tag `1.0` and namespace `brewbase-staging`; prod has 3, 3 and 2 replicas, image tag `1.0`, `LOG_LEVEL=warn`, resource requests on `orders-api` by strategic merge, `orders-api` arg changed by a JSON 6902 patch, a PodDisruptionBudget from the component, and namespace `brewbase-prod`. Deploy dev and prod. Save `differences.txt` (the diff of the rendered dev and prod) and a note explaining each difference.

**Acceptance criteria** (`check.sh`): all three overlays render; dev and prod are applied and their Deployments Available; `kubectl diff -k` is empty (exit 0) for dev and prod; prod has a PodDisruptionBudget and dev does not; replica counts and image tags match the specification; the ConfigMap in prod has `LOG_LEVEL=warn` and in dev `info`; `differences.txt` exists. Hints: `exercises/L16_hints.md`; solution: `exercises/L16_solution.md`.

## 13. Lesson summary

- Kustomize patches plain YAML: a valid base plus small overlays, rendered by `kubectl kustomize` and applied with `kubectl apply -k`.
- Transformers (`namespace`, `images`, `replicas`, `labels`) cover common changes; patches cover the rest.
- Generators create ConfigMaps and Secrets with content hashes, so config changes roll out.
- Strategic merge patches merge by keys; JSON 6902 patches edit exact paths and need a target.
- Components add optional features to chosen overlays without chaining overlays.
- Render and diff before apply; `kubectl diff` exit code 1 means changes, and an empty diff after apply is the success test.
- Use `labels` with `includeSelectors: false` on live workloads; keep secrets out of Git.
- Kustomize for your own services, Helm for packaged software and distribution; they combine.

## 14. Further learning

Optional.

- **Kustomize** (Kubernetes project): https://kubernetes.io/docs/tasks/manage-kubernetes-objects/kustomization/ - the reference for every field used here.
- **Kubernetes documentation** (Kubernetes project): https://kubernetes.io/docs/home/ - `kubectl diff` and server-side dry run.
- **Helm documentation** (Helm project): https://helm.sh/docs/ - for the comparison in the next lessons.

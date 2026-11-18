---
id: C15-L03
course: C15
module: C15-M1
title: Working with the API - objects, manifests and kubectl
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C15-L02, C06-L14]
environment: local-k8s
cost: "Free. kind and kubectl on a laptop or VM; Headlamp or k9s optional."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "kind v0.33.0", "kubectl v1.37.0", "python3 (check script only)", "Headlamp or k9s (optional)"]
diagrams: []
labs: [C15-LAB03]
deprecations: [DEP-07]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Working with the API - objects, manifests and kubectl

## 1. Lesson introduction

Two engineers deploy to the same cluster. One runs `kubectl apply -f web.yaml` from her laptop; the other has a pipeline that applies the same file from CI. A week later someone edits the replica count by hand during an incident and, after the next deployment, the count silently jumps back. A different day, an engineer runs `kubectl delete deployment orders-api` expecting the staging cluster and removes the production one, because his current *context* was production. And a third engineer spends forty minutes unable to find "the pods of the checkout service that are not Ready" because he does not know how to ask the API a precise question.

All three problems are about the API, not about containers. Kubernetes is an API with a command-line client: every object has a predictable shape; every change is a request that can be previewed, applied declaratively and attributed to a *manager*; every question can be asked with labels, selectors and structured output; and every cluster you reach is named by an entry in a kubeconfig file. Fluency in that layer is what separates someone who copies commands from someone who can operate a cluster safely.

This lesson teaches you to write manifests from the schema, to apply, diff and dry-run changes with both client-side and server-side apply, to understand who owns each field of an object, to select and query objects precisely, and to manage several clusters and namespaces without accidents.

**The problem this lesson solves:** imperfect knowledge of the API leads to guessing field names, overwriting each other's changes, running commands against the wrong cluster, and being unable to answer simple questions about the state of the system.

## 2. Prerequisites

- [C15-L02](L02_Cluster_Architecture_Control_Plane_And_Nodes.md): the API server, objects, watches and the controller chain.
- [C06-L14](../../06_Bash/lessons/): YAML and JSON syntax, and `jq`/`yq` for command-line data. (The folder holds the lesson; the YAML refresher in section 4.9 below repeats what you need.)
- A running kind cluster (C15-L01).

**Self-check:**

1. In YAML, how do you write a list of two maps? (Each item starts with `- `; keys of one map are indented consistently.)
2. What is the difference between `key: "yes"` and `key: yes`? (The first is the string yes; the second may be read as boolean true by a YAML 1.1 parser.)
3. What does `kubectl get pods` talk to? (The API server of the cluster named by the current context.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write manifests with `apiVersion`, `kind`, `metadata` and `spec` and read `status`, using `kubectl explain` to discover fields.
2. Apply, diff and dry-run changes with client-side and server-side apply and explain field ownership.
3. Select and query objects with labels, selectors, field selectors, JSONPath and custom columns.
4. Manage kubeconfig contexts and namespaces safely across several clusters.

## 4. Conceptual explanation

### 4.1 Anatomy of an object

Every Kubernetes object, whatever its kind, has the same four top-level parts.

```yaml
apiVersion: apps/v1          # which API group and version defines this kind
kind: Deployment             # the type of object
metadata:                    # identity and bookkeeping
  name: orders-api
  namespace: brewbase
  labels:
    app.kubernetes.io/name: orders-api
  annotations:
    team: orders
spec:                        # the desired state (you write this)
  replicas: 3
  # ...
status: {}                   # the observed state (controllers write this)
```

- **`apiVersion` and `kind`** together select a schema. Core objects use a bare version (`v1` for Pod, Service, ConfigMap, Secret, Namespace). Other objects belong to a *group* and are written `group/version`: `apps/v1` (Deployment, StatefulSet, DaemonSet), `batch/v1` (Job, CronJob), `networking.k8s.io/v1` (NetworkPolicy), `rbac.authorization.k8s.io/v1` (Role).
- **`metadata`** identifies the object. `name` must be unique among objects of the same kind in the namespace. The API server adds: `uid` (a unique id for this object's life), `resourceVersion` (changes on every write; used for optimistic concurrency and watches), `generation` (increments when `spec` changes) and `creationTimestamp`.
- **`labels`** are key-value pairs that controllers and humans use to *select* objects. **`annotations`** are free-form key-value metadata that is not used for selection (tool settings, change notes, contact information).
- **`ownerReferences`** record that an object is owned by another (a Pod is owned by a ReplicaSet). When an owner is deleted, the garbage collector deletes the dependents. **`finalizers`** are names that block deletion until some controller has cleaned up; an object with `deletionTimestamp` set and a stuck finalizer shows `Terminating` indefinitely.
- **`spec`** is *desired* state, written by you; **`status`** is *observed* state, written by controllers. You normally never write `status`, and `kubectl apply` ignores it.

A **namespace** is a scope for names and policies inside one cluster. Most objects are namespaced; a few (Node, Namespace, PersistentVolume, StorageClass, ClusterRole) are cluster-scoped. Namespaces are not a security boundary by themselves, but RBAC, quotas and NetworkPolicies attach to them (C15-L20 to C15-L22).

### 4.2 API groups, versions and discovery

The API server publishes what it serves. Three commands let you stop guessing.

```bash
kubectl api-resources              # every resource type: name, short name, group, namespaced?, kind
kubectl api-versions               # every group/version served
kubectl explain deployment.spec.strategy --recursive
```

`kubectl explain` prints the schema of any field, with its type and description, taken from the live server, so it always matches your cluster's version. `--recursive` shows the whole tree; `--api-version=apps/v1` selects a version. Use it every time you are unsure how to spell a field; this is faster and safer than searching the web, where examples are often outdated.

A resource has a **version** that signals maturity: `v1alpha1` (experimental, off by default), `v1beta1` (on or off by default, may change) and `v1` (stable). The deprecation policy gives you notice: stable (GA) API versions stay available for at least twelve months or three releases after deprecation is announced, beta versions for at least nine months or three releases, whichever is longer. Old versions do get removed. Examples: `extensions/v1beta1` Ingress was removed in v1.22 and PodSecurityPolicy (`policy/v1beta1`) in v1.25, which broke many old manifests. Today, the `Endpoints` API is deprecated in favour of EndpointSlice (DEP-05); the server returns a warning when you read Endpoints, and the next lessons use EndpointSlices.

How to find removed or deprecated APIs in your own manifests: read the `Warning:` lines that kubectl prints, run `kubectl apply --dry-run=server` against a target cluster before an upgrade, and scan manifests with a tool such as Pluto or kubent (optional, named so you can look them up).

### 4.3 Creating and changing objects: create, apply, replace, patch

| Command | Meaning | Behaviour when the object exists |
|---|---|---|
| `kubectl create -f file` | create | fails with `AlreadyExists` |
| `kubectl apply -f file` | make the live object match this file (declarative) | updates only what your file declares |
| `kubectl replace -f file` | replace the whole object with this file | overwrites everything, needs the object to exist |
| `kubectl patch` | send a small change (strategic merge, JSON merge or JSON patch) | changes only the patched fields |
| `kubectl edit` | open the live object in an editor, send changes on save | like a patch |
| `kubectl delete -f file` | delete | removes it |

`apply` is the day-to-day tool because it is idempotent and tolerates fields set by others (such as `replicas` managed by an autoscaler). `create` is right for one-off objects. `replace` is rare. Edit-in-place (`edit`, `patch`, `scale`) is fine for experiments and incidents, but the change then exists nowhere except the cluster; in production the file in Git is the truth (C15-L29).

Two safe previews exist for every change:

- `kubectl diff -f file` prints what an apply would change (exit code 0 means no difference, 1 means differences, higher means an error).
- `--dry-run=client` builds the request on your machine and prints it; `--dry-run=server` sends it to the API server, which runs the whole pipeline (validation, admission) *without* persisting. Server mode catches errors that client mode cannot (a missing namespace, a rejected policy). `kubectl create ... --dry-run=client -o yaml` is the standard way to **generate** a manifest skeleton.

### 4.4 Client-side apply and server-side apply

Classic `kubectl apply` stores your last-applied file in an annotation (`kubectl.kubernetes.io/last-applied-configuration`) and, next time, computes a three-way merge between that annotation, your new file and the live object. It works, but it is computed on your machine, and nothing records *who* set a field.

**Server-side apply (SSA)**, used with `kubectl apply --server-side`, moves the merge into the API server, which tracks **field ownership**. Each field of an object has one or more *managers* (named actors: `kubectl-client-side-apply`, `kube-controller-manager`, a CI pipeline, a GitOps controller). The record is in `metadata.managedFields` (hidden by default; show it with `--show-managed-fields`).

The rules of SSA:

1. You send your **intent**: the fields you care about, under a manager name (`--field-manager=ci`).
2. Fields you declare become owned by your manager. Fields you omit are left alone and, if you owned them before, are removed.
3. If you declare a field that another manager owns and the value differs, you get a **conflict** instead of a silent overwrite. You may resolve it by changing your declaration, by dropping the field from your intent, or by taking the field over with `--force-conflicts`.

This answers the opening story: the engineer who edited `replicas` during the incident became its owner; the pipeline's next apply reported a conflict if it declared `replicas`, or, if the pipeline had previously owned it and the edit came from `kubectl scale`, forced the intended value. With SSA, either outcome is visible and attributable. This is also the mechanism GitOps controllers use (C15-L29, C15-L30), which is why you must understand it now.

A useful rule of thumb: when an **autoscaler** owns `replicas` (C15-L24), your manifest should *omit* the field, so that your apply never fights the autoscaler.

### 4.5 Labels and selectors

Labels are how Kubernetes finds groups of objects: a Service selects pods, a Deployment selects its pods, a NetworkPolicy selects pods, you select pods with `kubectl`. Rules: keys are `name` or `prefix/name` (the prefix is a DNS domain), values are up to 63 characters of letters, digits, `-`, `_` and `.`, starting and ending with an alphanumeric character.

**Equality-based selectors** use `=`, `==` and `!=`: `-l app=web,tier!=cache` (comma means AND). **Set-based selectors** use `in`, `notin` and existence: `-l 'env in (prod,staging)'`, `-l 'tier notin (cache)'`, `-l release` (key exists), `-l '!canary'` (key absent). In manifests, `matchLabels` is equality; `matchExpressions` is set-based:

```yaml
selector:
  matchLabels:
    app.kubernetes.io/name: orders-api
  matchExpressions:
    - key: env
      operator: In
      values: [prod, staging]
```

Use the **recommended labels** so that tools and colleagues recognise your objects: `app.kubernetes.io/name` (the application, for example `orders-api`), `app.kubernetes.io/instance` (this installation), `app.kubernetes.io/version`, `app.kubernetes.io/component` (role within the app, for example `database`), `app.kubernetes.io/part-of` (the larger system, `brewbase`) and `app.kubernetes.io/managed-by` (the tool, for example `helm`). Keep **selector labels** stable: a Deployment's `selector` is immutable after creation (C15-L05), so do not put the version in it.

**Field selectors** filter by object fields instead of labels, and support only a few fields: `--field-selector status.phase=Running`, `spec.nodeName=worker1`, `metadata.name=web`.

### 4.6 Getting exactly the data you want

`kubectl get` has output formats that you should know as well as `grep`:

| Flag | Result |
|---|---|
| `-o wide` | extra columns (node, IP) |
| `-o yaml` / `-o json` | the whole object; the way to see `status` |
| `-o name` | `kind/name` lines, ideal for scripts |
| `-o jsonpath='{...}'` | extract fields with a JSONPath expression |
| `-o custom-columns=NAME:.metadata.name,...` | your own table |
| `--sort-by=.metadata.creationTimestamp` | sort rows by a field |
| `-w` / `--watch` | stream changes |
| `--no-headers` | drop the header (scripting) |

JSONPath examples that you will use daily (quote them with single quotes so the shell leaves braces alone):

```bash
kubectl get pod web-1 -o jsonpath='{.status.podIP}'
kubectl get pods -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.spec.nodeName}{"\n"}{end}'
kubectl get deploy -o custom-columns=NAME:.metadata.name,IMAGE:.spec.template.spec.containers[0].image,READY:.status.readyReplicas
kubectl get pods --sort-by=.status.startTime
```

For anything more complicated, pipe `-o json` into `jq` (C06-L15). A complete JSONPath reference is in the kubectl documentation; the technique is always the same: find the path in `-o json` or `-o yaml` first, then write the expression.

### 4.7 kubeconfig, contexts and namespaces

`kubectl` learns which cluster to talk to, and as whom, from a **kubeconfig** file (by default `~/.kube/config`; the `KUBECONFIG` environment variable may list several files, which are merged). It has three lists and a pointer:

- **clusters**: name, API server URL and the CA certificate used to verify it.
- **users**: how to authenticate (client certificate, token, or an exec plug-in that fetches a token).
- **contexts**: a named triple *(cluster, user, namespace)*.
- **current-context**: the context used when you give no other instruction.

```bash
kubectl config get-contexts                       # list; * marks the current one
kubectl config current-context
kubectl config use-context kind-c15-lab03         # switch
kubectl config set-context --current --namespace=lab03   # default namespace for this context
kubectl config view --minify                      # show only the current context
kubectl --context kind-c15-lab03 -n lab03 get pods        # one-off, no switch
```

Safety habits that prevent the "wrong cluster" accident:

- Show the context and namespace in your shell prompt, or use helper tools such as `kubectx` and `kubens` (optional, third-party).
- Prefer the explicit `--context` and `-n` flags in scripts and runbooks, never an implicit current-context.
- Use separate kubeconfig files, or separate login steps, for production, and give production credentials less power than development ones (C15-L20).
- For destructive commands run `kubectl diff` or `--dry-run=server` first and read the target name.
- `kubectl auth whoami` shows who the API server thinks you are; `kubectl auth can-i delete deployments -n prod` asks whether you may act.

kind writes a context named `kind-<cluster name>` into your kubeconfig every time you create a cluster, and removes it on delete. If you have several clusters, check the context before every session.

### 4.8 Reading status and events

`spec` tells you what was asked; `status` tells you what happened. For a Deployment, `status` carries `readyReplicas`, `availableReplicas` and `conditions`; for a Pod, `phase` and per-container states (C15-L04). Two commands combine the pieces for humans:

```bash
kubectl describe deployment web          # spec summary, status, conditions and recent Events
kubectl get events --sort-by=.metadata.creationTimestamp
```

**Events** are short-lived records (kept by default for about an hour) written by components: `Scheduled`, `Pulled`, `FailedScheduling`, `BackOff`. They are the first thing to read when something does not start. Remember that they expire; copy them into your incident notes.

### 4.9 UIs and a YAML refresher

Terminal UIs and web UIs are useful for exploration. **k9s** is a terminal UI that lists resources, tails logs and execs into containers with keyboard shortcuts. **Headlamp** is the Kubernetes SIG UI project (extensible, runs as a desktop app or in the cluster). The Kubernetes Dashboard that older guides install was **archived** on 2026-01-21 (DEP-07); Headlamp is its recommended replacement, and tokens are created with `kubectl create token <serviceaccount>`, not read from a Secret. A UI never replaces the manifests in Git; it is a window onto the cluster.

YAML pitfalls that cause most "invalid manifest" errors:

| Pitfall | Example | Fix |
|---|---|---|
| Tabs for indentation | tab before `replicas:` | use spaces only (two per level) |
| Wrong indentation level | `containers:` at the same depth as `spec:` | indent a child under its parent; `kubectl explain` shows the tree |
| Booleans and numbers where a string is needed | `value: yes`, `value: 1.10`, `name: 08` | quote them: `"yes"`, `"1.10"`, `"08"` (environment variable values must be strings) |
| A list written as a map | `ports: containerPort: 80` | `ports:` then `- containerPort: 80` |
| Missing space after a colon or dash | `name:web`, `-name: x` | `name: web`, `- name: x` |
| Several objects in one file | no separator | separate documents with a line containing only `---` |
| Multi-line text | long scripts in one line | use `|` (keep newlines) or `>` (fold) block scalars |

A manifest file can hold many documents; `kubectl apply -f dir/` applies every file in a directory (`-R` recurses). Keep **one file per object or per application component** and name files by kind and name.

## 5. Architecture and working principles

### 5.1 What happens when you apply a manifest

1. **kubectl** reads the file, converts YAML to JSON, discovers the resource's API path from the server's discovery documents (for `apps/v1` `Deployment` that is `/apis/apps/v1/namespaces/<ns>/deployments`), and chooses the verb: `POST` to create, `PATCH` to change.
2. With **client-side apply**, kubectl first `GET`s the live object, computes a three-way merge and sends a patch. With **server-side apply**, it sends one `PATCH` of type `application/apply-patch+yaml` and the server merges.
3. The **API server pipeline** (C15-L02) runs: authentication, authorisation, mutating admission, schema validation, validating admission.
4. The server writes the object to etcd and updates `managedFields` (and `generation` if `spec` changed).
5. Controllers observe the change through watches and begin reconciling. `kubectl apply` returns when the **write** is done, not when the application is running. To wait for the result use `kubectl rollout status` or `kubectl wait --for=condition=Available deployment/web`.

### 5.2 managedFields in one picture

After `kubectl apply --server-side --field-manager=ci -f web.yaml`, then `kubectl scale deployment web --replicas=5`, the object records two managers (abridged; shown with `kubectl get deploy web --show-managed-fields -o yaml`):

```yaml
metadata:
  managedFields:
    - manager: ci
      operation: Apply
      fieldsType: FieldsV1
      fieldsV1:
        f:spec:
          f:replicas: {}
          f:template: { ... }
    - manager: kubectl
      operation: Update
      subresource: scale
      fieldsV1:
        f:spec:
          f:replicas: {}
```

Reading it: the manager `ci` applied the file; the manager `kubectl` changed `replicas` through the `scale` subresource. The next `apply --server-side --field-manager=ci` with a different `replicas` value conflicts, because another manager changed that field since. `--force-conflicts` makes `ci` the owner again. Fields that no manager has claimed any more are not removed unless the previous owner stops declaring them.

### 5.3 Three layers of "who changed this"

| Layer | Where to look | Answers |
|---|---|---|
| Object | `managedFields`, `metadata.generation` vs `status.observedGeneration` | which actor set which field; has the controller seen my latest spec? |
| Cluster | audit log (when enabled), Events | who called the API and when |
| Git | commit history (GitOps) | why it was changed |

A Deployment whose `observedGeneration` is lower than `generation` has not yet been processed by its controller. `kubectl rollout status` uses exactly this.

## 6. Real-world engineering examples

Illustrative scenarios.

**Example 1: the silent revert.** A team applies manifests from CI with client-side apply and also lets an on-call engineer run `kubectl scale` during incidents. After each deployment the replica count resets to the file's value, and an incident repeats. They fix it twice over: the Deployment manifest drops `replicas` (an autoscaler now owns it), and CI switches to server-side apply with the manager name `ci`, so any future fight is visible as a conflict message in the pipeline log instead of a silent change.

**Example 2: the wrong-cluster delete.** A junior engineer runs `kubectl delete -f k8s/` with the production context active. The team's changes afterwards: production credentials are separate kubeconfig files, the shell prompt shows the context in red for production, runbooks always pass `--context`, and a pre-commit check warns about commands lacking a namespace. Nobody is blamed; the system is made harder to misuse.

**Example 3: an upgrade that did not break.** Before upgrading a cluster, a platform engineer runs `kubectl apply --dry-run=server -R -f manifests/` against a test cluster running the *new* version and scans for `Warning: ... is deprecated`. Two manifests use a beta API that the new version removes. They are fixed in the repository a week before the upgrade, and the upgrade goes unnoticed by users.

**Example 4: a precise question.** During an incident the team must list Brewbase pods that run on a node that is about to be drained and are not yet Ready: `kubectl get pods -A --field-selector spec.nodeName=worker-3 -l app.kubernetes.io/part-of=brewbase -o custom-columns=NS:.metadata.namespace,POD:.metadata.name,READY:.status.containerStatuses[0].ready`. Five seconds with the right flags replace a screenful of scrolling.

## 7. Technical demonstration

For **Ubuntu 24.04**, kind cluster `c15-lab03` with the lab's seeded namespace `lab03`. Outputs are typical, not captured.

### 7.1 Discover and explain

```bash
kubectl api-resources | head -n 8
kubectl explain deployment.spec.strategy.rollingUpdate
```

```text
NAME                SHORTNAMES   APIVERSION   NAMESPACED   KIND
bindings                         v1           true         Binding
componentstatuses   cs           v1           false        ComponentStatus
configmaps          cm           v1           true         ConfigMap
...
GROUP:      apps
KIND:       Deployment
VERSION:    v1

FIELD: rollingUpdate <RollingUpdateDeployment>
...
FIELDS:
  maxSurge	<IntOrString>
  maxUnavailable	<IntOrString>
```

`IntOrString` means the value may be a number (`1`) or a percentage string (`"25%"`); you use this in C15-L05.

### 7.2 Generate, preview and apply

```bash
kubectl -n lab03 create deployment brew-web --image=nginx:1.30.6-alpine --replicas=2 \
  --dry-run=client -o yaml > brew-web.yaml
kubectl -n lab03 diff --server-side -f brew-web.yaml     # shows a new object (exit code 1)
kubectl -n lab03 apply --server-side --field-manager=student -f brew-web.yaml
kubectl -n lab03 apply --server-side --field-manager=student -f brew-web.yaml    # unchanged
```

```text
deployment.apps/brew-web serverside-applied
deployment.apps/brew-web serverside-applied
```

The first apply creates the object and records `student` as the owner of every field in the file. The second changes nothing. Server-side apply prints the same `serverside-applied` message in both cases, so check what happened with `kubectl get` or `kubectl diff`, not with the message.

### 7.3 Provoke and resolve a conflict

```bash
kubectl -n lab03 scale deployment brew-web --replicas=3
kubectl -n lab03 apply --server-side --field-manager=student -f brew-web.yaml
```

```text
error: Apply failed with 1 conflict: conflict with "kubectl" with subresource "scale": .spec.replicas
Please review the fields above--they currently have other managers. ...
```

Three honest options: remove `replicas` from the file (give up ownership), change the file to 3 (accept the other manager's value), or `--force-conflicts` (take the field back to 2). Choose by asking who *should* own replicas.

```bash
kubectl -n lab03 apply --server-side --force-conflicts --field-manager=student -f brew-web.yaml
kubectl -n lab03 get deploy brew-web --show-managed-fields -o yaml | grep -n "manager:"
```

### 7.4 Ask precise questions

```bash
kubectl -n lab03 get pods -l env=prod                          # equality selector
kubectl -n lab03 get pods -l 'tier in (frontend,backend),env!=staging'
kubectl -n lab03 get pods --field-selector status.phase=Running -o wide
kubectl -n lab03 get deploy -o custom-columns=NAME:.metadata.name,TEAM:.metadata.annotations.team,READY:.status.readyReplicas
kubectl -n lab03 get svc shop-web -o jsonpath='{.spec.clusterIP}{"\n"}'
kubectl -n lab03 get pods --sort-by=.metadata.creationTimestamp -o name
```

For annotation keys that contain dots, escape them in JSONPath: `{.metadata.annotations.deployment\.kubernetes\.io/revision}`.

### 7.5 Switch contexts and namespaces

```bash
kubectl config get-contexts
kubectl config set-context --current --namespace=lab03
kubectl get pods                       # now means -n lab03
kubectl config view --minify | grep namespace
```

Remember to set the namespace back (or open a new shell) when you finish; a stale default namespace is a common source of "where did my pods go?" confusion.

### 7.6 A UI in five minutes (optional)

Install k9s from its official release page (a single binary) and run `k9s`; type `:deploy` and Enter to list Deployments, `l` to view logs, `?` for help. For Headlamp follow the installation page of the project (desktop app, or in-cluster with `kubectl create token` for access). Neither is required for the lab checker.

## 8. Hands-on lab

**C15-LAB03: Drive the API like an operator** (tier: local-k8s, free, about 75 minutes). Full instructions: `labs/LAB03_Drive_The_API_Like_An_Operator/README.md`.

You generate a manifest with `--dry-run=client -o yaml`, refine it with `kubectl explain`, apply it with server-side apply, show a field-ownership conflict and resolve it, then answer ten query tasks with selectors, JSONPath and custom columns against a seeded namespace. You also install Headlamp or k9s. Success: `bash check.sh` verifies the ten answers against the live cluster, the field ownership and the recorded conflict.

```bash
cd labs/LAB03_Drive_The_API_Like_An_Operator
bash setup.sh        # cluster c15-lab03, seeded namespace lab03, answer sheet
bash check.sh        # FAIL until you answer
```

**In-browser practice.** A manifest checker (CHK-K8S) is planned for the website: you will paste manifests and have them validated against the Kubernetes API schema without a cluster. Until it exists, `kubectl apply --dry-run=server` against kind does the same job.

**Honest status.** Not run end to end (authored without Docker). The seed manifests were validated offline against the Kubernetes 1.37 schemas; the conflict message and the managedFields layout are described from documented behaviour.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `no matches for kind "X" in version "Y"` | wrong `apiVersion`, a CRD not installed, or an API removed in this version | `kubectl api-resources`, `kubectl explain <kind>` to see the served version |
| `unknown field "spec.foo"` or `strict decoding error` | a field name typo or wrong nesting | `kubectl explain <path>`; use `--validate=strict` |
| `cannot unmarshal bool into Go struct field ... of type string` | unquoted `yes`, `true` or `on` in an environment variable value | quote it: `"true"` |
| `AlreadyExists` on `create` | you used `create` twice | use `apply`, or delete first |
| Apply says `unchanged` but behaviour is different | the change is in a ConfigMap that a Pod reads only at start (C15-L06) | restart the workload; learn which updates propagate |
| `Apply failed with 1 conflict` | another manager owns the field | decide the owner: drop the field, accept the value, or `--force-conflicts` |
| `the server doesn't have a resource type "x"` | typo, or the resource is namespaced in a different API group | `kubectl api-resources \| grep -i x` |
| Selector shows no objects | labels differ from what you think, or wrong namespace | `kubectl get pods --show-labels`; add `-n` or `-A` |
| Commands act on the wrong cluster | unexpected current-context | `kubectl config current-context` before every session; pass `--context` in scripts |
| `error: You must be logged in` or `Unauthorized` | expired token or wrong user | refresh credentials; `kubectl auth whoami` |
| JSONPath returns an empty line | missing key or array index | inspect `-o json` and fix the path; use `range` for lists |
| Warnings such as "v1 Endpoints is deprecated" | deprecated API in use | use EndpointSlice (`kubectl get endpointslices`) |

## 10. Best practices

- **Manifests in Git, applied declaratively.** Use `kubectl apply` (and later GitOps) for anything that lasts; use imperative commands for exploration and for generating YAML.
- **Preview first:** `kubectl diff` and `--dry-run=server` before every change to a shared cluster.
- **Prefer server-side apply with named field managers** for automation; omit fields (such as `replicas`) that another controller owns.
- **Use `kubectl explain`** instead of copied snippets; check `apiVersion` against the cluster you target.
- **Label consistently** with the `app.kubernetes.io/*` keys and keep selector labels immutable and minimal.
- **Make the context obvious** (prompt, explicit `--context` and `-n` in scripts) and separate production credentials.
- **Treat warnings as errors in CI:** deprecation warnings today are removals in a future upgrade.
- **Know your UI is a viewer:** do not make production changes in a UI that bypass Git.

## 11. Knowledge check

Answers are in `exercises/L03_answers.md`.

1. **(Multiple choice)** Which `apiVersion` does a Job use? a) `v1`  b) `apps/v1`  c) `batch/v1`  d) `networking.k8s.io/v1`
2. **(Multiple choice)** What does `kubectl apply --dry-run=server` do that `--dry-run=client` does not? a) nothing  b) sends the request through admission and validation without persisting it  c) creates the object and deletes it  d) skips the API server
3. **(Conceptual)** Explain the difference between `spec` and `status` and say which of them `kubectl apply` considers.
4. **(Scenario)** `kubectl apply --server-side --field-manager=ci -f web.yaml` fails with a conflict on `.spec.replicas` with manager `kubectl`. List the three ways to resolve it and say when you would pick each.
5. **(Practical)** Write one command each that prints (a) only the names of pods with label `app=web` and not `env=test`, (b) the node name of pod `web-1`, and (c) a table of Deployments with their name and image.
6. **(Interpretation)** `kubectl get deploy web -o yaml` shows `metadata.generation: 7` and `status.observedGeneration: 6`. What does it mean and what should you do before reading the status?
7. **(Scenario)** Your kubeconfig has contexts `kind-dev` and `prod-eu`; the current one is `prod-eu`. You paste `kubectl delete -f k8s/`. Name two safeguards that would have prevented harm and one command that you should have run first.
8. **(Practical)** Convert this to valid YAML for an environment variable that must be the string `yes`: `env: - name: FEATURE value: yes`.
9. **(Conceptual)** Why should `matchLabels` in a Deployment selector not contain the application version?
10. **(Scenario)** After a cluster upgrade a manifest that worked for two years fails with `no matches for kind "Ingress" in version "extensions/v1beta1"`. Explain the cause using the API deprecation policy and how to find such manifests before the next upgrade.

## 12. Practical assignment

**Scenario.** Your team inherits a folder of manifests with no documentation and a cluster with three namespaces. The lead asks for an "API operations sheet" that makes the next engineer safe and fast.

**Requirements.** On the LAB03 cluster:

1. Write `orders-api.yaml` (a Deployment named `orders-api` with 2 replicas, a Service on port 3000, recommended `app.kubernetes.io/*` labels, in a new namespace `brewbase-dev`), starting from `--dry-run=client -o yaml` and fixing fields with `kubectl explain`. Apply it twice with server-side apply under manager `ci`.
2. Show an ownership conflict between `ci` and `kubectl scale`, then resolve it two different ways (once by dropping `replicas` from the file, once by `--force-conflicts`), and say which is right for a Deployment that will later be autoscaled.
3. Write ten one-line commands (a file `queries.sh`) that answer: pods not Running; pods on a given node; the image of every container in the namespace; all objects with a given label across kinds (`kubectl get all -l ...`); the five newest events; pods sorted by restart count; services without selectors; the owner of a pod (`ownerReferences`); containers that lack a readiness probe; the managers of the Deployment.
4. Create a second kubeconfig context for the new namespace, document how you avoid running in the wrong one, and demonstrate `--context` and `-n` use in a script.
5. List three deprecations or removals relevant to your cluster version and how you found them (for example `kubectl api-resources` and the warnings from `kubectl get endpoints`).

**Acceptance criteria:** `kubectl diff -f orders-api.yaml` prints nothing after your final apply; `ci` owns `spec.template` fields; `queries.sh` runs and prints plausible output for each line; the conflict transcript is included; the sheet states the context safeguards.

Hints: `exercises/L03_hints.md`. Reference solution: `exercises/L03_solution.md`.

## 13. Lesson summary

- Every object has `apiVersion`, `kind`, `metadata`, `spec` (desired) and `status` (observed). `kubectl api-resources` and `kubectl explain` show what your cluster serves.
- `create` makes, `apply` converges, `replace` overwrites, `patch` and `edit` change in place. Preview with `kubectl diff` and `--dry-run=server`; generate skeletons with `--dry-run=client -o yaml`.
- Server-side apply tracks field **managers** in `managedFields`, reports **conflicts**, and lets you resolve them deliberately; it is the basis of GitOps. Omit fields owned by other controllers.
- Labels and selectors (equality and set-based) connect objects; use `app.kubernetes.io/*` labels. Field selectors, JSONPath, custom columns and `--sort-by` answer precise questions.
- A kubeconfig holds clusters, users and contexts; keep the context and namespace explicit and production credentials separate.
- API versions are deprecated and removed on a published schedule; read warnings, dry-run against the new version, and scan manifests before upgrades. The Dashboard is archived; use Headlamp or k9s.
- YAML needs spaces, correct nesting and quoted strings for values like `yes`.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes authors), <https://kubernetes.io/docs/home/>: the "Kubernetes API" and "kubectl" reference sections, in particular server-side apply and the deprecation policy.
- **kind (Kubernetes IN Docker)** (Kubernetes SIGs), <https://kind.sigs.k8s.io/>: how kind manages kubeconfig contexts.
- Next lesson: [C15-L04](L04_Pods_The_Unit_Of_Scheduling.md).


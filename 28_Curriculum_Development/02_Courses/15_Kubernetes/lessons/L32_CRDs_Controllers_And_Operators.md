---
id: C15-L32
course: C15
module: C15-M10
title: CRDs, controllers and operators
level: advanced
type: hands-on
estimated_minutes: 165
prerequisites: [C15-L14, C15-L29]
environment: local-k8s
cost: "Free. kind on Docker Engine, a Go toolchain for the controller part (optional read-along path without Go), public images."
tools: ["kind v0.33.0", "kubectl", "Kubebuilder v4.16.0", "Go (current stable)", "make"]
diagrams: [C15-D24]
labs: [C15-LAB32]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# CRDs, controllers and operators

## 1. Lesson introduction

Brewbase is growing from one coffee shop to fifty. Every new shop needs the same bundle: a Deployment of web Pods, a Service, a ConfigMap with its menu, sensible defaults and a status that says whether it is ready. The platform team has been pasting a Helm chart per shop. Shop managers do not want Helm values files; they want to write "a shop called oak-street with two replicas and this menu" and have the cluster do the rest, validate their input, and show `Ready` when it is done.

Kubernetes can do exactly that, because Kubernetes is extensible by design. You can teach the API server a **new kind of object** (a `BrewbaseShop`), and run a **controller** that watches those objects and creates the Deployment, Service and ConfigMap each one implies. The pair, a custom resource plus the controller that reconciles it, is called an **operator** when it encodes operational knowledge about running some software.

You already depend on operators. cert-manager turns a `Certificate` object into a real certificate; the Prometheus Operator turns a `ServiceMonitor` into scrape configuration; CloudNativePG turns a `Cluster` into a replicated PostgreSQL; the RabbitMQ Cluster Operator turns a `RabbitmqCluster` into a broker. This lesson explains what they are made of, lets you build a small one, and gives you a checklist for deciding whether to trust someone else's in production.

**The problem this lesson solves:** hand-built bundles per application, and no way to judge an operator before it holds your production data.

## 2. Prerequisites

- C15-L14: StatefulSets and operators as the usual way to run databases; you have met CRDs as users.
- C15-L29: you used Argo CD's own CRDs (`Application`, `ApplicationSet`) and wrote a custom health check for one.
- C15-L03: the Kubernetes API, kinds, groups and versions.
- **Go** is recommended ([C08-L13](../../08_Go/lessons/) introduces it). A **read-along path** is provided: you can complete the CRD part of the lab without Go, and read the controller source with annotations if you do not write Go yet.

**Self-check:**

1. What are `apiVersion: apps/v1` and `kind: Deployment` made of? (A group `apps`, a version `v1` and a kind `Deployment`.)
2. What does `kubectl explain deployment.spec.strategy` read? (The OpenAPI schema the API server publishes.)
3. What does an owner reference on a Pod do when its ReplicaSet is deleted? (The garbage collector deletes the Pod too.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define a CustomResourceDefinition with an OpenAPI schema, CEL validation rules, a status subresource and printer columns.
2. Explain the controller pattern (watch, reconcile, requeue, finalizers, owner references) and operator capability levels.
3. Scaffold and run a minimal controller with Kubebuilder that reconciles a custom resource into Deployments and Services.
4. Evaluate a third-party operator for production use: maintenance, CRD versioning, upgrades, permissions.

## 4. Conceptual explanation

### 4.1 Extending the API with a CRD

A **CustomResourceDefinition (CRD)** is itself a Kubernetes object that tells the API server: "from now on, accept objects of this new kind, store them in etcd, validate them against this schema, and serve them at this path." After you create it, `kubectl get brewbaseshops` works exactly like `kubectl get pods`, with RBAC, watches, labels, `kubectl apply`, and audit logging for free. The objects are called **custom resources (CRs)**.

A CRD alone does nothing else. Creating a `BrewbaseShop` stores a record; it starts no Pods. Behaviour comes from a controller (section 4.5).

```yaml
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: brewbaseshops.shops.brewbase.example.com     # <plural>.<group>
spec:
  group: shops.brewbase.example.com
  scope: Namespaced                                  # or Cluster
  names:
    kind: BrewbaseShop
    listKind: BrewbaseShopList
    plural: brewbaseshops
    singular: brewbaseshop
    shortNames: [bshop]
  versions:
    - name: v1
      served: true
      storage: true
      subresources:
        status: {}
      additionalPrinterColumns: [...]
      schema:
        openAPIV3Schema: {...}
```

The parts, in order of importance:

- **Group and names.** The CRD's `metadata.name` must be `<plural>.<group>`. Choose a group you own (a DNS name you control); `example.com` is used here for the course. The `kind` is CamelCase; `plural` is what appears in URLs (`/apis/shops.brewbase.example.com/v1/namespaces/default/brewbaseshops`).
- **Scope.** `Namespaced` objects live in a namespace and use namespaced RBAC; `Cluster` objects are global. Choose `Namespaced` unless the object really describes cluster-wide infrastructure.
- **Versions.** Each entry has a `name` (`v1alpha1`, `v1beta1`, `v1`), `served` (the API answers requests in this version) and `storage` (etcd stores objects in this version). Exactly **one** version has `storage: true`. A CRD can serve several versions at once; the API server converts between them (section 4.4).
- **Schema.** `openAPIV3Schema` describes the object. Modern CRDs must have a **structural schema**: every field has a `type`, so the API server can validate, default and **prune** (silently drop) fields that are not in the schema. Pruning is why a typo such as `replicass: 3` can vanish without an error unless you list `required` fields or use `x-kubernetes-preserve-unknown-fields` deliberately.

### 4.2 Schema validation, defaults and CEL rules

OpenAPI keywords validate shapes: `type`, `required`, `minimum`, `maximum`, `minLength`, `maxLength`, `pattern`, `enum`, `items`, `additionalProperties`. `default:` fills missing fields on create. These are enough for many cases, but cannot express rules that relate fields to each other or compare old and new values. For that CRDs have **CEL validation rules**, written under `x-kubernetes-validations`. CEL, the Common Expression Language, is a small, safe, non-Turing-complete expression language that runs inside the API server; no webhook and no extra Pods are needed.

```yaml
spec:
  type: object
  properties:
    shopName: {type: string, minLength: 3, maxLength: 40}
    replicas: {type: integer, minimum: 1, maximum: 10}
    menu:
      type: object
      additionalProperties: {type: string}
  x-kubernetes-validations:
    - rule: "self.shopName.matches('^[a-z][a-z0-9-]*$')"
      message: "shopName must be lowercase letters, digits and dashes, starting with a letter"
    - rule: "!has(self.menu) || 'index.html' in self.menu"
      message: "a menu must contain an index.html entry"
```

Inside a rule, `self` is the object at the position where the rule is attached (here the `spec`). Useful building blocks: `has(self.field)` for optional fields; `self.list.all(x, x > 0)` and `.exists(...)`; `size()`; `matches()` for regular expressions; `'key' in self.map`. **Transition rules** use `oldSelf` and apply only on update: `rule: "self.shopName == oldSelf.shopName"`, `message: "shopName is immutable"` makes a field immutable. Use `optionalOldSelf` if the rule must also run on create. `messageExpression` builds an error message from values, and `reason` (for example `FieldValueForbidden`) sets the HTTP error reason.

The API server estimates the **cost** of each rule when you create the CRD and rejects rules that could run too long on large inputs (an unbounded string with `matches`, an unbounded list with `all`). Bound your fields with `maxLength`, `maxItems` or `maxProperties` and the cost estimate shrinks. Validation rules replace most *validating admission webhooks* that teams used to write; they are declarative, versioned with the CRD, and cannot take your API server down by being unavailable. The cluster-wide analogue for built-in kinds is ValidatingAdmissionPolicy (C21).

### 4.3 The status subresource, printer columns and defaults for humans

A custom resource has two halves: `spec` (what the user wants) and `status` (what the controller observed). Enabling the **status subresource** (`subresources: {status: {}}`) does three things:

1. It exposes `/status` as a separate endpoint, so a controller can write status without being able to change spec, and users editing spec cannot overwrite status.
2. It makes changes to `status` **not** bump `metadata.generation`, which counts spec changes. Controllers record `status.observedGeneration` to say which spec version they have acted on.
3. It lets RBAC give controllers `brewbaseshops/status` permissions and users only the main resource.

**additionalPrinterColumns** decide what `kubectl get` shows. Each column has a name, a type and a JSONPath into the object. For the shop: Shop, Desired, Ready, Phase, Age. Without them `kubectl get bshop` shows only NAME and AGE, and users have to use `-o yaml` to learn anything, which makes custom resources feel second-class.

### 4.4 Versioning and conversion

APIs change. A CRD can serve `v1beta1` and `v1` at once; a client may ask for either, and the API server must translate. With identical schemas the translation is trivial (`conversion.strategy: None`: only `apiVersion` changes). When fields are renamed or restructured, you provide a **conversion webhook**: a small HTTPS service that the API server calls with objects in one version and that returns them in another. Operators that need it ship it inside their controller Pod, which also means a broken controller can break reads of old-version objects.

Rules of thumb: add fields compatibly instead of changing them; keep one storage version; migrate stored objects with the storage-version migrator or by re-writing them after changing `storage`; remove old versions from `served` only after clients have moved, and only list them in `status.storedVersions` until migrated. **Deleting a CRD deletes every custom resource of that kind** (section 4.9).

### 4.5 The controller pattern

A **controller** is a loop that makes the world match a description. You have met built-in ones: the Deployment controller makes ReplicaSets match Deployments, the ReplicaSet controller makes Pods match ReplicaSets. A custom controller does the same for a custom resource. It is just a program, usually running as a Deployment in the cluster (or on your laptop during development), that talks to the API server.

Its structure, in the controller-runtime library that Kubebuilder uses:

1. **Watch.** The manager sets up *informers*: cached, watch-based views of the kinds you care about. It watches the primary kind (`BrewbaseShop`) and the kinds it **owns** (Deployments, Services, ConfigMaps created for a shop).
2. **Queue.** Each change event (create, update, delete, and periodic resync) puts the *name* of the affected primary object on a work queue. The queue de-duplicates: ten changes to one object before the worker gets to it become one item.
3. **Reconcile.** A worker takes a name and calls `Reconcile(ctx, request)`. The function reads the *current* state (from the cache), computes what the world should look like, and applies the difference. It does **not** receive "what changed"; it receives only "this object needs attention".
4. **Result.** Returning `ctrl.Result{}` and a nil error means "done until something changes". Returning an error makes the queue **retry with exponential back-off**. Returning `ctrl.Result{RequeueAfter: 30 * time.Second}` asks to be called again later without signalling an error (for polling an external system).

Three properties make controllers robust, and you must preserve them in your own code:

- **Level-triggered, not edge-triggered.** The reconciler looks at *the whole desired state and the whole observed state* every time, never at "the diff since last time". Missed events, restarts and duplicate events then do no harm: the next call repairs everything.
- **Idempotent.** Running `Reconcile` twice with the same inputs must produce the same result and no extra side effects. `CreateOrUpdate`-style operations, server-side apply and "check before create" provide this; "create unconditionally" does not (it fails with AlreadyExists on the second run).
- **Convergent and fast.** Do a bounded amount of work, write results into `status`, and return. Long operations belong in separate objects (a Job) whose completion triggers another reconcile.

### 4.6 Owner references and garbage collection

When the controller creates a Deployment for a shop, it sets the shop as the Deployment's **owner** (`metadata.ownerReferences` with `controller: true`, via `controllerutil.SetControllerReference`). This does two things. First, `Owns(&appsv1.Deployment{})` in the setup means that when the Deployment's status changes (a Pod becomes ready), the owning shop is queued for reconcile, which is how status stays current. Second, Kubernetes' **garbage collector** deletes dependents when the owner is deleted: delete the shop and its Deployment, Service and ConfigMap disappear, with no cleanup code. Owner references only work within a namespace (a namespaced owner cannot own cluster-scoped objects, nor objects in another namespace).

### 4.7 Finalizers: cleanup that Kubernetes cannot do by itself

Garbage collection removes Kubernetes objects. If a custom resource also owns something *outside* the cluster (a cloud database, a DNS record, a certificate order), the controller must delete it before the object disappears. A **finalizer** is a string in `metadata.finalizers` that blocks deletion:

1. The controller adds `shops.brewbase.example.com/cleanup` when it first sees the object.
2. When a user runs `kubectl delete`, the API server does not remove the object; it sets `metadata.deletionTimestamp` and leaves it in place.
3. The controller sees the timestamp, performs the cleanup, **removes its finalizer** and the API server then finishes the delete.

```go
if shop.DeletionTimestamp.IsZero() {
    if controllerutil.AddFinalizer(&shop, cleanupFinalizer) { _ = r.Update(ctx, &shop) }
} else if controllerutil.ContainsFinalizer(&shop, cleanupFinalizer) {
    if err := r.cleanupExternal(ctx, &shop); err != nil { return ctrl.Result{}, err }
    controllerutil.RemoveFinalizer(&shop, cleanupFinalizer)
    return ctrl.Result{}, r.Update(ctx, &shop)
}
```

The classic failure: an object stuck in `Terminating` forever because the controller is gone or failing, so the finalizer is never removed. The emergency fix is `kubectl patch ... -p '{"metadata":{"finalizers":null}}' --type=merge`, which **skips the cleanup** and may leave external resources behind. The Brewbase shop controller in the lab needs no finalizer, because all its children are Kubernetes objects.

### 4.8 Operators and their capability levels

An **operator** is a controller plus CRDs that encode the operational knowledge of a human operator for one application: installing it, configuring it, upgrading it, backing it up, failing it over. The Operator Framework's **capability levels** give a shared vocabulary for how much an operator does:

| Level | Name | What the operator does | Example expectation |
|---|---|---|---|
| 1 | Basic install | Automated provisioning and configuration | Create the application from a CR |
| 2 | Seamless upgrades | Patch and minor-version upgrades | Rolling upgrade of a database by editing a version field |
| 3 | Full lifecycle | Backup, restore, failure recovery, storage lifecycle | Scheduled backups; replace a failed replica |
| 4 | Deep insights | Metrics, alerts, log processing, workload analysis | Exposes metrics and alert rules |
| 5 | Auto pilot | Auto-scaling, auto-tuning, abnormality detection | Resizes itself from observed load |

Most operators sit at level 2 or 3. The level is a claim by the author; verify it by testing failure and restore, not by reading the README. The `BrewbaseShop` controller you build is level 1 with a little level 2 (change the replica count and it adapts).

The operators you already use in this course: **cert-manager** (`Certificate`, `Issuer`), the **Prometheus Operator** (`ServiceMonitor`, `PrometheusRule`, `Prometheus`), **CloudNativePG** (`Cluster`, `Backup`) and the **RabbitMQ Cluster Operator** (`RabbitmqCluster`). Each is a CRD set plus controllers, and each can be inspected with `kubectl get crd | grep <group>`, `kubectl api-resources --api-group=<group>` and `kubectl explain <kind>.spec`.

### 4.9 Building one: Kubebuilder

**Kubebuilder** is a Kubernetes SIG framework for building controllers in Go on top of controller-runtime. It scaffolds a project, generates boilerplate and CRD YAML from Go types, and gives you a Makefile. The core workflow:

```bash
kubebuilder init --domain brewbase.example.com --repo example.com/brewbase-operator
kubebuilder create api --group shops --version v1 --kind BrewbaseShop --resource --controller
```

The scaffold produces, in the parts that matter:

```text
PROJECT                        # records group, kind, version for later commands
cmd/main.go                    # starts the controller manager
api/v1/brewbaseshop_types.go   # YOUR spec and status as Go structs, with markers
internal/controller/brewbaseshop_controller.go   # YOUR Reconcile function
config/crd/                    # CRD YAML generated from the Go types (do not edit by hand)
config/rbac/                   # Role/ClusterRole generated from RBAC markers
config/manager/                # the controller's Deployment manifest
config/samples/                # example custom resources
Makefile                       # manifests, generate, install, run, docker-build, deploy
```

**Markers** are special comments that controller-gen turns into YAML. Validation markers (`// +kubebuilder:validation:Minimum=1`, `// +kubebuilder:validation:XValidation:rule="..."`) become schema and CEL rules; `// +kubebuilder:subresource:status` and `// +kubebuilder:printcolumn:...` become the status subresource and printer columns; **RBAC markers** such as `// +kubebuilder:rbac:groups=apps,resources=deployments,verbs=get;list;watch;create;update;patch;delete` become the controller's Role. The development loop is:

| Command | Effect |
|---|---|
| `make manifests` | Regenerate CRD and RBAC YAML from markers |
| `make generate` | Regenerate the `DeepCopy` methods Go needs for your types |
| `make install` | Apply the CRDs to the current cluster |
| `make run` | Run the controller **on your machine**, using your kubeconfig (fast iteration, no image) |
| `make docker-build docker-push deploy` | Build an image and deploy the controller in the cluster with its RBAC |

Notice what `make run` implies: the controller is just a client. It needs no special privilege besides the RBAC you give it, and it can be restarted at any time, which is exactly why level-triggered reconciliation matters.

### 4.10 Operator risks and an evaluation checklist

Adopting someone else's operator gives them a controller with write access to your cluster and often to your data. Before production, check:

| Question | Why it matters |
|---|---|
| Who maintains it, and how recently was there a release? Is there more than one maintainer? | Abandoned operators stop receiving Kubernetes API fixes and security patches |
| What Kubernetes versions does each release support, and how fast does it follow new minors? | Your cluster upgrades (C15-L34) must not be blocked by an operator |
| What are the CRD versions (alpha, beta, stable) and the deprecation policy? | Alpha APIs change without migration paths |
| How are upgrades done: operator first, then operands? Are CRD upgrades included (Helm does **not** upgrade CRDs in `crds/`)? | CRD and controller version skew is a frequent upgrade failure |
| What RBAC does it need? Cluster-wide `*` on Secrets? | An operator is a high-value target; a cluster-admin operator turns a bug into a cluster compromise |
| What happens if the operator is down? Do workloads keep running? | The data plane should not depend on the controller being alive |
| What happens when a CR or the CRD is deleted? Does it delete the data (PVCs, databases)? | **Deleting a CRD deletes all its custom resources**, and some operators then delete the managed data |
| Are backups, restore and failover documented and tested? | Capability levels are claims |
| Does it expose metrics and events, and is there a way to pause reconciliation? | You need to see and stop it during incidents |

Mitigations: pin versions; install CRDs through a separate, protected step; use `ownerReferences` and `deletionPolicy`/retention settings that keep data; restrict the operator to chosen namespaces (`WATCH_NAMESPACE`) where supported; test restore before trusting it; keep a runbook for stuck finalizers.

## 5. Architecture and working principles

```mermaid
%% C15-D24 Operator reconcile loop with custom resources
%% Used in: C15-L32. Alt text: A user applies a BrewbaseShop custom resource to the API server; the controller watches events through an informer cache, a work queue hands the shop name to Reconcile, which creates or updates a ConfigMap, Deployment and Service with owner references and writes status back; changes to the children re-queue the shop.
flowchart TD
  user["User: kubectl apply BrewbaseShop"] --> api["API server<br/>validates schema + CEL, stores in etcd"]
  api -->|watch events| inf["Informer cache<br/>(controller-runtime)"]
  inf -->|enqueue shop name| q["Work queue<br/>de-duplicated, rate limited"]
  q --> rec["Reconcile(shop)<br/>read spec + observed state"]
  rec -->|CreateOrUpdate + ownerReference| kids["ConfigMap, Deployment, Service"]
  kids --> api
  rec -->|status update via /status| api
  api -.->|child status changes: Owns| inf
  rec -.->|error: retry with back-off| q
  user2["User: kubectl delete BrewbaseShop"] --> api
  api -->|garbage collector removes dependents| kids
```

*Figure 32.1: A custom resource is validated by the API server, queued by the controller's informer, reconciled into owned child objects and reported back through status.*

How to read the figure:

1. A user applies a `BrewbaseShop`. The API server validates it against the CRD's schema and CEL rules; invalid objects never reach the controller.
2. The informer's watch delivers the event; the shop's name goes on the work queue.
3. A worker calls `Reconcile`. It reads the shop and the children's current state from the cache.
4. It creates or updates the ConfigMap, Deployment and Service with the shop as controller owner. The API server stores them.
5. The Deployment controller and kubelets make Pods; as the Deployment's ready count changes, the event re-queues the owning shop (the `Owns` relationship), and the next reconcile writes the new status through the `/status` endpoint.
6. An error makes the item return to the queue with back-off. Deleting the shop makes the garbage collector remove the children.

*Alt text: Applying a BrewbaseShop passes through API validation, an informer cache and a work queue to Reconcile, which creates owned children and writes status; child changes re-queue the shop and deletion lets the garbage collector remove the children.*

### 5.1 Reading the lab's Reconcile function

The lab controller does four things, in this order, every time: (1) fetch the shop and return quietly if it is gone; (2) ensure the menu ConfigMap with the shop's menu as data; (3) ensure the Deployment with `spec.replicas` from the shop, the menu ConfigMap mounted as the web root; (4) ensure the Service; then (5) compute `phase` and `readyReplicas` from the Deployment and update status only if they changed. "Ensure" means `controllerutil.CreateOrUpdate`: fetch the object, run a mutate function that sets the desired fields, and update only if something differs.

Two details deserve attention. The Deployment's `selector` is **immutable**, so the code sets it only when the object is new (`CreationTimestamp.IsZero()`). And because the mutate function rewrites the whole container list, a real operator would use *server-side apply* or merge fields carefully, so that fields defaulted by the API server (or added by other controllers) do not cause needless updates. For a teaching operator, simplicity wins.

### 5.2 What the API server does for a custom resource

For each request the API server authenticates, authorises (RBAC applies to the new resource like any other), applies **defaults** from the schema, **prunes** unknown fields, runs **validation** (OpenAPI first, then CEL rules), and stores the object in etcd in the storage version. Because validation lives in the API server, *every* client benefits: `kubectl`, Argo CD, Terraform providers, your controller. A failed validation returns HTTP 422 with your rule's `message`, which is why writing clear messages matters.

## 6. Real-world engineering examples

These are illustrative scenarios, not claims about named companies.

**Example 1: a shop-in-a-box platform.** The Brewbase platform team publishes the `BrewbaseShop` CRD. Franchise onboarding becomes a 10-line YAML file in a Git repository synced by Argo CD (C15-L29). New shops get consistent Services, labels and probes; an upgrade of the controller changes how all shops are built, once.

**Example 2: the CRD deletion.** An engineer removes a Helm release of an operator "to clean up" and, because the chart owned the CRDs, every `Cluster` custom resource is deleted with them. The operator, still running its finalizers, deletes the databases. A restore from backup saves the day; the postmortem moves CRDs into a separate, protected Kustomization (as in C15-L30), adds `helm.sh/resource-policy: keep`, and restricts who may delete CRDs.

**Example 3: validation without a webhook.** A team replaces a custom admission webhook (a Deployment that occasionally crashed and blocked all `BrewbaseShop` writes) with three CEL rules in the CRD. Latency drops, the outage mode disappears, and the rules are reviewed with the CRD in Git.

**Example 4: operator versus Helm.** A stateless internal API with three environments does not need an operator; a Helm chart and Argo CD suffice. A replicated PostgreSQL with failover and backup scheduling does need one, because the *day-2 operations* (promote a replica, take a base backup, rotate a certificate) are procedural knowledge that a template cannot encode.

## 7. Technical demonstration

Commands are for **Linux with Docker Engine and Go**; the lab scripts run them. Outputs show shape only.

**Step 1: apply a hand-written CRD and look at it.**

```bash
kubectl apply -f files/crd/brewbaseshop-handwritten.yaml
kubectl get crd brewbaseshops.shops.brewbase.example.com
kubectl api-resources --api-group=shops.brewbase.example.com
kubectl explain brewbaseshop.spec
```

**Step 2: prove that validation works** (server-side dry run, nothing is stored).

```bash
kubectl apply --dry-run=server -f files/samples/valid-shop.yaml
kubectl apply --dry-run=server -f files/samples/invalid-name.yaml
```

```text
brewbaseshop.shops.brewbase.example.com/oak-street created (server dry run)
The BrewbaseShop "bad-name" is invalid: spec: Invalid value: "object": shopName must be lowercase letters, digits and dashes, starting with a letter
```

The second message is your CEL rule's `message`. `invalid-replicas.yaml` fails on the schema (`replicas` above the maximum), and `invalid-menu.yaml` on the menu rule.

**Step 3: scaffold the operator.**

```bash
kubebuilder init --domain brewbase.example.com --repo example.com/brewbase-operator
kubebuilder create api --group shops --version v1 --kind BrewbaseShop --resource --controller
```

Replace `api/v1/brewbaseshop_types.go` and `internal/controller/brewbaseshop_controller.go` with the lab's files, then:

```bash
make manifests generate     # CRD + RBAC from markers, DeepCopy code
make install                # apply the generated CRD (replaces the hand-written one)
make run                    # in a second terminal: the controller runs here
```

```text
INFO  Starting EventSource ... "kind source: *v1.BrewbaseShop"
INFO  Starting Controller ... "controller": "brewbaseshop"
INFO  Starting workers ... "worker count": 1
```

**Step 4: use it.**

```bash
kubectl apply -f files/samples/valid-shop.yaml
kubectl get bshop
kubectl get deploy,svc,configmap -l app.kubernetes.io/instance=oak-street
```

```text
NAME         SHOP         DESIRED   READY   PHASE   AGE
oak-street   oak-street   2         2       Ready   40s
```

**Step 5: edit and delete.**

```bash
kubectl patch bshop oak-street --type merge -p '{"spec":{"replicas":3}}'
kubectl get deploy oak-street -o jsonpath='{.spec.replicas}{"\n"}'     # 3
kubectl get deploy oak-street -o jsonpath='{.metadata.ownerReferences[0].kind}{"\n"}'   # BrewbaseShop
kubectl delete bshop oak-street
kubectl get deploy oak-street                                             # NotFound after garbage collection
```

**Step 6: break it on purpose.** Stop `make run`, scale the shop, and observe nothing happens (the CR is stored, no controller acts). Start `make run` again: the controller reconciles the backlog. That is level-triggered behaviour.

## 8. Hands-on lab

**Lab C15-LAB32: A BrewbaseShop custom resource and its controller** (`labs/LAB32_A_BrewbaseShop_Custom_Resource_And_Its_Controller/`, tier `local-k8s`, free, 90 to 120 minutes).

You write the CRD by hand with CEL rules, a status subresource and printer columns, and test that invalid specs are rejected. You then scaffold a Kubebuilder operator whose `Reconcile` creates and updates a ConfigMap, Deployment and Service per shop and reports status, run it against a kind cluster with `make run`, and verify create, edit and delete (garbage collection). Success: the lifecycle behaves as described and invalid specs are rejected. Automation level: `full` for an Ubuntu 24.04 CI runner (Docker, kind, kubectl and Go present). **Read-along path:** without Go, do steps 1 to 3 (the CRD, validation and `kubectl explain`) and read `brewbaseshop_controller.go` with the walkthrough in section 5.1.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A field you set disappears from the stored object | **Pruning**: it is not in the structural schema | Add it to the schema; check with `kubectl explain` |
| `CRD ... is invalid ... must have exactly one storage version` | None or several versions have `storage: true` | Exactly one |
| CEL rule rejected at CRD creation: "estimated rule cost exceeds budget" | Unbounded strings, lists or maps | Add `maxLength`, `maxItems`, `maxProperties` |
| Custom resource created but nothing happens | No controller running, or it lacks RBAC | `make run` / check the Deployment; read its log |
| `forbidden: ... cannot create resource "deployments"` in the controller log | Missing RBAC marker | Add the marker, `make manifests`, redeploy the role |
| Status never updates | Status subresource not enabled, or writing with `Update` on the main resource | Enable `+kubebuilder:subresource:status`; use `r.Status().Update` |
| Reconcile loops forever (tight loop) | The reconciler changes the object, which triggers itself, with no convergence | Update only on real differences; avoid writing timestamps into spec or status each time |
| `AlreadyExists` errors on every second reconcile | Create without checking | `CreateOrUpdate` or server-side apply |
| Object stuck in `Terminating` | Finalizer never removed (controller gone or failing) | Fix the controller; as a last resort, patch the finalizers away and clean up by hand |
| `no kind "BrewbaseShop" is registered for version` in Go | Missing `SchemeBuilder.Register` or `make generate` not run | Run `make generate`; check `init()` in the types file |
| Helm upgrade does not update an operator's CRD | Helm does not upgrade files in `crds/` | Apply CRDs separately (`kubectl apply --server-side -f`) |

## 10. Best practices

- Design the CR as a **small, declarative API**: what the user wants, not how to do it. Keep spec fields few and well-validated; put everything the controller learns into `status`.
- Prefer **schema and CEL validation** to admission webhooks; add defaults in the schema.
- Make reconciliation **idempotent, level-triggered and fast**; re-read, compute, apply the difference.
- Always set **owner references** on children, and use finalizers only for external resources.
- Record `observedGeneration` and conditions (`Ready`, `Progressing`) in status so tools and GitOps health checks can read it (see the Lua health check in C15-L29).
- Start at `v1alpha1`, promote deliberately, never reuse a field name with a different meaning, and plan the conversion story before the second version.
- Give the controller **least-privilege RBAC** from markers; do not default to cluster-admin.
- Protect CRDs: install them in a separate step, forbid casual deletion, back them up (C15-L35).
- Test controllers with envtest (a real API server and etcd without kubelets, shipped with Kubebuilder) and with a kind cluster before production.

## 11. Knowledge check

1. What is the required form of a CRD's `metadata.name`, and why must exactly one version be the storage version?
2. A user creates a `BrewbaseShop` but no Pods appear. List two possible reasons.
3. What does a CEL rule `self.shopName == oldSelf.shopName` do, and when does it run?
4. Explain "level-triggered" in one sentence and say why it matters when the controller restarts.
5. Your `Reconcile` returns `ctrl.Result{RequeueAfter: 30 * time.Second}, nil`. What does that mean, and when would you use it?
6. What do owner references give you in the lab's controller? Name two effects.
7. A BrewbaseShop is stuck in `Terminating`. What is the likely cause and what is the risk of removing the finalizer by hand?
8. What does enabling the status subresource change for users and for the controller?
9. You scaffold a project and edit the Go types. Which two `make` commands must you run before the CRD in the cluster reflects the change, and what does each do?
10. Which capability level would you assign to an operator that installs a database and handles minor version upgrades but not backups? Name one more feature needed for level 3.
11. List three questions you would ask before adopting a third-party operator for a production database.
12. Why can deleting a CRD be catastrophic, and name two safeguards.

Answers are in `exercises/L32_answers.md`.

## 12. Practical assignment

**Brief.** Extend `BrewbaseShop` so franchise owners can manage opening hours and a tier, and make the controller honour them.

Using the lab project:

1. Add `spec.tier` (enum `standard` or `premium`, default `standard`) and `spec.openingHours` (optional string matching `^[0-2][0-9]:[0-9]{2}-[0-2][0-9]:[0-9]{2}$`).
2. Add CEL rules: `tier` is **immutable** after creation; a `standard` shop may not have more than 3 replicas; `openingHours`, if present, must be set for `premium` shops.
3. In the controller, add the label `brewbase.example.com/tier` to the Deployment and write `openingHours` into the menu ConfigMap under the key `hours.txt` when set.
4. Add `status.observedGeneration` and update it on every successful reconcile.
5. Demonstrate with commands: a rejected tier change, a rejected 4-replica standard shop, an accepted premium shop with hours, and the new label and ConfigMap key. (Without Go: complete items 1, 2 and 5's rejections with the YAML CRD only, and describe item 3 in pseudo-code.)
6. Write a short operator evaluation of CloudNativePG (or the Prometheus Operator) using the section 4.10 checklist: five answers from its documentation with links.

**Acceptance criteria**

- Invalid objects are rejected by the API server with your messages; valid ones are accepted.
- `kubectl get bshop` shows the existing columns plus a Tier column.
- The Deployment carries the tier label and the ConfigMap has `hours.txt` for a premium shop; `status.observedGeneration` equals `metadata.generation` after reconcile.
- The evaluation answers at least five checklist questions with source links.

Hints: `exercises/L32_hints.md`. Reference solution: `exercises/L32_solution.md`.

## 13. Lesson summary

- A CRD teaches the API server a new kind; a controller gives it behaviour; together with operational knowledge they form an operator.
- CRDs need a structural schema; unknown fields are pruned; exactly one version is the storage version.
- CEL rules in `x-kubernetes-validations` enforce cross-field and transition rules inside the API server; the status subresource separates observed from desired state; printer columns make `kubectl get` useful.
- Controllers are level-triggered, idempotent loops fed by informers and a work queue; owner references give garbage collection; finalizers guard external cleanup.
- Kubebuilder generates the scaffolding: types and markers become CRD and RBAC, `make run` gives fast iteration.
- Capability levels describe how much an operator automates; verify claims by testing failure and restore.
- Judge third-party operators on maintenance, API stability, upgrade path, permissions and what deletion does to data.

## 14. Further learning

Optional, free resources:

- **The Kubebuilder Book** (Kubernetes SIG API Machinery): https://book.kubebuilder.io/ . The CronJob tutorial is the canonical walkthrough.
- **Kubernetes documentation** (Kubernetes project, CNCF): https://kubernetes.io/docs/home/ . See "Extend the Kubernetes API with CustomResourceDefinitions" and "Validation rules".
- **Kubernetes Patterns, 2nd Edition (free e-book)** (Bilgin Ibryam and Roland Huss, O'Reilly; complimentary copy hosted by Red Hat): https://www.redhat.com/rhdc/managed-files/cl-oreilly-kubernetes-patterns-ebook-399085-202306-en.pdf . Read the Controller and Operator patterns.

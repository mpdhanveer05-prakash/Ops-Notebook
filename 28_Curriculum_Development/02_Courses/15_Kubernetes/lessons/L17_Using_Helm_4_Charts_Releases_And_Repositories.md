---
id: C15-L17
course: C15
module: C15-M5
title: Using Helm 4 - charts, releases and repositories
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C15-L16]
environment: local-k8s
cost: "Free. A single-node kind cluster; the lab downloads Helm 4 and two upstream charts (metrics-server from a classic repository, Envoy Gateway from an OCI registry)."
tools: ["Helm v4.3.2", "kind v0.33.0", "kubectl", "metrics-server chart 3.14.0", "Envoy Gateway chart v1.10.0 (OCI)", "Artifact Hub"]
diagrams: []
labs: [C15-LAB17]
deprecations: [DEP-30a, DEP-30b, DEP-27]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Using Helm 4 - charts, releases and repositories

## 1. Lesson introduction

Almost everything you add to a cluster beyond your own applications arrives as a Helm chart: the metrics server, the Gateway controller you used in C15-L11, cert-manager, the monitoring stack, GitOps controllers. The installation instructions often fit on one line (`helm install ...`). The trouble starts at the second line of the story: you need to override a setting, upgrade, understand what was actually installed, undo a bad upgrade, or decide whether a chart you found on the internet is safe to run in your cluster.

**Helm** is the package manager for Kubernetes. A **chart** is a package of templates and default values. Installing a chart with your values creates a **release**: a named, versioned instance in a namespace, with a history that Helm stores in the cluster so it can upgrade and roll back. In this lesson you use charts as a consumer (C15-L18 builds your own, C15-L19 debugs releases): install, upgrade, roll back and uninstall, inspect what a release deployed, predict the effective values from the precedence rules, pull charts from OCI registries and classic repositories, and judge charts you find on Artifact Hub.

You use **Helm 4**, released in November 2025. Helm 3 is in its final period (feature releases ended in September 2026; security fixes continue until 2027-02-10), and many tutorials still describe Helm 2, with its server-side Tiller and the old `stable` repository, which are history only.

**The problem this lesson solves:** installing and operating third-party software through charts with confidence about what runs, what you changed and how to undo it.

## 2. Prerequisites

- [C15-L16](L16_Kustomize_Bases_Overlays_And_Components.md): Kustomize, so you can compare the two approaches.
- Kubernetes objects and `kubectl` basics (C15-L03), YAML.
- A kind cluster.

**Self-check:**

1. What does `kubectl get secret -n <ns>` list that Helm also uses? (Release records are stored as Secrets; see below.)
2. Which wins, a value in a file or one given on the command line, in most tools? (The command line.)
3. What is the difference between a version and an appVersion in a package? (The package's own version versus the version of the software inside it.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install, upgrade, roll back and uninstall releases with Helm 4 and inspect what a release deployed.
2. Override chart values with files and flags and predict the effective values from the precedence rules.
3. Pull charts from OCI registries and classic repositories, find maintained charts on Artifact Hub and assess their quality.
4. Explain the Helm 4 changes relevant to users and the Helm 3 support timeline.

## 4. Conceptual explanation

### 4.1 Four words: chart, release, revision, repository

- A **chart** is a directory (or a `.tgz` archive) containing `Chart.yaml` (name, version, description), `values.yaml` (default settings), `templates/` (Kubernetes YAML with Go template placeholders) and optionally `charts/` (dependencies), `crds/` and a values schema. Its **version** is the chart's own version; its **appVersion** is the version of the application packaged (the two move independently).
- A **release** is one installation of a chart under a name, in a namespace: `helm install metrics-server ...` creates the release `metrics-server`. You can install the same chart many times with different release names and values (dev and prod, for example).
- A **revision** is a numbered version of a release. The first install is revision 1; every `upgrade` or `rollback` creates a new revision (a rollback to revision 1 becomes revision N+1 with revision 1's content).
- A **repository** is where charts are published: a classic HTTP repository (a web server with an `index.yaml` listing chart versions and download URLs) or an **OCI registry** (the same registries that hold container images, addressed as `oci://...`).

### 4.2 Where Helm keeps a release: Secrets

Helm 3 and 4 have **no server-side component** (Helm 2's Tiller is gone). After every operation the Helm client writes a **release record** into the cluster as a Secret in the release's namespace, named `sh.helm.release.v1.<release>.v<revision>`, of type `helm.sh/release.v1`, with labels such as `owner=helm`, `name=<release>`, `status=<state>` and `version=<revision>`. The Secret's data is the compressed, encoded release: chart metadata, the values used, the rendered manifest and the status. This is why `helm history` and `helm rollback` work from any machine with cluster access, and why **deleting those Secrets by hand makes Helm forget the release** while leaving the objects running. Treat them as the release database. They also contain your values, including any secrets you passed, so protect read access to Secrets in those namespaces.

### 4.3 The core commands

```bash
helm install <release> <chart> [flags]      # create a release
helm upgrade <release> <chart> [flags]      # new revision with new chart version or values
helm upgrade --install <release> <chart>    # install if absent, otherwise upgrade (idempotent: use in automation)
helm rollback <release> [revision]          # new revision with the content of an earlier one
helm uninstall <release>                    # delete the release's objects and records
helm list -A                                # releases in all namespaces
helm history <release>                      # revisions with status and description
helm status <release>                       # state, notes
```

Flags you will use constantly: `-n <namespace>` (the release's namespace), `--create-namespace`, `--version <chart version>` (**always pin it**), `-f <file>` and `--set key=value` (values), `--wait` and `--timeout 5m` (wait until resources are ready), `--dry-run` (render without installing; use `--dry-run=server` to validate against the API server), and `--kube-context <ctx>`.

**Inspecting what a release did:**

```bash
helm get values <release>            # only the values YOU supplied
helm get values <release> -a         # all effective values (chart defaults merged with yours)
helm get manifest <release>          # the YAML that was applied
helm get notes <release>             # the chart's post-install notes
helm get hooks <release>             # hook resources (C15-L18)
helm get all <release>               # everything
helm show chart|values|readme <chart>   # look at a chart before installing it
helm template <release> <chart> -f ...  # render locally, no cluster
```

`helm show values` is the documentation of what you can configure, and the first thing to read about any chart. `helm template` shows exactly what would be applied, so it is also how you review a chart's output (and how you could feed it to Kustomize or `kubeconform`).

### 4.4 Values and precedence

A chart's defaults live in its `values.yaml`. You override them layer by layer, and **later layers win**:

1. The chart's own `values.yaml` (lowest priority). Values of a **subchart** (dependency) are set under the subchart's name in the parent's values.
2. Files passed with `-f`/`--values`, **in the order given**: the last file wins for a key both define. (Helm 4 also accepts several YAML documents in one values file.)
3. Command-line **set flags**, applied on top of all files: `--set a.b=c` (typed: `true`, `3` and `null` become boolean, integer and null), `--set-string a.b=007` (always a string), `--set-file a.b=path` (the file's content as the value), `--set-json`. Within each of these the right-most occurrence wins.

Maps merge key by key; **lists are replaced whole**, not merged: overriding `args` with a one-element list discards the chart's default list. That surprises people: to add one argument you must supply the complete list.

Worked example. Chart default `replicas: 1`. File `a.yaml` has `replicas: 2`; file `b.yaml` has `replicas: 3`.

| Command | Effective `replicas` | Why |
|---|---|---|
| `-f a.yaml` | 2 | file overrides default |
| `-f a.yaml -f b.yaml` | 3 | later file wins |
| `-f b.yaml -f a.yaml` | 2 | later file wins |
| `-f b.yaml --set replicas=4` | 4 | `--set` wins over files |
| `-f a.yaml --set replicas=4 -f b.yaml` | 4 | all files are merged first, then `--set` |

Type traps: `--set image.tag=1.10` becomes the number 1.1 (YAML number) in some templates; use `--set-string image.tag=1.10`. A comma in `--set` separates items; escape it (`\,`) or use a file. Because command-line values are easy to lose, **prefer values files in Git** and keep `--set` for one-off or secret-injected values in pipelines.

**What changed.** Helm 4 accepts multi-document values files and handles typed values the same way; check `helm upgrade --help` for the flags of your version.

### 4.5 Upgrade, rollback and what "values reuse" means

On `helm upgrade`, Helm computes the new manifest from the chart and the values **you pass this time**. By default it does **not** remember earlier `--set` flags: if you installed with `--set replicas=3` and upgrade without it, `replicas` goes back to the chart default. Two flags change this (`--reuse-values`, which reuses the previous release's values and ignores new chart defaults, and `--reset-then-reuse-values`), but both hide state in the cluster and cause surprises when the chart adds new defaults. The robust pattern: **every upgrade passes the full set of values files from Git.**

`helm rollback <release> <revision>` re-applies the stored manifest of that revision as a new revision. It rolls back the **objects Helm manages**; it cannot roll back things Helm does not own (data in a database, CRDs, a schema migration that already ran). `helm history` shows statuses: `deployed`, `superseded` (replaced by a newer revision), `failed`, `uninstalled` (with `--keep-history`), `pending-install`, `pending-upgrade`, `pending-rollback` (an operation is running or was interrupted; C15-L19).

**CRDs.** If a chart ships CustomResourceDefinitions in its `crds/` directory, Helm installs them on first install, but it **does not upgrade or delete them** on later operations. Charts that need CRD upgrades document a separate step or use templates with a flag. Know this before you upgrade operators such as cert-manager or Envoy Gateway.

### 4.6 Repositories and OCI registries

**Classic repository:**

```bash
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo update
helm search repo metrics-server --versions | head
helm install metrics-server metrics-server/metrics-server --version 3.14.0 -n kube-system
```

`repo add` stores a name and URL locally; `repo update` downloads each repository's `index.yaml`; `search repo` reads the local cache. Repository names are local nicknames, so two people can use different names for the same URL.

**OCI registry:**

```bash
helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 -n envoy-gateway-system --create-namespace
helm pull oci://docker.io/envoyproxy/gateway-helm --version v1.10.0     # downloads the .tgz
helm show values oci://docker.io/envoyproxy/gateway-helm --version v1.10.0
helm registry login <registry-domain>      # for private registries
```

With OCI there is **no `repo add`**: the chart reference is the full address and `--version` selects the tag. This is the direction of travel: charts are stored next to images, authenticate the same way and can be signed and scanned with the same tools. In Helm 4, `helm registry login` takes only the registry **domain name**, not a full URL, and you can install by **digest** (`oci://...@sha256:...`) so that a tag cannot be silently replaced.

**Pin everything.** `helm install` without `--version` takes the newest chart, which makes an installation unrepeatable and an upgrade a surprise. Record the chart version (and, for production, the digest) in the files you keep in Git.

### 4.7 Finding charts and judging them: Artifact Hub

**Artifact Hub** (artifacthub.io) is the public index of charts (and other cloud-native packages) from many repositories. A chart on Artifact Hub is *listed*, not *endorsed*: anyone can publish one. Before you run a chart in your cluster, judge it as you would any dependency that gets cluster-level access:

| Question | Where to look | Warning sign |
|---|---|---|
| Who maintains it? Is it the project itself? | Publisher badges ("Verified publisher", "Official"), the chart's source repository and `maintainers` | A third party repackaging someone else's software with no connection to the project |
| Is it alive? | Date and frequency of the latest releases; open issues and pull requests; the `appVersion` compared with the application's current release | No release for a year; `appVersion` several versions behind |
| Where do its **images** come from? | `helm show values`, `helm template | grep image:`; Artifact Hub "Containers images" section | Unmaintained or unpatched image repositories (see below), unpinned `latest`, images from unknown registries |
| What does it install? | `helm template` and read it: RBAC (`ClusterRole`, wildcard verbs), `hostNetwork`, `privileged`, CRDs, webhooks | Cluster-admin bindings the software does not need; privileged pods |
| Is it documented and configurable? | `README`, `values.yaml` comments, a `values.schema.json` | A thousand undocumented values |
| Is it signed? Has it been scanned? | Artifact Hub security report; provenance (`.prov`) or Cosign signatures | None, in a security-sensitive context |
| Licence | Chart and application licences | Non-open licences you cannot accept |

**Bitnami.** For years the most-used charts for databases and brokers came from Bitnami, with Bitnami-built images. In 2025 the catalogue changed (DEP-27): versioned images moved to an unpatched `bitnamilegacy` repository, and the free tier is limited to hardened "latest" images. A pinned Bitnami chart that references old image tags is therefore a supply-chain risk. Alternatives: the project's **own** chart or manifests (cert-manager, Envoy Gateway, metrics-server, Argo CD and Flux publish theirs), an **operator** (CloudNativePG for PostgreSQL, the RabbitMQ Cluster Operator, C15-L14), or a chart from a maintained community project whose images are upstream. Some projects publish only a plain manifest (the RabbitMQ Cluster Operator ships a release `cluster-operator.yml`); applying it with `kubectl` or wrapping it in Kustomize is a legitimate choice, and you can still manage it with Helm by writing a small chart yourself (C15-L18).

### 4.8 Helm 4 for people who know Helm 3

Helm 4 (first released in November 2025) keeps charts, releases and most commands compatible; you rarely need to change a chart. The changes that matter to a user:

- **Server-side apply.** New installs use Kubernetes server-side apply by default, so conflicts with other field managers are visible and ownership of fields is tracked. Upgrades and rollbacks keep the method the release already used, so releases created with Helm 3 stay on client-side apply unless you choose `--server-side`.
- **Better waiting.** Readiness waiting is built on `kstatus`-style status watching instead of the older polling logic, which handles more resource kinds and removes some races. `--wait` and `--timeout` remain; the strategy can be chosen (check `helm install --help` for the accepted values on your version).
- **Renamed flags.** `--atomic` is now `--rollback-on-failure` and `--force` is `--force-replace`. The old names still work with a deprecation warning, so older scripts keep running; update them.
- **Post-renderers are plugins.** You can no longer pass an executable path directly; you pass the name of a post-renderer plugin.
- **Plugins and SDK.** A reworked plugin system (including an optional WebAssembly runtime), a stable Go SDK, and more detailed errors. Plugins you use must support Helm 4.
- **Registry and digests.** `helm registry login` takes a domain, and charts can be installed by digest.
- **Charts v3 is experimental** (behind an environment variable); real charts still use `apiVersion: v2`.

**Support timeline (DEP-30b).** Helm 4.0.0 was released on 2025-11-12. Helm 3 received its last feature release in September 2026 and **security fixes until 2027-02-10**; after that Helm 3 is unsupported. Plan to move CI images, developer machines and automation (including GitOps controllers that embed Helm) to Helm 4 well before February 2027. **History only:** Helm 2 (Tiller, a privileged server component) ended in 2020, and the `stable` and `incubator` repositories were retired and archived (DEP-30a); never follow instructions that use `helm init` or `stable/...` charts.

## 5. Architecture and working principles

How an install actually happens, which explains the errors you will see:

1. **Locate and load the chart**: from a repository index, an OCI registry, a local directory or an archive; resolve and verify dependencies.
2. **Merge values**: chart defaults, then files in order, then set flags; validate against `values.schema.json` if the chart has one (the schema rejects wrong types and unknown keys when it forbids them).
3. **Render**: run the Go templates with the merged values and release information (`.Release.Name`, `.Release.Namespace`, `.Chart`, `.Capabilities`) to produce Kubernetes YAML. Rendering errors stop here, before the cluster is touched.
4. **Run hooks** such as `pre-install` Jobs (C15-L18).
5. **Apply** the manifests to the cluster (server-side apply by default for new Helm 4 installs), creating the release record Secret in state `pending-install`.
6. **Wait** if `--wait` was given, until the resources are ready or the timeout expires.
7. **Mark the release `deployed`** (or `failed`), and store the record.

An upgrade does the same with a three-way comparison between the previous manifest, the live state and the new manifest, so changes made by hand to managed objects can be overwritten or can conflict. This is why "edit the live object, ignore Helm" and "Helm owns it" do not mix: if you change a Helm-managed object by hand, the next upgrade either reverts it or fails.

## 6. Real-world engineering examples

**Pinned versus latest.** A cluster's monitoring stack is installed with `helm install ... ` and no version. Six months later, an engineer runs `helm upgrade` for an unrelated reason and receives two major chart versions, with renamed values; dashboards break. The team now keeps chart versions and values files in Git and upgrades deliberately.

**The forgotten `--set`.** A release was installed with `--set replicas=3`. A later upgrade from a pipeline runs without it and drops the service to one replica at peak. Moving every override into a values file under version control removed the class of mistake.

**Evaluating a chart.** The team needs Redis-compatible caching. Artifact Hub offers a dozen charts. They rule out the Bitnami chart (legacy images), rule out one chart whose last release was 18 months ago, and choose between the project's own chart and an operator by reading `helm template` output and the RBAC it installs. Writing the evaluation down in a short decision record means the next team does not repeat it.

**A forced Helm 4 move.** A platform team's CI image still ships Helm 3. With security fixes ending 2027-02-10, they schedule the upgrade: replace `--atomic` with `--rollback-on-failure`, check plugins, run every chart's `helm template` under both versions and compare the output.

## 7. Technical demonstration

Linux commands against the lab cluster; shapes only.

```bash
helm version --short
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo update
helm show values metrics-server/metrics-server --version 3.14.0 | head -40
helm template ms metrics-server/metrics-server --version 3.14.0 -n kube-system | grep -E "^kind:|replicas:|image:"
```

Look at the chart before installing it. Then:

```bash
cat > values-base.yaml <<'YAML'
args:
  - --kubelet-insecure-tls
YAML
helm install metrics-server metrics-server/metrics-server --version 3.14.0 -n kube-system -f values-base.yaml --wait --timeout 5m
helm list -A
helm get values metrics-server -n kube-system
helm get values metrics-server -n kube-system -a | head
helm get manifest metrics-server -n kube-system | grep -E "^kind:"
kubectl -n kube-system get secret -l owner=helm
```

`--kubelet-insecure-tls` is needed on kind because the node kubelets use self-signed certificates; never use it on a real cluster. The Secret listing shows `sh.helm.release.v1.metrics-server.v1`. Upgrade and roll back:

```bash
cat > values-prod.yaml <<'YAML'
resources:
  requests: {cpu: 50m, memory: 64Mi}
YAML
helm upgrade metrics-server metrics-server/metrics-server --version 3.14.0 -n kube-system -f values-base.yaml -f values-prod.yaml --wait
helm history metrics-server -n kube-system
helm rollback metrics-server 1 -n kube-system --wait
helm history metrics-server -n kube-system
```

```text
REVISION  STATUS      DESCRIPTION
1         superseded  Install complete
2         superseded  Upgrade complete
3         deployed    Rollback to 1
```

The upgrade passes **both** files each time. After the rollback, revision 3 has revision 1's content: `helm get values` no longer shows the resource requests. Predicting values:

```bash
helm template ms metrics-server/metrics-server --version 3.14.0 -f a.yaml -f b.yaml | grep "replicas:"
helm template ms metrics-server/metrics-server --version 3.14.0 -f b.yaml -f a.yaml | grep "replicas:"
helm template ms metrics-server/metrics-server --version 3.14.0 -f a.yaml --set replicas=4 | grep "replicas:"
```

Write your prediction first, then run it; the `replicas` key of this chart is top-level. An OCI install and pull:

```bash
helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 -n envoy-gateway-system --create-namespace --wait --timeout 5m
helm pull oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 --untar
ls gateway-helm
```

`--untar` unpacks the chart so you can read `Chart.yaml`, `values.yaml`, `templates/` and `crds/`.

| Common error | Cause | Fix |
|---|---|---|
| `Error: INSTALLATION FAILED: cannot re-use a name that is still in use` | A release of that name exists in the namespace | `helm list -n <ns>`; use `upgrade --install` |
| `Error: UPGRADE FAILED: "x" has no deployed releases` | Release exists only as failed/pending | `helm history`; C15-L19 |
| `Error: failed to download "..."` / 404 | Wrong chart name or version, or repo not updated | `helm repo update`; `helm search repo --versions` |
| `unable to build kubernetes objects from release manifest` | Invalid rendered YAML or missing CRD | `helm template` and read the error line |
| `Error: Kubernetes cluster unreachable` | Wrong `--kube-context` or kubeconfig | `kubectl config current-context` |
| Pods not ready with metrics-server on kind | Missing `--kubelet-insecure-tls` | Add it in a values file |

## 8. Hands-on lab

**C15-LAB17: Install platform add-ons with Helm** (local-k8s, free, 60-75 minutes). Folder: `labs/LAB17_Install_Platform_Add_Ons_With_Helm/`. You install **metrics-server** from its classic repository and **Envoy Gateway** from an OCI registry on a kind cluster, override values with layered files, upgrade, roll back, and inspect history and stored manifests. Before running `helm template`/`helm get values` you write down the predicted effective value of `replicas` for three override combinations in `predictions.txt`; `check.sh` computes the real values and compares. The syllabus names the RabbitMQ Cluster Operator as the second add-on; its maintainers publish a plain release manifest and no official chart that this course could verify, so the lab uses Envoy Gateway for the OCI part and treats the RabbitMQ operator as the chart-evaluation exercise of the assignment. The scripts were written without Docker or Helm and have not been run end to end.

## 9. Common mistakes and troubleshooting

| Mistake | Effect | Remedy |
|---|---|---|
| Installing without `--version` | Unrepeatable installs | Pin chart versions (and digests) |
| Losing `--set` flags on upgrade | Values revert | Values files in Git; pass all files every time |
| `--reuse-values` as a habit | Hidden state, ignored new defaults | Explicit files |
| Deleting release Secrets to "reset" | Helm forgets objects that still run | `helm uninstall`, or follow C15-L19 |
| Editing Helm-managed objects by hand | Reverted or conflicting upgrades | Change values, not live objects |
| Overriding a list with one element | Default list lost | Supply the complete list |
| `--set image.tag=1.10` | Becomes 1.1 | `--set-string` |
| Expecting CRDs to upgrade with the chart | Old CRDs remain | Apply CRDs separately as documented |
| Trusting Artifact Hub listings blindly | Unmaintained or risky charts | Evaluate maintainers, images, RBAC |
| Old tutorials with Tiller, `stable/`, `helm init`, Bitnami pinned images | Does not work or unsafe | Helm 4, upstream charts, operators |

## 10. Best practices

- Pin chart versions; use digests for OCI charts where the tooling allows.
- Keep values files in Git, one per environment, and pass them all on every `upgrade --install`.
- Use `helm template` and `--dry-run=server` to review before applying; read `helm show values` first.
- Use `--wait --timeout` and, in automation, `--rollback-on-failure`.
- Treat release Secrets as sensitive; limit who can read them.
- Evaluate third-party charts: publisher, release cadence, image sources, RBAC, signatures.
- Prefer upstream images and operators over unmaintained catalogues (DEP-27).
- Run Helm 4 in CI and on laptops; plan out of Helm 3 before 2027-02-10.
- Record each add-on's chart, version, values and reason in a short inventory.

## 11. Knowledge check

1. Define chart, release and revision. How many releases and revisions exist after you install a chart once, upgrade twice and roll back once?
2. Where does Helm 4 store release state, and what happens if someone deletes the release Secrets?
3. A chart's default is `replicas: 1`. `a.yaml` sets 2, `b.yaml` sets 3. What is the effective value for (a) `-f b.yaml -f a.yaml`, (b) `-f a.yaml --set replicas=5 -f b.yaml`?
4. Why can `--set image.tag=1.10` cause a wrong tag, and what do you use instead?
5. A chart default has `args: [--a, --b]`. You supply `args: [--c]`. What is the effective list?
6. You installed with `--set replicas=3`; a pipeline runs `helm upgrade` without it. What is the replica count and what is the robust fix?
7. Give the commands to install a chart from an OCI registry and from a classic repository, and name one thing that differs.
8. List four checks you make before installing a chart you found on Artifact Hub.
9. Name three Helm 4 changes that affect users and state the Helm 3 security-fix end date.
10. A `helm rollback` restores the objects. Name two things it cannot undo.
11. Why is `kubectl delete secret sh.helm.release.v1...` a bad way to "remove" a release?
12. Why should the Bitnami chart with old pinned image tags not be used for a new Redis-compatible cache?

Answers: `exercises/L17_answers.md`.

## 12. Practical assignment

**Scenario.** The Brewbase platform team needs add-ons in every cluster and wants them installed repeatably.

**Task.** Complete C15-LAB17. Deliver `addons.md` containing (1) for each add-on: chart, repository or OCI address, pinned version, values files, namespace; (2) your three `replicas` predictions, the real values and a sentence explaining any miss; (3) the `helm history` after upgrade and rollback with a one-line explanation of each revision; (4) an Artifact Hub-style **evaluation of the RabbitMQ Cluster Operator options** (plain release manifest versus any chart you find): maintainer, release cadence, image source, RBAC installed, your decision. Keep your values files.

**Acceptance criteria** (`check.sh`): Helm 4 in use; releases `metrics-server` (kube-system) and `eg` (envoy-gateway-system) are `deployed`; `metrics-server` has at least three revisions with the last a rollback; `kubectl top nodes` works; `predictions.txt` matches the effective values computed by `helm template`; release Secrets exist; `addons.md` exists. Hints: `exercises/L17_hints.md`; solution: `exercises/L17_solution.md`.

## 13. Lesson summary

- A chart is the package, a release an installed instance, a revision one version of the release; release records live in Secrets.
- Core commands: install, upgrade --install, rollback, uninstall, list, history, status, and get/show/template for inspection.
- Values: chart defaults, then files in order, then set flags; maps merge, lists are replaced; use values files and `--set-string` for strings.
- Always pin chart versions; pass all values on every upgrade; avoid `--reuse-values`.
- OCI charts use `oci://` and `--version`; classic repositories use `repo add` and `repo update`.
- Judge Artifact Hub charts by maintainer, activity, image sources, RBAC and signatures; avoid unmaintained Bitnami images (DEP-27).
- Helm 4: server-side apply for new installs, better waiting, renamed flags, plugin post-renderers; Helm 3 security fixes end 2027-02-10; Helm 2 and Tiller are history.

## 14. Further learning

Optional.

- **Helm documentation** (Helm project, CNCF graduated): https://helm.sh/docs/ - the chart, values and command references.
- **Kubernetes documentation** (Kubernetes project): https://kubernetes.io/docs/home/ - server-side apply and field ownership concepts.
- **Kustomize** (Kubernetes project): https://kubernetes.io/docs/tasks/manage-kubernetes-objects/kustomization/ - for combining Helm output with overlays.

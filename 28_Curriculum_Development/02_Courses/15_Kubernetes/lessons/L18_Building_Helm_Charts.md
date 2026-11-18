---
id: C15-L18
course: C15
module: C15-M5
title: Building Helm charts
level: advanced
type: hands-on
estimated_minutes: 180
prerequisites: [C15-L17]
environment: local-k8s
cost: "Free. A single-node kind cluster and a local OCI registry container (registry:2) on the Docker host."
tools: ["Helm v4.3.2", "kind v0.33.0", "kubectl", "chart-testing v3.15.0 (optional)", "kubeconform v0.8.0 (optional)", "registry:2"]
diagrams: [C15-D14]
labs: [C15-LAB18]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Building Helm charts

## 1. Lesson introduction

Kustomize (C15-L16) is excellent when the only audience for your manifests is your own team. The moment another team, or another hundred clusters, needs to install Brewbase with its own settings, patching starts to feel like asking people to edit your source code. They want a package: one versioned artifact with documented settings, validated inputs, a way to test that the install works, and an upgrade path. That package is a Helm chart.

A chart is also easy to get wrong. Templates produce YAML by string substitution, so a missing space changes meaning; a clever helper can render something that looks right and is rejected by the API server; a label added to a selector breaks every upgrade; and a typo in a values file is silently ignored. This lesson teaches the template language enough to write correct charts, and the habits that keep charts maintainable: helpers for names and labels, a values schema that rejects mistakes early, hooks for migrations, tests that prove an install works, linting in CI, and semantic versions.

You build a chart for Brewbase's services (`web`, `orders-api`, `inventory-api`, `worker`), with a ConfigMap, references to a Secret, an optional HPA and an optional Gateway API route, validate it with a values schema, add a pre-upgrade migration hook and a `helm test`, package it, publish it to a local OCI registry and install it into two namespaces with different values.

**The problem this lesson solves:** packaging a multi-service application so that other people can install it safely, with settings you control and mistakes caught before they reach a cluster.

## 2. Prerequisites

- [C15-L17](L17_Using_Helm_4_Charts_Releases_And_Repositories.md): releases, values precedence, repositories and OCI.
- [C15-L16](L16_Kustomize_Bases_Overlays_And_Components.md): the comparison between patching and templating.
- C09-L10 is useful for semantic versioning and releases in Git; this lesson restates what it needs.
- The workload and Service YAML from C15-L04 to C15-L09.

**Self-check:**

1. What does YAML do with a string that starts with a number, like `1.10`, when it is not quoted? (It is read as a number, 1.1.)
2. What does a Deployment's `spec.selector` have to match? (The labels in its pod template.)
3. What are the three numbers in a semantic version, and when does each change? (MAJOR for breaking changes, MINOR for compatible features, PATCH for compatible fixes.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Build a chart for a multi-service application with templates, helpers, values and a `values.schema.json`.
2. Use Go templating (`include`, `tpl`, `range`, `with`, `required`, `default`) and named templates without producing invalid YAML.
3. Add chart dependencies, hooks and `helm test`, and lint and test charts with `helm lint` and chart-testing.
4. Package, version and publish a chart to an OCI registry following semantic versioning.

## 4. Conceptual explanation

### 4.1 Chart layout

```text
brewbase/
  Chart.yaml            # metadata: name, version, appVersion, dependencies
  values.yaml           # defaults, documented
  values.schema.json    # JSON Schema that validates all values
  .helmignore           # files to leave out of the package
  templates/
    _helpers.tpl        # named templates (names, labels); files starting with _ render nothing
    configmap.yaml
    deployment.yaml
    service.yaml
    hpa.yaml
    httproute.yaml
    migration-job.yaml  # a hook
    NOTES.txt           # printed after install (a template too)
    tests/
      test-connection.yaml
  charts/               # packaged dependencies (after helm dependency update)
  crds/                 # CRDs installed once, never upgraded by Helm
```

`Chart.yaml` for this lesson:

```yaml
apiVersion: v2
name: brewbase
description: The Brewbase ordering system (web, orders-api, inventory-api, worker)
type: application
version: 0.1.0        # the chart's version: bump on every change to the chart
appVersion: "1.0.0"   # the version of the application it deploys: a string
```

`apiVersion: v2` is the chart format for Helm 3 and 4 (Charts v3 is experimental). **version and appVersion are independent**: a fix to a template bumps `version` (0.1.1) without touching `appVersion`; releasing a new application build changes `appVersion` and normally `version` as well, because the chart output changed. `type: library` marks a chart that only provides named templates for others to include.

### 4.2 The template language in the amount you need

Templates are Go templates with the Sprig function library added. Everything between `{{` and `}}` is an action; everything else is copied literally. The dot `.` is the current context. At the top of a template file it is the root object with:

| Object | Content |
|---|---|
| `.Values` | The merged values |
| `.Release` | `.Name`, `.Namespace`, `.IsInstall`, `.IsUpgrade`, `.Revision`, `.Service` (always `Helm`) |
| `.Chart` | The contents of `Chart.yaml` (`.Chart.Name`, `.Chart.Version`, `.Chart.AppVersion`) |
| `.Capabilities` | Cluster information: `.Capabilities.KubeVersion`, `.Capabilities.APIVersions.Has "..."` |
| `.Template` | `.Name` and `.BasePath` of the current template |

**Printing values.** `{{ .Values.config.logLevel }}` prints a value. Wrap strings that must stay strings in `quote`: `{{ .Values.image.tag | quote }}` (so `1.10` stays `"1.10"`).

**Pipelines and functions.** `{{ .Values.name | default "brewbase" | upper | quote }}` passes a value through functions, left to right. Functions you will use constantly: `default`, `quote`, `required`, `toYaml`, `nindent`, `indent`, `include`, `tpl`, `trunc`, `trimSuffix`, `replace`, `printf`, `sha256sum`, `dict`, `list`, `hasKey`, `empty`.

**Conditionals.** `{{- if .Values.autoscaling.enabled }} ... {{- end }}`. In Go templates, empty values (`false`, `0`, `""`, empty list or map, nil) are false.

**`with`** sets the dot to a value if it is not empty, and skips the block otherwise:

```yaml
{{- with .Values.resources }}
resources:
  {{- toYaml . | nindent 2 }}
{{- end }}
```

Inside a `with` (or `range`) the dot changes, so the root object is no longer `.`; use the variable `$`, which always refers to the root (`$.Release.Name`).

**`range`** loops over a list or a map:

```yaml
{{- range $name, $svc := .Values.services }}
# one block per service; $name is the key, $svc the value, $ the root
{{- end }}
```

**`required`** stops rendering with an error message when a value is missing: `{{ required "dbSecretName must be set" .Values.dbSecretName }}`. Use it for values with no sensible default.

**`default`** supplies a fallback. Note that it treats `0` and `false` as empty, so `{{ default 1 .Values.replicas }}` replaces an intended `0` with `1`; check explicitly with `hasKey` when zero is meaningful.

**`include` and named templates.** A named template is defined with `define` (usually in `_helpers.tpl`) and used with `include`, which returns a string you can pipe:

```yaml
{{- define "brewbase.fullname" -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
```

Use `include`, **not** the `template` action, when you need to pipe the output (for example into `nindent`), because `template` cannot be piped. Names of defined templates are global across the chart *and its subcharts*, so prefix them with the chart name (`brewbase.labels`).

**`tpl`** evaluates a string as a template: `{{ tpl .Values.extraConfig . }}`. It lets users put template expressions in values (for example `host: "{{ .Release.Name }}.example.com"`). Use it sparingly: it makes values harder to reason about and to validate.

### 4.3 Whitespace and indentation: where charts break

YAML is indentation-sensitive and templates produce text, so the two most common bugs are whitespace and indentation.

- **Whitespace control.** `{{-` trims whitespace (including newlines) **before** the action; `-}}` trims after. Without them, a template line that contains only an action leaves a blank line (harmless) or, worse, joins lines. The convention is to start block-level actions with `{{-`.
- **`toYaml | nindent N`.** `toYaml` converts a value to YAML text; `nindent N` adds a newline and indents every line by N spaces. Together they insert a nested block at the right depth. `indent N` (without the newline) is for when the preceding text already ends the line.

```yaml
      containers:
        - name: api
          {{- with .Values.resources }}
          resources:
            {{- toYaml . | nindent 12 }}
          {{- end }}
```

- **Quoting.** Strings with colons, leading `-`, `#`, `{` or looking like numbers or booleans must be quoted. `{{ .Values.x | quote }}` is the habit.
- **Empty values.** An empty map renders as `{}`, an empty list as `[]`. Rendering `key:` with nothing after it yields a null, which may or may not be what you intend.

You find these mistakes with `helm template`, which prints the rendered output (and `--debug` for the error line), and by passing the output through a validator.

### 4.4 Labels and the immutable selector pitfall

A standard helper emits consistent labels:

```yaml
{{- define "brewbase.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}
```

and a **separate**, smaller helper provides the *selector* labels:

```yaml
{{- define "brewbase.selectorLabels" -}}
app.kubernetes.io/name: {{ .root.Chart.Name }}
app.kubernetes.io/instance: {{ .root.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}
```

The separation is not tidiness, it is correctness. A Deployment's `spec.selector` is **immutable** after creation. If the selector contained the chart version (`helm.sh/chart`) or `appVersion`, every chart upgrade would change the selector and fail with `field is immutable`. Selector labels must stay constant for the life of the release: release name, component and chart name only. C15-L19 shows how to recover when someone breaks this.

### 4.5 Values design and the schema

Good values files are **structured, documented and conservative**:

- Group by component (`services.orders-api.replicas`), not by Kubernetes kind.
- Provide safe defaults so that `helm install` works with no overrides; use `required` only for what cannot have a default (such as the name of a Secret).
- Document each value with a comment, in the style `# -- description` that tools like helm-docs read.
- Do not expose every field of every Kubernetes object ("kitchen-sink values"); expose what users genuinely vary, plus an escape hatch for `resources`, `affinity` and `tolerations`.
- Never put secrets in values defaults; take the **name of an existing Secret** and reference it.

**`values.schema.json`** is a JSON Schema (draft-07) file in the chart root. Helm validates the merged values against it on `install`, `upgrade`, `template` and `lint`, and fails before rendering when they do not match. It gives you type checking, ranges, enumerations, required keys and, with `additionalProperties: false`, **rejection of misspelt keys**, which otherwise vanish silently (a topic in C15-L19):

```json
{
  "$schema": "http://json-schema.org/draft-07/schema#",
  "type": "object",
  "additionalProperties": false,
  "required": ["services", "dbSecretName"],
  "properties": {
    "dbSecretName": {"type": "string", "minLength": 1},
    "config": {
      "type": "object",
      "properties": {"logLevel": {"enum": ["debug", "info", "warn", "error"]}}
    },
    "services": {
      "type": "object",
      "additionalProperties": {
        "type": "object",
        "required": ["replicas", "port"],
        "properties": {
          "replicas": {"type": "integer", "minimum": 0},
          "port": {"type": "integer", "minimum": 1, "maximum": 65535}
        }
      }
    }
  }
}
```

A schema is also documentation: editors can use it to autocomplete and flag mistakes. The cost is maintenance and strictness: with `additionalProperties: false` at the top, a user cannot add a key you did not list, and subchart values must be declared too.

### 4.6 Dependencies and library charts

A chart can depend on other charts, declared in `Chart.yaml`:

```yaml
dependencies:
  - name: valkey
    version: "1.2.3"
    repository: "oci://registry.example.com/charts"
    condition: valkey.enabled
```

`helm dependency update` downloads them into `charts/` and writes `Chart.lock` (pinned versions and digests); `helm dependency build` rebuilds from the lock. A subchart receives the values under its own name (`valkey:` in the parent's values) and the **`global:`** values block is visible to every subchart. `condition` turns a dependency on or off from values; `alias` allows the same chart twice under different names. A **library chart** (`type: library`) contains only named templates, a way to share helpers (labels, probes, standard Deployments) across many charts. Dependencies are powerful and cost you control: a subchart's templates, defaults and bugs become part of your chart. For infrastructure like databases, an operator (C15-L14) is usually a better dependency than a database subchart.

### 4.7 Hooks

A **hook** is a resource with annotations that tells Helm to create it at a specific point in the release lifecycle rather than as part of the normal manifest:

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: {{ include "brewbase.fullname" . }}-migrate
  annotations:
    "helm.sh/hook": pre-install,pre-upgrade
    "helm.sh/hook-weight": "0"
    "helm.sh/hook-delete-policy": before-hook-creation,hook-succeeded
```

| Hook | Runs |
|---|---|
| `pre-install`, `post-install` | Before / after the release's resources are created on install |
| `pre-upgrade`, `post-upgrade` | Before / after resources are updated on upgrade |
| `pre-delete`, `post-delete` | Around uninstall |
| `pre-rollback`, `post-rollback` | Around rollback |
| `test` | Only when `helm test` is run |

Helm waits for hook Jobs and Pods to complete before continuing; a failed hook fails the operation (and, for `pre-upgrade`, leaves the old release running). **`hook-weight`** orders hooks of the same kind (ascending). **`hook-delete-policy`** controls clean-up: `before-hook-creation` (delete the previous instance when the hook runs again, **the default**), `hook-succeeded` (delete after success) and `hook-failed` (delete after failure, which also removes the evidence you need to debug; keep failed Jobs for diagnosis by omitting it).

Three cautions. A hook is **not managed** as part of the release: `helm uninstall` does not delete leftover hook resources unless a delete policy does. Hooks run on every upgrade, so a migration hook must be **idempotent** (safe to run twice). And a `pre-install` hook runs before the chart's own resources exist, so it cannot rely on a ConfigMap or Service from the same chart (use `"helm.sh/hook-weight"` with a hook ConfigMap, or avoid the dependency).

### 4.8 `helm test`

A test is a Pod (or Job) in `templates/tests/` with the annotation `"helm.sh/hook": test` that exits 0 on success. `helm test <release>` creates it, waits and reports; `--logs` shows its output. Tests prove that the installed release *works*, not just that its objects were created: the web Service answers, the API can reach its database, a smoke order succeeds. Keep them small and fast, make them depend only on the release, and use a pinned small image.

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: {{ include "brewbase.fullname" . }}-test
  annotations:
    "helm.sh/hook": test
    "helm.sh/hook-delete-policy": before-hook-creation
spec:
  restartPolicy: Never
  containers:
    - name: probe
      image: busybox:1.37
      command: ["sh", "-c", "wget -qO- http://{{ include "brewbase.fullname" . }}-web:80 | grep -q web"]
```

### 4.9 Linting and validating in CI

Layer the checks, from cheap to expensive:

1. **`helm lint <chart>`** (add `--strict` to turn warnings into errors, `-f values-prod.yaml` to lint with each environment's values): checks structure, `Chart.yaml`, template syntax and the schema.
2. **`helm template ... | kubeconform -strict -summary -`**: validates the *rendered* YAML against Kubernetes API schemas (and CRD schemas if you supply them). It catches wrong field names and types that lint cannot, such as `replica:` instead of `replicas:`.
3. **`helm install --dry-run=server`** against a test cluster: validates against the real API server including admission.
4. **`ct lint` and `ct install` (chart-testing)**: the project's tool for chart repositories. It detects which charts changed in a branch, lints them (with yamllint and a `Chart.yaml` schema, and checks that the version was bumped), and `ct install` installs each changed chart into a kind cluster and runs its tests. It is configured by `ct.yaml` (chart directories, target branch). It needs `yamllint` and `yamale`.
5. **`helm test`** in the install job.

A pull-request pipeline running 1, 2 and 4 catches almost every chart mistake before review.

### 4.10 Versioning, packaging and publishing

```bash
helm package brewbase/                      # creates brewbase-0.1.0.tgz
helm push brewbase-0.1.0.tgz oci://localhost:5001/charts --plain-http
helm install brewbase oci://localhost:5001/charts/brewbase --version 0.1.0 --plain-http -n brewbase-dev
```

`helm push` takes the **parent path** (`oci://host/charts`) and appends the chart name from the archive; install uses the full chart address. The tag in the registry is the chart's `version`, so versions **must be semantic versions** and **must be bumped for every change**: a registry will not let consumers tell two different `0.1.0` charts apart, and caching tools assume immutability. SemVer for charts: **MAJOR** when values change incompatibly (a renamed or removed value, a changed default that alters behaviour), **MINOR** for backward-compatible features (a new optional value), **PATCH** for fixes that change nothing users configure. Pre-release tags (`0.2.0-rc.1`) are available for testing. `--plain-http` is only for the local test registry; a real registry uses HTTPS and `helm registry login`. For supply-chain integrity, sign charts (Cosign or Helm provenance) and consumers can verify and pin by digest.

### 4.11 One umbrella chart or one chart per service?

| | Umbrella chart (all of Brewbase in one) | Per-service charts |
|---|---|---|
| Deployment | One `helm install`, one release, one rollback | N releases to coordinate |
| Team ownership | Shared chart, shared release cadence | Each team owns its chart and cadence |
| Blast radius | A change to the chart affects everything it renders | Isolated |
| Values | One file with every service | Smaller, per-service files |
| Consistency | Easy: shared helpers in one place | Needs a library chart |
| Versioning | One version for the whole system | Independent versions and compatibility to manage |
| Typical fit | A small platform where the services ship together | Many teams and independent release trains |

Brewbase here uses one chart with a `services` map: the four services release together in this course and share labels and helpers. A pattern in between is an umbrella chart that **depends on** per-service charts, giving independent charts and a convenient single install. Choose by how your teams release, not by fashion.

## 5. Architecture and working principles

The diagram shows the path from values to a release.

```mermaid
%% C15-D14 Helm values templates and release rendering
%% Used in: C15-L18. Alt text: Values from the chart's values.yaml, values files and set flags are merged and validated against values.schema.json, then fed with release and chart information into the Go templates and helper templates to render Kubernetes YAML; the rendered manifests are linted, then installed as a release whose record is stored as a Secret, with hooks running before or after and helm test run afterwards.
flowchart LR
    v1["values.yaml: chart defaults"] --> m["Merge: defaults, then -f files in order, then --set"]
    v2["values-dev.yaml / values-prod.yaml"] --> m
    v3["--set flags"] --> m
    m --> sch{"values.schema.json valid?"}
    sch -->|no| err["Error before any rendering: wrong type, unknown key, missing required value"]
    sch -->|yes| t["Go templates: templates/*.yaml with _helpers.tpl named templates"]
    ctx["Built-in objects: .Release, .Chart, .Capabilities, .Template"] --> t
    t --> out["Rendered Kubernetes YAML"]
    out --> lint["helm lint, helm template | kubeconform, ct lint"]
    out --> hooks["Hooks: pre-install / pre-upgrade Jobs"]
    hooks --> apply["Apply resources"]
    apply --> rec["Release record: Secret sh.helm.release.v1.NAME.vN"]
    rec --> test["helm test: pod with helm.sh/hook: test"]
    rec --> pkg["helm package, helm push to OCI registry"]
```

*Figure C15-D14: how chart defaults, values files and flags become rendered YAML and then a release.*

1. Helm merges the chart's `values.yaml`, each `-f` file in order and then the `--set` flags.
2. It validates the merged values against `values.schema.json`; a violation stops here, before rendering.
3. It renders every file in `templates/`, feeding the Go templates the merged values plus the release and chart objects, with helper templates included where needed.
4. The rendered YAML can be inspected and checked (`helm template`, `helm lint`, `kubeconform`, `ct lint`).
5. On install or upgrade, hooks such as the migration Job run first and must succeed.
6. Helm applies the resources and stores the release record as a Secret.
7. `helm test` runs the test Pods against the live release; `helm package` and `helm push` publish the chart.

*Alt text: Values from defaults, files and flags are merged and checked against the schema, rendered with release and chart objects into YAML, linted, installed with hooks into a release stored as a Secret, then tested and packaged to an OCI registry.*

Two details explain subtle behaviour. **Template files render in a fixed order that is not guaranteed to match filename order for most kinds**: Helm sorts resources by kind for installation (Namespaces and CRDs first, then ServiceAccounts, Services, Deployments and so on), so never rely on file names to order dependencies. And **`range` over a map iterates in sorted key order**, which makes output deterministic (good for `helm diff`) and means the order of services in the output is alphabetical, not the order in `values.yaml`.

## 6. Real-world engineering examples

**The label that broke every upgrade.** A chart put `app.kubernetes.io/version: {{ .Chart.AppVersion }}` into the Deployment selector. The first release worked; the next chart version failed on every cluster with `field is immutable`. The fix was separate selector labels, and recovery needed deleting and recreating Deployments (C15-L19).

**The typo that disabled the probe.** A user wrote `readynessProbe:` in a values file. Helm ignored the unknown key; the probe silently stayed disabled. After adding `values.schema.json` with `additionalProperties: false`, the same mistake produced an error naming the key.

**A migration hook that ran twice.** A `pre-upgrade` Job ran an `ALTER TABLE` that was not idempotent and failed on the second upgrade because the column existed. The team rewrote the migration with `IF NOT EXISTS` and made the hook idempotent by design.

**The chart nobody could change safely.** An umbrella chart grew to 300 values and every deployment needed a 2,000-line values file. The team split it into per-service charts with a small library chart for shared templates, and the average values file dropped to 40 lines.

**Test first.** A platform team requires every chart in its internal repository to ship a `helm test` and pass `ct lint` and `ct install` in CI. Charts without tests are rejected at review, which changed the conversation from "does it render" to "does it work".

## 7. Technical demonstration

Shapes only; the lab holds the full chart.

### 7.1 Start from a skeleton and read it

```bash
helm create scratch && ls scratch scratch/templates
```

`helm create` writes a generic example chart. It is a useful reference for conventions (helpers, `NOTES.txt`, tests), but its single-Deployment shape does not fit Brewbase, so the lab chart is written by hand.

### 7.2 A loop over services

```yaml
{{- range $name, $svc := .Values.services }}
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ include "brewbase.fullname" $ }}-{{ $name }}
spec:
  replicas: {{ $svc.replicas }}
  selector:
    matchLabels:
      {{- include "brewbase.selectorLabels" (dict "root" $ "component" $name) | nindent 6 }}
  # ...
{{- end }}
```

`dict "root" $ "component" $name` builds a small map to pass two values to a helper that takes one argument. Inside `range` the dot is `$svc`, so release information needs `$`.

### 7.3 Render, lint, break the schema, install, test

```bash
helm lint brewbase -f values-dev.yaml
helm template brewbase-dev brewbase -f values-dev.yaml | head -60
helm lint brewbase --set services.web.replicas=many      # schema error: expected integer
helm lint brewbase --set servces.web.replicas=2          # error: additional property servces is not allowed
helm install brewbase brewbase -n brewbase-dev -f values-dev.yaml --wait --timeout 5m
helm test brewbase -n brewbase-dev --logs
```

```text
Pod brewbase-test pending ... succeeded
TEST SUITE:     brewbase-test
Phase:          Succeeded
```

The two `--set` lines show the schema doing its job. (`helm lint` reports an error without installing anything.)

### 7.4 Package, publish, install from OCI

```bash
docker run -d --name c15-lab18-registry -p 127.0.0.1:5001:5000 registry:2
helm package brewbase
helm push brewbase-0.1.0.tgz oci://localhost:5001/charts --plain-http
helm install brewbase-prod oci://localhost:5001/charts/brewbase --version 0.1.0 --plain-http -n brewbase-prod -f values-prod.yaml --wait
curl -s http://localhost:5001/v2/charts/brewbase/tags/list
```

```text
{"name":"charts/brewbase","tags":["0.1.0"]}
```

### 7.5 Common errors

| Error | Cause | Fix |
|---|---|---|
| `error converting YAML to JSON: ... did not find expected key` | Indentation from `nindent` wrong | `helm template --debug`; adjust N |
| `nil pointer evaluating interface {}.x` | Accessing a key of a missing map | `{{ with }}`, `default`, `hasKey`, or add the default to values.yaml |
| `function "include" not defined`-style syntax errors | Unbalanced `{{`/`}}`, missing `end` | Count blocks; `helm lint` points at the file |
| `values don't meet the specifications of the schema` | Schema violation | Read the property path in the message |
| `field is immutable` on upgrade | Selector or other immutable field changed | Keep selector labels stable (C15-L19) |
| `helm push: ... http: server gave HTTP response to HTTPS client` | Plain HTTP registry | `--plain-http` for local registries only |
| `required: dbSecretName must be set` | `required` triggered | Provide the value |

## 8. Hands-on lab

**C15-LAB18: Write the Brewbase Helm chart** (local-k8s, free, 120-150 minutes). Folder: `labs/LAB18_Write_The_Brewbase_Helm_Chart/`. You build the chart in `~/c15-lab18/brewbase/`: four services from a `services` map (web, orders-api, inventory-api, worker), a ConfigMap, a reference to an existing database Secret, an optional HPA, an optional Gateway API HTTPRoute, a `values.schema.json`, a `pre-install,pre-upgrade` migration hook and a `helm test`. You lint it (`helm lint`, and `ct lint` if chart-testing is installed), publish it to a local OCI registry container and install it into two namespaces (`brewbase-dev`, `brewbase-prod`) with different values files, then run `helm test` in both. The services are stand-in echo servers, so the lab does not need Brewbase images. `solution.sh` installs the reference chart from `files/chart/`. The scripts were written without Docker or Helm and have **not** been run; template syntax was checked only by reading. **SIM-K8S** on the website will have a template-rendering exercise.

## 9. Common mistakes and troubleshooting

| Mistake | Effect | Remedy |
|---|---|---|
| Version or chart labels in selectors | Upgrades fail (immutable selector) | Separate, stable selector labels |
| `template` instead of `include` when piping | Syntax error | `include ... \| nindent N` |
| Wrong `nindent` depth | Invalid YAML | Render with `helm template` and read it |
| `default` on values where 0 or false is valid | Surprising replacement | `hasKey` or `kindIs` checks |
| Using `.` inside `range` or `with` for root data | nil pointer or wrong data | `$` for the root |
| Secrets in default values | Credentials in the registry | Reference an existing Secret name |
| No schema | Typos silently ignored | `values.schema.json` with `additionalProperties: false` |
| Same chart version after changes | Consumers cannot tell versions apart | Bump `version` every change (CI check with `ct lint`) |
| Non-idempotent migration hook | Second upgrade fails | Idempotent migrations |
| Unpinned, tagged images such as `latest` | Unrepeatable releases | Pinned tags or digests in defaults |
| `--plain-http` outside local testing | Credentials and charts in clear text | HTTPS registries |

## 10. Best practices

- Name and label everything through helpers; keep selector labels minimal and constant.
- Put every value users may change in `values.yaml` with a documented default, and validate them with a schema.
- Use `required` only where there is no safe default; never default credentials.
- Reference Secrets by name; do not render secret values.
- Keep templates small and boring: prefer data (values maps and `range`) over clever logic.
- Add `helm test` and a values file per environment; lint each with its own values.
- In CI run `helm lint --strict`, `helm template | kubeconform`, `ct lint` and, with kind, `ct install`.
- Version with SemVer and bump on every change; keep a changelog; sign and pin by digest where possible.
- Make hooks idempotent, give them a delete policy that keeps failed ones for diagnosis, and document them.
- Choose umbrella or per-service charts deliberately; share helpers with a library chart.

## 11. Knowledge check

1. What is the difference between a chart's `version` and `appVersion`, and which do you bump when only a template changes?
2. Why does `{{ include "x" . | nindent 4 }}` work while `{{ template "x" . | nindent 4 }}` does not?
3. Inside `{{- range $name, $svc := .Values.services }}`, how do you refer to the release name, and why does `.Release.Name` fail?
4. A helper for selector labels includes `app.kubernetes.io/version`. What happens on the next chart upgrade and why?
5. What does `{{ default 1 .Values.replicas }}` do when a user sets `replicas: 0`? How do you fix it?
6. Write the template lines that render a `resources:` block from values only when it is set, indented under a container.
7. What does `values.schema.json` with `additionalProperties: false` give you, and what is one drawback?
8. Name the hook annotations for a Job that runs before every install and upgrade and is cleaned up on success, and say why it must be idempotent.
9. List the CI checks you would run on a chart pull request, from cheapest to most expensive.
10. Which SemVer component do you bump for (a) a new optional value, (b) a renamed value, (c) a fix to a label helper?
11. State two advantages of per-service charts and two of an umbrella chart.
12. What does `helm push brewbase-0.1.0.tgz oci://localhost:5001/charts --plain-http` produce as a chart address, and why is `--plain-http` acceptable only here?

Answers: `exercises/L18_answers.md`.

## 12. Practical assignment

**Scenario.** Other teams want to install Brewbase with their own settings. Produce a chart they can trust.

**Task.** Complete C15-LAB18. In `~/c15-lab18/brewbase/` deliver a chart with: `Chart.yaml` (v2, SemVer), `values.yaml` (documented), `values.schema.json` (rejects a wrong type and an unknown key), helpers with separate selector labels, templates for the four services, the ConfigMap, the HPA and HTTPRoute (both off by default), a `pre-install,pre-upgrade` migration hook and a `helm test`; plus `values-dev.yaml` and `values-prod.yaml`. Publish version `0.1.0` to the local OCI registry and install it into `brewbase-dev` and `brewbase-prod`. Add `CHANGELOG.md` explaining your versioning rules and one paragraph choosing umbrella or per-service charts for a company with six teams.

**Acceptance criteria** (`check.sh`): `helm lint` passes for the chart with both values files (and `ct lint` when installed); the schema rejects `services.web.replicas=many` and a misspelt top-level key; the registry lists `0.1.0`; both releases are `deployed` and `helm test` passes in both; prod runs more orders-api replicas than dev; selector labels do not contain version labels; `CHANGELOG.md` exists. Hints: `exercises/L18_hints.md`; solution: `exercises/L18_solution.md`.

## 13. Lesson summary

- A chart is `Chart.yaml`, values, a schema, templates, helpers and optional dependencies and tests; `version` and `appVersion` are independent.
- Templates are Go templates with Sprig: `include` (pipeable) over `template`, `$` for the root inside `range` and `with`, `toYaml | nindent` for blocks, `required` and `default` with care, `quote` for strings.
- Whitespace and indentation cause most template bugs; render with `helm template`.
- Selector labels are immutable: keep them minimal and constant; use a separate helper.
- `values.schema.json` validates early and, with `additionalProperties: false`, catches typos.
- Hooks (pre/post install and upgrade) run Jobs outside the release; make them idempotent; `helm test` proves the release works.
- CI: `helm lint`, `kubeconform`, `ct lint` and `ct install`; version with SemVer, package and push to OCI.
- Umbrella versus per-service charts is a team-structure decision.

## 14. Further learning

Optional.

- **Helm documentation** (Helm project, CNCF graduated): https://helm.sh/docs/ - the chart template guide, chart tests and chart best practices.
- **Kubernetes documentation** (Kubernetes project): https://kubernetes.io/docs/home/ - the API reference to check rendered fields against.
- **Kustomize** (Kubernetes project): https://kubernetes.io/docs/tasks/manage-kubernetes-objects/kustomization/ - to compare with patching.

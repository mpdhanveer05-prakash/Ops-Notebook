# C15-L18 Building Helm charts: knowledge check answers

1. **`version` vs `appVersion`:** `version` is the chart's own SemVer (the version of the packaging). `appVersion` is the version of the application packaged inside. They are independent: a template bug fix bumps `version` from `0.1.0` to `0.1.1` while `appVersion` stays `1.3.2`. Bump only `version` when only a template changes.

2. **`include` vs `template` with pipes:** `template` is a statement that outputs directly to the render buffer and cannot be piped; `{{ template "x" . | nindent 4 }}` is a parse error. `include` is a function that returns the rendered string into the pipeline, so `{{ include "x" . | nindent 4 }}` works correctly.

3. **Referring to release name inside `range`:** Inside `{{- range $name, $svc := .Values.services }}`, `.` is reassigned to each map value. `.Release.Name` refers to the current dot's Release, which is not available in that scope. Use `$` to access the top-level context: `$.Release.Name`.

4. **Including version in selector labels:** Selector labels on a Deployment are immutable once the Deployment is created. If `app.kubernetes.io/version` is in the selector and the chart is upgraded with a new `appVersion`, Kubernetes will reject the update with a 422 error (immutable field). Keep selector labels stable (name and instance only); put version in the pod template labels only if needed for filtering, never in the selector.

5. **`{{ default 1 .Values.replicas }}` with `replicas: 0`:** `default` treats `0` as a falsy value in Go templates, so it replaces `0` with `1`. Setting `replicas: 0` to scale to zero has no effect. Fix: use `{{ if hasKey .Values "replicas" }}{{ .Values.replicas }}{{ else }}1{{ end }}` or define a schema that makes `replicas` required so an explicit `0` is passed through. Alternatively use `{{ .Values.replicas | default 1 }}` with the same caveat.

6. **Rendering a `resources:` block from values only when set:**

```yaml
{{- if .Values.resources }}
resources:
  {{- toYaml .Values.resources | nindent 10 }}
{{- end }}
```

The `{{- if .Values.resources }}` guard prevents rendering the block when the value is nil or absent. `toYaml` serialises the map and `nindent 10` adds the correct indentation for the resources block inside a container spec.

7. **`values.schema.json` with `additionalProperties: false`:** It rejects any value key not declared in the schema at render time (`helm install` or `helm upgrade` fails fast with a clear error). One drawback: schema evolution is strict — adding a new value key requires a schema update in the same PR, and existing installations must be upgraded before they can use the new key. It also prevents users from passing in undocumented override keys for one-off debugging.

8. **Hook annotations for a pre-install/upgrade Job with cleanup:**

```yaml
annotations:
  "helm.sh/hook": pre-install,pre-upgrade
  "helm.sh/hook-delete-policy": hook-succeeded
```

The Job must be idempotent because it runs on every `helm install` and every `helm upgrade`. If the Job mutates data (adds rows, runs migrations), running it twice must produce the same result. A non-idempotent hook can corrupt data on a failed upgrade followed by a retry.

9. **CI checks from cheapest to most expensive:** `helm lint` → `helm template` (render check, no cluster) → `ct lint` (chart-testing lint with schema validation) → `helm template | kubeconform` (schema validation against Kubernetes API) → `helm template | kube-score` (best-practice checks) → `helm install` on a kind cluster (integration test) → `helm test` (application-level tests in the cluster).

10. **SemVer bumps:** (a) New optional value → patch (`0.1.0` to `0.1.1`), no breaking change. (b) Renamed value → major (`0.1.0` to `1.0.0`), breaking change for callers using the old name. (c) Fix to a label helper → patch (`0.1.0` to `0.1.1`), bug fix.

11. **Per-service charts vs umbrella chart:**
    - **Per-service advantages:** teams deploy independently; smaller blast radius; each chart has its own release history.
    - **Umbrella chart advantages:** single `helm upgrade` to update the whole application; shared values and helpers in one place; easier to enforce consistent labels and annotations.

12. **`helm push` OCI address:** The chart is stored at `oci://localhost:5001/charts/brewbase:0.1.0`. After `helm push`, install it with `helm install brewbase oci://localhost:5001/charts/brewbase --version 0.1.0`. `--plain-http` is acceptable only for local development registries; in production, all OCI registries must use TLS because OCI pull commands do not verify content integrity without it.

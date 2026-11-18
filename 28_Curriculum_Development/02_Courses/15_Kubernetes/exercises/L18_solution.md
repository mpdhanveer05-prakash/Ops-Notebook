# C15-L18 assignment: reference solution and marking notes

## Chart structure

```
brewbase/
├── Chart.yaml            (type: application, version: 0.1.0, apiVersion: v2)
├── values.yaml           (documented defaults for all tiers)
├── values.schema.json    (additionalProperties: false, type checks)
├── values-dev.yaml       (fewer replicas, local storage class)
├── values-prod.yaml      (more replicas, resource limits, production storage)
├── CHANGELOG.md
└── templates/
    ├── _helpers.tpl
    ├── deployments/      (or flat, one file per component)
    ├── services/
    ├── configmap.yaml
    ├── hpa.yaml          (feature flag: hpa.enabled)
    ├── httproute.yaml    (feature flag: gateway.enabled)
    └── hooks/
        └── migration-job.yaml
```

## Key template patterns

### Selector labels helper (stable, no version)

```yaml
{{- define "brewbase.selectorLabels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}
```

### Deployment template skeleton

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ .Release.Name }}-orders-api
  labels:
    {{- include "brewbase.commonLabels" . | nindent 4 }}
spec:
  replicas: {{ .Values.services.ordersApi.replicas | default 2 }}
  selector:
    matchLabels:
      {{- include "brewbase.selectorLabels" . | nindent 6 }}
      app.kubernetes.io/component: orders-api
  template:
    metadata:
      labels:
        {{- include "brewbase.selectorLabels" . | nindent 8 }}
        app.kubernetes.io/component: orders-api
    spec:
      containers:
      - name: orders-api
        image: {{ .Values.services.ordersApi.image }}
        ports:
        - containerPort: {{ .Values.services.ordersApi.port }}
        {{- if .Values.services.ordersApi.resources }}
        resources:
          {{- toYaml .Values.services.ordersApi.resources | nindent 10 }}
        {{- end }}
```

## Marking table (10 points)

| Criterion | Evidence | Points |
|---|---|---|
| `helm lint` passes for chart with both values files | `ct lint` output | 1 |
| Schema rejects wrong type and unknown key | `helm lint -f values-bad.yaml` fails with schema error | 1 |
| Local OCI registry lists version 0.1.0 | `helm show chart oci://localhost:5001/charts/brewbase --plain-http` | 1 |
| Both releases deployed and `helm test` passes | `helm list -A`; `helm test brewbase-dev -n brewbase-dev` | 2 |
| Prod has more orders-api replicas than dev | `kubectl get deploy -n brewbase-prod orders-api -o jsonpath='{.spec.replicas}'` | 1 |
| Selector labels do not contain version | `kubectl get deploy -n brewbase-dev -o yaml | grep version` (not in matchLabels) | 1 |
| `CHANGELOG.md` exists with versioning rules | cat `CHANGELOG.md` | 1 |
| Umbrella vs per-service paragraph is reasoned | `CHANGELOG.md` or separate note | 1 |
| Pre-upgrade hook Job is idempotent | Code review: SQL IF NOT EXISTS or equivalent | 1 |

## Common errors

- Using `.Release.Name` inside a `range` loop without `$` → renders empty string.
- Putting `app.kubernetes.io/version` in selector labels → 422 on upgrade.
- Using `default` with replicas: 0 → 0 is replaced by 1 (use `if hasKey`).
- Not setting `hook-delete-policy: hook-succeeded` → old hook Jobs accumulate.
- Schema path mismatch (e.g. `services.ordersApi` in values but schema uses `services.orders-api`) → schema never triggers.

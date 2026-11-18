# C15-L31 Practical assignment: reference solution and marking notes

## Reference solution (outline with the load-bearing YAML)

Blue-green Rollout (the Pod template is the orders-api template with `inventory-api` names):

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata: {name: inventory-api, namespace: brewbase}
spec:
  replicas: 2
  selector: {matchLabels: {app: inventory-api}}
  template: {}        # same shape as the orders-api template, labels app: inventory-api
  strategy:
    blueGreen:
      activeService: inventory-api-active
      previewService: inventory-api-preview
      autoPromotionEnabled: false
      scaleDownDelaySeconds: 60
      prePromotionAnalysis:
        templates:
          - templateName: preview-smoke
```

```yaml
apiVersion: argoproj.io/v1alpha1
kind: AnalysisTemplate
metadata: {name: preview-smoke, namespace: brewbase}
spec:
  metrics:
    - name: healthz
      count: 1
      successCondition: result == "ok"
      provider:
        web:
          url: http://inventory-api-preview.brewbase:8080/healthz
          jsonPath: "{$.status}"
```

Demonstration: change `VERSION` v1 to v2; the Rollout reaches `Paused` after the pre-promotion analysis; preview answers `v2`, active answers `v1`; promote; active answers `v2`; the old ReplicaSet is scaled down after `scaleDownDelaySeconds`.

Second metric for the orders-api template (add under `args` an `stable-hash` with `valueFrom.podTemplateHashValue: Stable` in the Rollout):

```yaml
- name: latency-vs-stable
  interval: 10s
  initialDelay: 15s
  count: 12
  failureLimit: 1
  successCondition: result[0] < 0.05
  provider:
    prometheus:
      address: http://prometheus.monitoring.svc.cluster.local:9090
      query: |
        sum(rate(orders_http_request_duration_seconds_sum{rollouts_pod_template_hash="{{args.canary-hash}}"}[30s]))
        / sum(rate(orders_http_request_duration_seconds_count{rollouts_pod_template_hash="{{args.canary-hash}}"}[30s]))
        -
        sum(rate(orders_http_request_duration_seconds_sum{rollouts_pod_template_hash="{{args.stable-hash}}"}[30s]))
        / sum(rate(orders_http_request_duration_seconds_count{rollouts_pod_template_hash="{{args.stable-hash}}"}[30s]))
```

Argo CD note (five lines): the Applications sync the Rollout, AnalysisTemplates, Services and HTTPRoutes from Git; `ignoreDifferences` covers `HTTPRoute` `.spec.rules[].backendRefs[].weight` and `Service` `/spec/selector` for both rollouts with `RespectIgnoreDifferences=true`; the Rollout health appears as Progressing, Suspended (waiting at preview) or Degraded (aborted); an abort is repaired by a Git revert; analysis templates live in the same Application so the Rollout never references a missing template.

## Marking notes

- **Core:** correct preview/active behaviour shown with real command output; the new template applies cleanly and fails a slow canary; the note names the two fields.
- **Quality:** the candidate noticed that the `Stable` hash needs a second argument; that no data is an error; that `autoPromotionEnabled: false` leaves the Rollout waiting.
- **Common errors:** the preview Service selector not matching the Pod labels; forgetting that the first revision skips steps (so no preview stage appears until a second revision); using `pause: {}` in blue-green (not a blue-green field); querying `app` instead of the hash.
- **Stretch:** a `ClusterAnalysisTemplate` shared by both services; `kubectl argo rollouts dashboard` screenshot.

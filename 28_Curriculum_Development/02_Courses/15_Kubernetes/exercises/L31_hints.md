# C15-L31 Practical assignment: hints

<details>
<summary>Hint 1: the second application</summary>

Copy `files/base/orders-api.yaml` and rename every `orders-api` to `inventory-api` (Deployment is not needed if you go straight to a Rollout). Blue-green needs two Services: `inventory-api-active` and `inventory-api-preview`, both selecting `app: inventory-api`. The ConfigMap `orders-api-code` can be mounted again; set `VERSION` to distinguish versions.
</details>

<details>
<summary>Hint 2: blue-green with a pre-promotion analysis</summary>

`strategy.blueGreen` takes `activeService`, `previewService`, `autoPromotionEnabled: false` and `prePromotionAnalysis: {templates: [{templateName: smoke}]}`. For a provider that needs no Prometheus, use a `web` metric: `provider: {web: {url: "http://inventory-api-preview.brewbase:8080/healthz", jsonPath: "{$.status}"}}` with `successCondition: result == "ok"`. Check the provider fields in the Argo Rollouts docs for your version.
</details>

<details>
<summary>Hint 3: showing the preview/active split</summary>

After patching `VERSION`, run `kubectl -n brewbase exec deploy/loadgen -- curl -s http://inventory-api-preview:8080/version` and the same for `-active`. They must differ until promotion. Promote with the kubectl plugin (`kubectl argo rollouts promote inventory-api`) or by patching `status.pauseConditions`; read the docs for the plugin-free method.
</details>

<details>
<summary>Hint 4: comparing canary with stable</summary>

Add an argument `stable-hash` with `valueFrom: {podTemplateHashValue: Stable}`. A comparison query can divide the two means, or subtract them: `(canary_mean) - (stable_mean)` with `successCondition: result[0] < 0.05` (seconds). Handle the no-data case with `or vector(0)` carefully: a missing denominator is an error, not zero.
</details>

<details>
<summary>Hint 5: GitOps note</summary>

You need `ignoreDifferences` for `HTTPRoute` weights (`jqPathExpressions: [.spec.rules[].backendRefs[].weight]`), for the Services' `/spec/selector`, and `RespectIgnoreDifferences=true`. Mention that a failed rollout needs a Git revert.
</details>

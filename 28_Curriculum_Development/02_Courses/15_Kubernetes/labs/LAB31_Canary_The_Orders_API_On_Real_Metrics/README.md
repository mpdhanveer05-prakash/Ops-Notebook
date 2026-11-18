# C15-LAB31: Canary the orders API on real metrics

## Objective

Convert `orders-api` from a Deployment to an Argo Rollouts canary that shifts traffic 10/30/60/100% through Envoy Gateway, gate it on Prometheus error-rate and latency analysis, release a good version (promoted) and a slow version (aborted and rolled back automatically).

## Environment and cost

Free. Linux with Docker Engine; about 4 GB RAM and 6 GB disk; internet access. Time: 60 to 90 minutes.

## Prerequisites

Lesson C15-L31 sections 4 and 5; kind, kubectl, Docker installed.

## Tools and versions

| Component | Version |
|---|---|
| kind / node image | v0.33.0 / `kindest/node:v1.37.0` |
| Envoy Gateway | v1.10.0 (`install.yaml`, includes Gateway API CRDs) |
| Argo Rollouts | v1.10.2 |
| Gateway API traffic-router plugin | v0.17.0 |
| Prometheus | `prom/prometheus:v3.5.0` (plain Deployment, no Operator) |
| orders-api stand-in | `files/orders_api.py` on `python:3.12-alpine` |

The stand-in exposes `/orders`, `/version`, `/metrics` and honours `INVENTORY_LATENCY_MS`: with 500 or more it answers 503 after the delay, like an inventory timeout.

## What you will build

```text
loadgen -> Envoy proxy Service -> HTTPRoute orders-api (stable weight / canary weight)
                                   -> Service orders-api-stable / orders-api-canary -> Rollout pods
Prometheus scrapes pods every 5 s (label rollouts_pod_template_hash) -> AnalysisRun queries it
```

## Steps

1. **Set up.** `./setup.sh` then `kubectl config use-context kind-c15-rollouts`. Expected: Deployment `orders-api` 4/4, `loadgen` running, Prometheus ready.
2. **Inspect the baseline.** `kubectl -n brewbase get deploy,svc,httproute,gateway`. Port-forward Prometheus (`kubectl -n monitoring port-forward svc/prometheus 9090:9090`) and run `sum(rate(orders_http_requests_total[30s]))`. Expected: roughly 5 to 10 requests per second.
3. **Read the plugin wiring.** In `files/base/rollouts-plugin.yaml` find the plugin registration and the ClusterRole. Check the controller loaded the plugin: `kubectl -n argo-rollouts logs deploy/argo-rollouts | grep -i plugin`.
4. **Write the analysis.** Study `files/solution/analysis.yaml` (do not apply yet): two metrics, `count: 12`, `failureLimit: 1`. Question: why `or vector(0)` in the error-rate numerator?
5. **Convert to a Rollout.** Apply the analysis and `files/solution/rollout.yaml`, wait for `kubectl -n brewbase get rollout orders-api` to show Healthy, then delete the old Deployment. Why is there no downtime? (The Rollout re-pointed the stable Service.)
6. **Release v2 (good).**
   ```bash
   kubectl -n brewbase patch rollout orders-api --type json \
     -p '[{"op":"replace","path":"/spec/template/spec/containers/0/env/0/value","value":"v2"}]'
   watch -n 5 "kubectl -n brewbase get rollout orders-api; kubectl -n brewbase get httproute orders-api -o jsonpath='{.spec.rules[0].backendRefs[*].weight}'; echo; kubectl -n brewbase get analysisruns"
   ```
   Expected: weights stepping 90/10, 70/30, 40/60, 0/100; the AnalysisRun finishes `Successful`; Rollout `Healthy`.
7. **Release v3 (bad).**
   ```bash
   kubectl -n brewbase patch rollout orders-api --type json -p '[
    {"op":"replace","path":"/spec/template/spec/containers/0/env/0/value","value":"v3"},
    {"op":"add","path":"/spec/template/spec/containers/0/env/-","value":{"name":"INVENTORY_LATENCY_MS","value":"800"}}]'
   ```
   Expected: the AnalysisRun turns `Failed` within about a minute, the Rollout becomes `Degraded` (aborted), weights return to 100/0.
8. **Prove users were protected.** `kubectl -n brewbase exec deploy/loadgen -- curl -s http://orders-api-stable:8080/version` returns v2. In Prometheus compare the 503 rate by pod hash.
9. **Recover.** Restore the template to v2 (set the env back and remove `INVENTORY_LATENCY_MS`). Expected: the Rollout returns to Healthy. Write down what Git would need (a revert).

## Validation

`./check.sh` verifies: Rollout exists, old Deployment gone, at least one AnalysisRun Successful and one Failed, `status.abort` true, HTTPRoute canary weight 0, and the stable Service answers v2. Run it **before** step 9 (the recovery step clears the abort flag); `solution.sh` leaves the cluster in the checked state.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Weights stay 100/0 during a release | Plugin not loaded or no RBAC | Controller logs; reapply `rollouts-plugin.yaml`, restart the controller |
| AnalysisRun `Error` | No data | Check Prometheus targets (`/targets`), labels, `initialDelay` |
| Setup waits for the Envoy proxy Service | Envoy Gateway still starting, or GatewayClass not accepted | `kubectl get gatewayclass,gateway -A`, `kubectl -n envoy-gateway-system get pods` |
| Pods `CreateContainerError` for the mock | ConfigMap `orders-api-code` missing | Re-run `setup.sh` |
| Prometheus targets empty | Pods lack the `app=orders-api` label or the port is not declared | `kubectl -n brewbase get pods --show-labels` |

## Cleanup

`./cleanup.sh` then `./check.sh --cleaned`.

## Stretch goals

1. Add a manual `pause: {}` before the 60% step and promote it yourself.
2. Compare canary against stable latency (see the assignment).
3. Put the manifests under Argo CD from LAB29 with the `ignoreDifferences` entries.

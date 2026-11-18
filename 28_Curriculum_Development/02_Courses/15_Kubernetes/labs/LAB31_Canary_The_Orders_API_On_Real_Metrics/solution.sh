#!/usr/bin/env bash
# C15-LAB31 reference solution: convert orders-api to a Rollout, release a good version (promoted)
# and a slow version (aborted by analysis).
set -euo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
kubectl config use-context kind-c15-rollouts >/dev/null
N="kubectl -n brewbase"

wait_for() {
  local what="$1" timeout="$2"; shift 2
  local end=$((SECONDS + timeout))
  until "$@" >/dev/null 2>&1; do
    if [ "$SECONDS" -ge "$end" ]; then echo "timed out waiting for: $what" >&2; return 1; fi
    sleep 3
  done
  echo "ok: $what"
}
rollout_phase_is() { [ "$($N get rollout orders-api -o jsonpath='{.status.phase}')" = "$1" ]; }

# 1. Convert: analysis template, then the Rollout; remove the Deployment once the Rollout is healthy
$N apply -f "$LAB_DIR/files/solution/analysis.yaml"
$N apply -f "$LAB_DIR/files/solution/rollout.yaml"
wait_for "Rollout Healthy" 300 rollout_phase_is Healthy
$N delete deployment orders-api

# 2. Good release: v2
$N patch rollout orders-api --type json \
  -p '[{"op":"replace","path":"/spec/template/spec/containers/0/env/0/value","value":"v2"}]'
sleep 5
wait_for "good release promoted (Healthy)" 420 rollout_phase_is Healthy

# 3. Bad release: v3 with INVENTORY_LATENCY_MS=800
$N patch rollout orders-api --type json -p '[
  {"op":"replace","path":"/spec/template/spec/containers/0/env/0/value","value":"v3"},
  {"op":"add","path":"/spec/template/spec/containers/0/env/-","value":{"name":"INVENTORY_LATENCY_MS","value":"800"}}]'
sleep 5
wait_for "bad release aborted (Degraded)" 420 rollout_phase_is Degraded
$N get analysisruns
echo "Solution complete."

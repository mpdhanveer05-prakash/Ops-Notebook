#!/usr/bin/env bash
# C15-LAB05 reference solution: v1, load loop, v2 rollout, broken v3 (stalls), rollback.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER=c15-lab05
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || bash "$HERE/setup.sh"
kubectl config use-context "kind-$CLUSTER" >/dev/null
N="kubectl -n lab05"

kubectl apply -f "$HERE/files/orders-api.yaml"
wait_rollout lab05 orders-api 120s
kubectl apply -f "$HERE/files/loadloop.yaml"
$N wait --for=condition=Ready pod/loadloop --timeout=120s
sleep 5

# v2: a healthy rollout under load
$N set image deploy/orders-api orders-api=nginx:1.30.6-alpine
$N annotate deploy/orders-api kubernetes.io/change-cause="v2: nginx 1.30.6" --overwrite
wait_rollout lab05 orders-api 120s

# v3: an image that cannot be pulled; the rollout stalls but old pods keep serving
$N set image deploy/orders-api orders-api=nginx:1.30.6-alpine-broken
$N annotate deploy/orders-api kubernetes.io/change-cause="v3: broken image" --overwrite
if $N rollout status deploy/orders-api --timeout=60s; then echo "unexpected: v3 rolled out"; fi
$N get pods
$N get deploy orders-api -o jsonpath='{.status.conditions[?(@.type=="Progressing")].reason}{"\n"}'

# rollback
$N rollout undo deploy/orders-api
wait_rollout lab05 orders-api 120s
$N rollout history deploy/orders-api
sleep 5
echo "OK lines:   $($N logs loadloop | grep -c ' OK ' || true)"
echo "FAIL lines: $($N logs loadloop | grep -c ' FAIL$' || true)"

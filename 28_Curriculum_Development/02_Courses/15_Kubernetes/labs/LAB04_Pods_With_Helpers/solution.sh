#!/usr/bin/env bash
# C15-LAB04 reference solution: apply the finished Deployment, start the request loop, debug a shell-less container,
# delete a serving pod under load, and show that no request failed.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER=c15-lab04
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || bash "$HERE/setup.sh"
kubectl config use-context "kind-$CLUSTER" >/dev/null

kubectl apply -f "$HERE/files/orders-api.yaml"
wait_rollout lab04 orders-api 180s
kubectl -n lab04 get pods -o wide

# The sidecar's log is available even though the app container has no log file in its stdout.
kubectl -n lab04 logs deploy/orders-api -c log-tail --tail=3

# Ephemeral debug container on a pod whose image has no shell.
kubectl -n lab04 wait --for=condition=Ready pod/pausebox --timeout=120s
kubectl -n lab04 debug pausebox --image=busybox:1.37.0 --target=pause -c debugger --profile=general -- sh -c 'ps; echo debug-done'
for _ in $(seq 1 30); do
  kubectl -n lab04 logs pausebox -c debugger 2>/dev/null | grep -q debug-done && break
  sleep 2
done
kubectl -n lab04 logs pausebox -c debugger || true

# Request loop, then delete one orders-api pod while it runs.
kubectl apply -f "$HERE/files/loadloop.yaml"
kubectl -n lab04 wait --for=condition=Ready pod/loadloop --timeout=120s
sleep 5
victim="$(kubectl -n lab04 get pods -l app.kubernetes.io/name=orders-api -o name | head -n 1)"
kubectl -n lab04 delete "$victim" --wait=true
wait_rollout lab04 orders-api 120s
sleep 5
echo "OK lines:   $(kubectl -n lab04 logs loadloop | grep -c ' OK$' || true)"
echo "FAIL lines: $(kubectl -n lab04 logs loadloop | grep -c ' FAIL$' || true)"

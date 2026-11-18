#!/usr/bin/env bash
# C15-LAB08 reference solution: migration Job gating the API, CronJob with a forced run, DaemonSet, indexed and flaky Jobs.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER=c15-lab08
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || bash "$HERE/setup.sh"
kubectl config use-context "kind-$CLUSTER" >/dev/null
kubectl create namespace lab08 --dry-run=client -o yaml | kubectl apply -f -
N="kubectl -n lab08"

# 1. The migration runs first; Kubernetes has no built-in "Job before Deployment" ordering, so the deploy script waits.
kubectl apply -f "$HERE/files/migrate-job.yaml"
$N wait --for=condition=complete job/migrate --timeout=180s
$N logs job/migrate
kubectl apply -f "$HERE/files/api.yaml"
wait_rollout lab08 orders-api 180s

# 2. The nightly CronJob, triggered by hand.
kubectl apply -f "$HERE/files/stock-report-cronjob.yaml"
$N get cronjob stock-report
$N create job stock-report-manual --from=cronjob/stock-report
$N wait --for=condition=complete job/stock-report-manual --timeout=120s
$N logs job/stock-report-manual

# 3. The node agent on every node.
kubectl apply -f "$HERE/files/node-agent-daemonset.yaml"
$N rollout status daemonset/node-agent --timeout=180s
$N get pods -l app.kubernetes.io/name=node-agent -o wide

# 4. Parallel indexed Job and a Job that must not be retried on exit code 42.
kubectl apply -f "$HERE/files/indexed-job.yaml" -f "$HERE/files/flaky-job.yaml"
$N wait --for=condition=complete job/indexed --timeout=180s
$N wait --for=condition=failed job/flaky --timeout=120s
$N get jobs

#!/usr/bin/env bash
# C15-LAB26 reference solution: monitors, rule, dashboard, then enable WORKER_CRASH_RATE and wait for the alert.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab26 >/dev/null
PROM="/api/v1/namespaces/monitoring/services/kps-prometheus:http-web/proxy"
AM="/api/v1/namespaces/monitoring/services/kps-alertmanager:http-web/proxy"

kubectl apply -f "$HERE/files/monitors.yaml"
kubectl apply -f "$HERE/files/dashboard.yaml"

targets_up() { [ "$(kubectl get --raw "$PROM/api/v1/query?query=up%7Bnamespace%3D%22brewbase%22%7D" | grep -o '"1"\]' | wc -l)" -ge 3 ]; }
retry 24 10 targets_up || { echo "the three Brewbase targets did not come UP" >&2; exit 1; }
say "targets are UP; enabling the failure switch"

kubectl -n brewbase set env deploy/worker WORKER_CRASH_RATE=1
alert_firing() { kubectl get --raw "$AM/api/v2/alerts" | grep -q '"WorkerCrashLooping"'; }
retry 40 10 alert_firing || { echo "WorkerCrashLooping did not reach Alertmanager within about 6 minutes" >&2; exit 1; }
echo "Solution applied. The alert is firing; run check.sh. Set WORKER_CRASH_RATE=0 to recover."

#!/usr/bin/env bash
# C15-LAB26 check: monitoring stack healthy, Brewbase targets UP, rule and dashboard present, crash alert firing.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab26 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab26 not found; run setup.sh"; exit 1; }
PROM="/api/v1/namespaces/monitoring/services/kps-prometheus:http-web/proxy"
AM="/api/v1/namespaces/monitoring/services/kps-alertmanager:http-web/proxy"

expect "Prometheus Operator is running" kubectl -n monitoring rollout status deploy/kps-operator --timeout=30s
expect "kube-state-metrics is running" kubectl -n monitoring rollout status deploy/kps-kube-state-metrics --timeout=30s
expect "Grafana is running" kubectl -n monitoring rollout status deploy/kps-grafana --timeout=30s

up=$(kubectl get --raw "$PROM/api/v1/query?query=up%7Bnamespace%3D%22brewbase%22%7D" 2>/dev/null | grep -o '"1"\]' | wc -l)
if [ "${up:-0}" -ge 3 ]; then pass "$up Brewbase targets are UP (orders-api, inventory-api, worker)"; else fail "only ${up:-0} Brewbase targets are UP (expected 3)"; fi

ksm=$(kubectl get --raw "$PROM/api/v1/query?query=kube_deployment_status_replicas_available%7Bnamespace%3D%22brewbase%22%7D" 2>/dev/null | grep -c '"deployment"')
if [ "${ksm:-0}" -ge 1 ]; then pass "kube-state-metrics series for Brewbase Deployments exist"; else fail "no kube-state-metrics series for Brewbase"; fi

expect "PrometheusRule brewbase-worker exists" kubectl -n brewbase get prometheusrule brewbase-worker
expect "Grafana dashboard ConfigMap exists" kubectl -n monitoring get configmap brewbase-dashboard
rules=$(kubectl get --raw "$PROM/api/v1/rules" 2>/dev/null | grep -c '"WorkerCrashLooping"')
if [ "${rules:-0}" -ge 1 ]; then pass "Prometheus loaded the WorkerCrashLooping rule"; else fail "Prometheus has not loaded WorkerCrashLooping"; fi

crash=$(kubectl -n brewbase get deploy worker -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="WORKER_CRASH_RATE")].value}' 2>/dev/null)
if [ -n "$crash" ] && [ "$crash" != "0" ]; then pass "WORKER_CRASH_RATE is enabled ($crash)"; else fail "WORKER_CRASH_RATE is not enabled on the worker"; fi
firing() { kubectl get --raw "$AM/api/v2/alerts" 2>/dev/null | grep -q '"WorkerCrashLooping"'; }
if retry 12 10 firing; then pass "Alertmanager holds the WorkerCrashLooping alert"; else fail "WorkerCrashLooping is not in Alertmanager"; fi
finish

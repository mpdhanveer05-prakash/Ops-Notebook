#!/usr/bin/env bash
# C15-LAB08 check: prints PASS/FAIL lines; exits non-zero if any check fails.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
CLUSTER=c15-lab08
FAILED=0
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && pass "cluster $CLUSTER exists" || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1
N="kubectl -n lab08"

# Migration Job: completed exactly once, and the API Deployment was created after it completed.
succ=$($N get job migrate -o jsonpath='{.status.succeeded}' 2>/dev/null)
if [ "$succ" = "1" ]; then pass "Job migrate completed once"; else fail "Job migrate has succeeded=${succ:-0}, expected 1"; fi
pods=$($N get pods -l job-name=migrate --no-headers 2>/dev/null | wc -l)
if [ "$pods" = "1" ]; then pass "exactly one migrate pod ran (no re-runs)"; else fail "$pods migrate pods found, expected 1"; fi
done_at=$($N get job migrate -o jsonpath='{.status.completionTime}' 2>/dev/null)
api_at=$($N get deploy orders-api -o jsonpath='{.metadata.creationTimestamp}' 2>/dev/null)
if [ -n "$done_at" ] && [ -n "$api_at" ] && [ "$api_at" \> "$done_at" -o "$api_at" = "$done_at" ]; then
  pass "orders-api was created after the migration completed ($api_at >= $done_at)"
else
  fail "orders-api creation time '$api_at' is not after the migration completion '$done_at'"
fi
ready=$($N get deploy orders-api -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
if [ "${ready:-0}" -ge 1 ]; then pass "orders-api is ready ($ready)"; else fail "orders-api is not ready"; fi

# CronJob: fixed time zone, Forbid, and a manual run that produced the report.
tz=$($N get cronjob stock-report -o jsonpath='{.spec.timeZone}' 2>/dev/null)
if [ "$tz" = "Asia/Kolkata" ]; then pass "CronJob stock-report uses timeZone Asia/Kolkata"; else fail "CronJob timeZone is '$tz', expected Asia/Kolkata"; fi
cp=$($N get cronjob stock-report -o jsonpath='{.spec.concurrencyPolicy}' 2>/dev/null)
if [ "$cp" = "Forbid" ]; then pass "concurrencyPolicy is Forbid"; else fail "concurrencyPolicy is '$cp', expected Forbid"; fi
manual=$($N get jobs -o jsonpath='{range .items[*]}{.metadata.annotations.cronjob\.kubernetes\.io/instantiate}{" "}{.metadata.name}{"\n"}{end}' 2>/dev/null | awk '$1=="manual"{print $2; exit}')
if [ -n "$manual" ]; then
  pass "a Job was triggered manually from the CronJob ($manual)"
  if $N logs "job/$manual" 2>/dev/null | grep -q 'STOCK REPORT'; then pass "the manual run wrote the stock report"; else fail "the manual run's log has no STOCK REPORT line"; fi
else
  fail "no Job created from the CronJob (use: kubectl create job NAME --from=cronjob/stock-report)"
fi

# DaemonSet: one pod per node, including the control plane.
nodes=$(kubectl get nodes --no-headers | wc -l)
des=$($N get ds node-agent -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null)
rdy=$($N get ds node-agent -o jsonpath='{.status.numberReady}' 2>/dev/null)
if [ "$des" = "$nodes" ] && [ "$rdy" = "$nodes" ]; then pass "DaemonSet node-agent has $rdy ready pods for $nodes nodes"; else fail "DaemonSet node-agent: desired ${des:-?}, ready ${rdy:-0}, nodes $nodes"; fi
cpn=$($N get pods -l app.kubernetes.io/name=node-agent -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' 2>/dev/null | grep -c 'control-plane')
if [ "$cpn" = "1" ]; then pass "a node-agent pod runs on the control-plane node"; else fail "no node-agent pod on the control-plane node"; fi

# Parallel and failure-policy Jobs.
mode=$($N get job indexed -o jsonpath='{.spec.completionMode}' 2>/dev/null)
isucc=$($N get job indexed -o jsonpath='{.status.succeeded}' 2>/dev/null)
if [ "$mode" = "Indexed" ] && [ "$isucc" = "6" ]; then pass "indexed Job completed 6 of 6 shards"; else fail "indexed Job: mode '$mode', succeeded '${isucc:-0}'"; fi
reason=$($N get job flaky -o jsonpath='{.status.conditions[?(@.type=="Failed")].reason}' 2>/dev/null)
fpods=$($N get pods -l job-name=flaky --no-headers 2>/dev/null | wc -l)
if [ "$reason" = "PodFailurePolicy" ] && [ "$fpods" = "1" ]; then pass "flaky Job failed immediately by podFailurePolicy after one pod"; else fail "flaky Job: reason '$reason', pods $fpods (expected PodFailurePolicy and 1 pod)"; fi

if [ "$FAILED" = "0" ]; then echo "All checks passed."; exit 0; else echo "Some checks failed."; exit 1; fi

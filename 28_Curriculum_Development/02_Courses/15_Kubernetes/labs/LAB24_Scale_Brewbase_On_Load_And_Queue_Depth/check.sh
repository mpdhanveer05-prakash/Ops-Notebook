#!/usr/bin/env bash
# C15-LAB24 check: HPA exists with a tuned window and rescaled both ways, VPA has a recommendation, worker scaled from zero and back.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab24 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab24 not found; run setup.sh"; exit 1; }
N=brewbase

expect "metrics API answers (kubectl top nodes)" kubectl top nodes
win=$(kubectl -n $N get hpa orders-api -o jsonpath='{.spec.behavior.scaleDown.stabilizationWindowSeconds}' 2>/dev/null)
if [ -n "$win" ] && [ "$win" -lt 300 ]; then pass "HPA orders-api has a tuned scale-down window (${win}s)"; else fail "HPA orders-api missing or scale-down window not tuned (found '${win:-none}')"; fi

hpa_events() { kubectl -n $N get events --field-selector involvedObject.kind=HorizontalPodAutoscaler,involvedObject.name=orders-api,reason=SuccessfulRescale -o jsonpath='{.items[*].message}' 2>/dev/null; }
ev=$(hpa_events)
if echo "$ev" | grep -q "above target"; then pass "HPA scaled orders-api out (above target)"; else fail "no scale-out event for the orders-api HPA"; fi
if echo "$ev" | grep -q "below target"; then pass "HPA scaled orders-api back in (below target)"; else fail "no scale-in event for the orders-api HPA"; fi

has_rec() { [ -n "$(kubectl -n $N get vpa inventory-api -o jsonpath='{.status.recommendation.containerRecommendations[0].target.cpu}' 2>/dev/null)" ]; }
if retry 60 5 has_rec; then
  pass "VPA inventory-api recommendation: $(kubectl -n $N get vpa inventory-api -o jsonpath='{.status.recommendation.containerRecommendations[0].target}')"
else fail "VPA inventory-api has no recommendation yet"; fi
mode=$(kubectl -n $N get vpa inventory-api -o jsonpath='{.spec.updatePolicy.updateMode}' 2>/dev/null)
if [ "$mode" = "Off" ]; then pass "VPA is in Off (recommendation) mode"; else fail "VPA updateMode is '${mode:-unset}', expected Off"; fi

ready=$(kubectl -n $N get scaledobject worker -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
if [ "$ready" = "True" ]; then pass "ScaledObject worker is Ready"; else fail "ScaledObject worker is not Ready ('${ready:-missing}')"; fi
rep=$(kubectl -n $N get deploy worker -o jsonpath='{.spec.replicas}' 2>/dev/null)
if [ "$rep" = "0" ]; then pass "worker is scaled to zero (queue empty)"; else fail "worker has $rep replicas; expected 0 with an empty queue"; fi
wev=$(kubectl -n $N get events --field-selector involvedObject.kind=Deployment,involvedObject.name=worker -o jsonpath='{.items[*].message}' 2>/dev/null)
if echo "$wev" | grep -q "Scaled up replica set"; then pass "worker was scaled up from zero by KEDA at some point"; else fail "no scale-up event found for the worker Deployment"; fi
finish

#!/usr/bin/env bash
# C15-LAB31 check: orders-api is a Rollout; one AnalysisRun Successful (good release), one Failed (bad release),
# the bad release was aborted and stable traffic still serves v2. Use --cleaned after cleanup.sh.
set -uo pipefail
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  kind get clusters 2>/dev/null | grep -qx c15-rollouts && fail "kind cluster c15-rollouts still exists" || pass "kind cluster c15-rollouts removed"
  [ "$FAILS" -eq 0 ] && exit 0 || exit 1
fi

N="kubectl --context kind-c15-rollouts -n brewbase"
$N get rollout orders-api >/dev/null 2>&1 && pass "Rollout orders-api exists" || fail "Rollout orders-api not found"
$N get deployment orders-api >/dev/null 2>&1 && fail "the old Deployment orders-api still exists" || pass "old Deployment removed"

phases="$($N get analysisruns -o jsonpath='{range .items[*]}{.status.phase}{"\n"}{end}' 2>/dev/null || true)"
ok="$(printf '%s\n' "$phases" | grep -c '^Successful$' || true)"
bad="$(printf '%s\n' "$phases" | grep -c '^Failed$' || true)"
[ "$ok" -ge 1 ] && pass "$ok AnalysisRun(s) Successful (good release)" || fail "no Successful AnalysisRun"
[ "$bad" -ge 1 ] && pass "$bad AnalysisRun(s) Failed (bad release)" || fail "no Failed AnalysisRun"

abort="$($N get rollout orders-api -o jsonpath='{.status.abort}' 2>/dev/null || true)"
[ "$abort" = "true" ] && pass "latest release was aborted" || fail "rollout status.abort is '${abort:-unset}' (want true)"

w="$($N get httproute orders-api -o jsonpath='{.spec.rules[0].backendRefs[?(@.name=="orders-api-canary")].weight}' 2>/dev/null || true)"
[ "$w" = "0" ] && pass "HTTPRoute canary weight is 0 after the abort" || fail "HTTPRoute canary weight is '${w:-unset}' (want 0)"

ver="$($N exec deploy/loadgen -- curl -s -m 5 http://orders-api-stable:8080/version 2>/dev/null || true)"
case "$ver" in *'"v2"'*) pass "stable Service answers with version v2";; *) fail "stable Service answered '${ver:-nothing}' (want v2)";; esac

if [ "$FAILS" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$FAILS check(s) failed."; exit 1

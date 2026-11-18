#!/usr/bin/env bash
# PASS/FAIL lines; exits non-zero on any FAIL. After setup.sh it must fail; after solution.sh it must pass.
set -uo pipefail
WORK="${C13_LAB12_DIR:-$HOME/c13-lab12}"
IAC="${IAC:-$(command -v terraform || command -v tofu || true)}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS+1)); }

if [ "${1:-}" = "--cleaned" ]; then
  [ -d "$WORK" ] && fail "working folder still exists" || pass "working folder removed"
  if command -v kind >/dev/null 2>&1; then
    kind get clusters 2>/dev/null | grep -q '^c13lab12' && fail "a c13lab12 kind cluster still exists" || pass "no leftover kind cluster"
  fi
  exit $FAILS
fi

[ -n "$IAC" ] || { fail "terraform or tofu not found"; exit 1; }
KC="$WORK/cluster/kubeconfig"

for d in cluster platform; do
  [ -f "$WORK/$d/main.tf" ] && pass "layer directory $d exists" || fail "layer directory $d is missing"
done
if grep -q 'kind_cluster\.' "$WORK/platform/main.tf" 2>/dev/null; then
  fail "platform layer still references the cluster resource (providers must read a kubeconfig path)"
else
  pass "platform layer does not reference the cluster resource"
fi
for d in cluster platform; do
  if [ -f "$WORK/$d/terraform.tfstate" ]; then pass "$d has its own state"; else fail "$d has no state of its own"; fi
  if [ -d "$WORK/$d/.terraform" ]; then
    (cd "$WORK/$d" && "$IAC" plan -input=false -detailed-exitcode >/dev/null 2>&1)
    rc=$?
    [ "$rc" -eq 0 ] && pass "$d plans cleanly (exit 0)" || fail "$d plan exit code is $rc (0 expected)"
  else
    fail "$d is not initialised"
  fi
done
if [ -f "$KC" ] && command -v kubectl >/dev/null 2>&1; then
  kubectl --kubeconfig "$KC" -n platform wait --for=condition=Available deploy/addon-echo --timeout=60s >/dev/null 2>&1 \
    && pass "add-on addon-echo is Available" || fail "add-on addon-echo is not Available"
  kubectl --kubeconfig "$KC" -n platform get configmap gitops-bootstrap >/dev/null 2>&1 \
    && pass "gitops-bootstrap ConfigMap exists" || fail "gitops-bootstrap ConfigMap missing"
  kubectl --kubeconfig "$KC" -n brewbase wait --for=condition=Available deploy/brewbase-web --timeout=60s >/dev/null 2>&1 \
    && pass "brewbase-web deployed through the GitOps stand-in" || fail "brewbase-web is not Available"
else
  fail "no kubeconfig at $KC (cluster layer not applied)"
fi
[ "$FAILS" -eq 0 ] && echo "All checks passed." || echo "$FAILS check(s) failed."
exit $FAILS

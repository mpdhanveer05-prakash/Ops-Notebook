#!/usr/bin/env bash
# The gate: Trivy, Checkov and Conftest on the plan JSON, plus a review of suppressions.
# Prints PASS/FAIL lines; exits non-zero on any FAIL. Needs terraform or tofu, trivy, checkov, conftest.
set -uo pipefail
WORK="${C13_LAB15_DIR:-$HOME/c13-lab15}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS+1)); }

if [ "${1:-}" = "--cleaned" ]; then
  [ -d "$WORK" ] && fail "working folder still exists" || pass "working folder removed"
  exit $FAILS
fi

[ -f "$WORK/main.tf" ] || { fail "$WORK/main.tf missing (run setup.sh)"; exit 1; }
IAC="${IAC:-}"
if [ -z "$IAC" ]; then
  for t in terraform tofu; do command -v "$t" >/dev/null 2>&1 && { IAC="$t"; break; }; done
fi
[ -n "$IAC" ] || { fail "neither terraform nor tofu is installed"; exit 1; }
for t in trivy checkov conftest; do command -v "$t" >/dev/null 2>&1 || { fail "$t is not installed"; exit 1; }; done

CHECKS="CKV_AWS_53,CKV_AWS_54,CKV_AWS_55,CKV_AWS_56,CKV_AWS_24,CKV_AWS_3"
cd "$WORK"
if ! "$IAC" init -input=false >/dev/null 2>&1; then fail "$IAC init failed"; exit 1; fi
if ! "$IAC" plan -input=false -out=plan.out >/dev/null 2>&1; then fail "$IAC plan failed"; exit 1; fi
"$IAC" show -json plan.out > plan.json
pass "plan produced plan.json"

# Trivy on the configuration (inline ignores are honoured here) and on the plan.
trivy config --quiet --severity HIGH,CRITICAL --exit-code 1 main.tf >/tmp/c13l15-trivy.log 2>&1 \
  && pass "trivy: no HIGH or CRITICAL findings" || fail "trivy: findings remain (see /tmp/c13l15-trivy.log)"

# Checkov on the plan with the gate's check list.
checkov -f plan.json --framework terraform_plan --check "$CHECKS" --quiet --compact >/tmp/c13l15-checkov.log 2>&1 \
  && pass "checkov: gate checks pass" || fail "checkov: gate checks fail (see /tmp/c13l15-checkov.log)"

# Conftest policy on the plan, and the policy's own tests.
if [ -f policy/tags.rego ]; then
  conftest test plan.json -p policy >/tmp/c13l15-conftest.log 2>&1 \
    && pass "conftest: plan satisfies the policy" || fail "conftest: plan violates the policy (see /tmp/c13l15-conftest.log)"
  conftest verify -p policy >/tmp/c13l15-verify.log 2>&1 \
    && pass "conftest verify: policy tests pass" || fail "conftest verify failed (see /tmp/c13l15-verify.log)"
  ls policy/*_test.rego >/dev/null 2>&1 && pass "policy has a test file" || fail "policy has no *_test.rego"
else
  fail "policy/tags.rego is missing"
fi

# Suppression review: every checkov:skip needs a reason; no blanket Trivy ignore; the SSH rule must be gone.
if grep -nE 'checkov:skip=[A-Z0-9_]+[[:space:]]*$' main.tf >/dev/null; then
  fail "a checkov:skip has no reason after the check ID"
else
  pass "no unexplained checkov:skip"
fi
grep -qE 'CKV_AWS_3([^0-9]|$)' main.tf && fail "the unencrypted-volume check is still being skipped" || pass "encryption check is not skipped"
grep -nE 'trivy:ignore:\*' main.tf >/dev/null && fail "blanket trivy:ignore:*" || pass "no blanket trivy ignore"
grep -nE 'from_port[[:space:]]*=[[:space:]]*22' main.tf >/dev/null && fail "port 22 rule still present" || pass "no port 22 rule"

[ "$FAILS" -eq 0 ] && echo "All checks passed." || echo "$FAILS check(s) failed."
exit $FAILS

#!/usr/bin/env bash
# Validation: prints PASS/FAIL/SKIP lines; exits non-zero if any FAIL.
set -uo pipefail
WORK="${C13_LAB14_DIR:-$HOME/c13-lab14}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS+1)); }
skip() { echo "SKIP $*"; }

if [ "${1:-}" = "--cleaned" ]; then
  [ -d "$WORK" ] && fail "working folder still exists" || pass "working folder removed"
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    docker ps -a --format '{{.Names}}' | grep -qx brewbase-web-dev && fail "container brewbase-web-dev still exists" || pass "no leftover container"
  fi
  exit $FAILS
fi

[ -d "$WORK" ] || { fail "$WORK does not exist (run setup.sh)"; exit 1; }
TOOLS=()
for t in terraform tofu; do command -v "$t" >/dev/null 2>&1 && TOOLS+=("$t"); done
[ ${#TOOLS[@]} -gt 0 ] || { fail "neither terraform nor tofu is installed"; exit 1; }

# 1. Static: the tests the lesson asks for exist.
PLAN="$WORK/tests/plan.tftest.hcl"
if [ -f "$PLAN" ]; then
  grep -q 'mock_provider "docker"' "$PLAN" && pass "plan tests use mock_provider" || fail "plan tests do not use mock_provider"
  grep -q 'expect_failures' "$PLAN" && pass "plan tests contain an expect_failures case" || fail "no expect_failures case"
  N=$(grep -c '^run "' "$PLAN" || true)
  [ "$N" -ge 4 ] && pass "plan tests contain $N run blocks" || fail "only $N run blocks (need 4 or more)"
else
  fail "tests/plan.tftest.hcl is missing"
fi

# 2. TFLint (optional tool).
if command -v tflint >/dev/null 2>&1; then
  (cd "$WORK" && tflint >/dev/null 2>&1) && pass "tflint clean" || fail "tflint reported issues"
else
  skip "tflint not installed"
fi

# 3. Plan-mode tests with each tool, and the mutation check.
for t in "${TOOLS[@]}"; do
  rm -rf "$WORK/.terraform" "$WORK/.terraform.lock.hcl"
  (cd "$WORK" && "$t" init -input=false >/dev/null 2>&1) || { fail "$t init failed"; continue; }
  if (cd "$WORK" && "$t" test -no-color >/tmp/c13l14-$t.log 2>&1); then
    if grep -Eq 'Success! [1-9][0-9]* passed' /tmp/c13l14-$t.log; then pass "$t test: plan-mode tests pass"; else fail "$t test passed but ran no tests"; fi
  else
    fail "$t test: plan-mode tests fail (see /tmp/c13l14-$t.log)"
  fi
  # Mutation: introduce a naming bug in main.tf; the tests must catch it. main.tf is restored afterwards.
  cp "$WORK/main.tf" "$WORK/main.tf.orig"
  sed -i 's/brewbase-web-\${var.environment}/brewbase-${var.environment}/' "$WORK/main.tf"
  if cmp -s "$WORK/main.tf" "$WORK/main.tf.orig"; then
    fail "$t: could not inject the mutation into main.tf"
  elif (cd "$WORK" && "$t" test -no-color >/dev/null 2>&1); then
    fail "$t: the naming bug was NOT caught by the tests"
  else
    pass "$t: a deliberate naming bug is caught"
  fi
  mv "$WORK/main.tf.orig" "$WORK/main.tf"
done

# 4. Apply-mode test only when Docker answers.
if [ -f "$WORK/integration/apply.tftest.hcl" ]; then
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    t="${TOOLS[0]}"
    (cd "$WORK" && "$t" test -test-directory=integration -no-color >/tmp/c13l14-apply.log 2>&1) && pass "$t test: apply-mode test passes" || fail "apply-mode test fails (see /tmp/c13l14-apply.log)"
  else
    skip "Docker daemon not reachable: apply-mode test not run"
  fi
else
  fail "integration/apply.tftest.hcl is missing"
fi

[ "$FAILS" -eq 0 ] && echo "All checks passed." || echo "$FAILS check(s) failed."
exit $FAILS

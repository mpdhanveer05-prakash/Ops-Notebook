#!/usr/bin/env bash
# C11-LAB01 check: Makefile pipeline passes, fails on a planted lint error and a planted failing test,
# and a timing table exists. Prints PASS/FAIL lines; exits non-zero if any check fails.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab01}"
REPO="$LAB_DIR/brewbase"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

cd "$REPO" 2>/dev/null || { echo "FAIL no $REPO (run setup.sh)"; exit 1; }
[ -f Makefile ] || { echo "FAIL no Makefile in $REPO"; exit 1; }

for target in lint test build package ci; do
  if grep -Eq "^${target}:" Makefile; then pass "Makefile has target $target"; else fail "Makefile has no target $target"; fi
done

if make ci >/tmp/c11-lab01-ci.log 2>&1; then pass "make ci succeeds on the clean repository"; else fail "make ci failed on the clean repository (see /tmp/c11-lab01-ci.log)"; fi
ls orders-api/dist/*.tgz >/dev/null 2>&1 && pass "package stage produced a .tgz" || fail "no .tgz in orders-api/dist"

# Planted lint error
cp orders-api/src/validate.js /tmp/c11-lab01-validate.js.bak
printf '\nconst plantedUnused = 1;\n' >> orders-api/src/validate.js
if make ci >/tmp/c11-lab01-lint.log 2>&1; then fail "make ci still passes with a planted lint error"; else pass "make ci fails on a planted lint error"; fi
cp /tmp/c11-lab01-validate.js.bak orders-api/src/validate.js

# Planted failing test
cp orders-api/test/unit/validate.test.js /tmp/c11-lab01-test.js.bak
sed -i 's/assert.equal(r.ok, true);/assert.equal(r.ok, false);/' orders-api/test/unit/validate.test.js
if make ci >/tmp/c11-lab01-test.log 2>&1; then fail "make ci still passes with a failing test"; else pass "make ci fails on a failing test"; fi
cp /tmp/c11-lab01-test.js.bak orders-api/test/unit/validate.test.js

if make ci >/tmp/c11-lab01-ci2.log 2>&1; then pass "make ci passes again after the plants are removed"; else fail "make ci does not recover after the plants are removed"; fi

# Timing table
if [ -f timings.md ] && [ "$(grep -Ec '^\| (deps|lint|test|build|package) \| [0-9]+ \|' timings.md)" -eq 5 ] && grep -Eq '^\| total \| [0-9]+' timings.md; then
  pass "timings.md has a row for each of the five stages and a total"
else
  fail "timings.md missing or incomplete (run: bash scripts/timings.sh timings.md)"
fi

[ -f FAILURE_ORDER.md ] && pass "FAILURE_ORDER.md exists" || fail "FAILURE_ORDER.md missing"

[ "$FAILS" -eq 0 ] && { echo "ALL CHECKS PASSED"; exit 0; }
echo "$FAILS check(s) failed"
exit 1

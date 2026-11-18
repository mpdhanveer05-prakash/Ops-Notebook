#!/usr/bin/env bash
# C11-LAB03 check (local part): static checks of the workflow, then the commands its jobs run.
# The hosted proof (cache hit on the second run, blocked pull request, artifact download) is manual.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab03}"
REPO="$LAB_DIR/brewbase"
WF="$REPO/.github/workflows/orders-api-ci.yml"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import yaml' >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "FAIL no Python with PyYAML"; exit 1; }
[ -f "$WF" ] || { echo "FAIL no $WF"; exit 1; }

# ---- static structure of the workflow ----
if (cd "$LAB_DIR/tools" && "$PY" - "$WF" <<'PYEOF'
import sys
import wfcheck as w
wf = w.load_workflow(sys.argv[1])
r = w.Report()
jobs = w.jobs(wf)
text = open(sys.argv[1], encoding="utf-8").read()
perm = wf.get("permissions")
r.check(isinstance(perm, dict) and perm.get("contents") == "read", "workflow permissions are contents: read")
ev = w.events(wf)
r.check("push" in ev and "pull_request" in ev, "runs on push and pull_request")
r.check(all(j in jobs for j in ("lint", "unit", "integration")), "jobs lint, unit and integration exist")
unit = jobs.get("unit", {})
matrix = ((unit.get("strategy") or {}).get("matrix") or {})
r.check(len(matrix.get("node", [])) >= 2, "unit job has a Node.js matrix with two or more versions")
r.check((unit.get("strategy") or {}).get("fail-fast") is False, "matrix uses fail-fast: false")
r.check("cache: npm" in text and "cache-dependency-path" in text, "setup-node uses the npm cache keyed by the lock file")
r.check("npm ci" in text and "npm install" not in text, "dependencies are installed with npm ci")
r.check("test:ci" in text, "unit job runs the coverage-gated test script")
svc = (jobs.get("integration", {}).get("services") or {}).get("postgres", {})
r.check("postgres" in str(svc.get("image", "")), "integration job has a PostgreSQL service container")
r.check("health-cmd" in str(svc.get("options", "")), "the service container has a health check")
r.check("actions/upload-artifact@v7" in text or "actions/upload-artifact@v6" in text or "actions/upload-artifact@v5" in text or "actions/upload-artifact@v4" in text, "test report uploaded with upload-artifact v4 or newer")
r.check("upload-artifact@v3" not in text and "set-output" not in text, "no removed or deprecated syntax")
r.check("ci-success" in jobs and jobs["ci-success"].get("if") == "always()", "an always() aggregate job (ci-success) exists for the required check")
bad = w.unpinned_refs(w.uses_refs(wf))
r.check(not bad, "actions use a version, not a moving branch")
r.finish()
PYEOF
); then :; else FAILS=$((FAILS + 1)); fi

# ---- the commands the jobs run ----
cd "$REPO/orders-api" || exit 1
if npm ci --no-audit --no-fund >/tmp/c11-lab03-ci.log 2>&1; then pass "npm ci"; else fail "npm ci (see /tmp/c11-lab03-ci.log)"; fi
if npm run --silent lint >/dev/null 2>&1 && npm run --silent format:check >/dev/null 2>&1; then pass "lint and format check"; else fail "lint or format check"; fi
if npm run --silent test:ci >/tmp/c11-lab03-test.log 2>&1; then pass "unit tests with the 80 percent coverage gate"; else fail "unit tests (see /tmp/c11-lab03-test.log)"; fi
[ -s reports/junit.xml ] && pass "JUnit report written to reports/junit.xml" || fail "no reports/junit.xml"
if npm run --silent test:integration >/tmp/c11-lab03-int.log 2>&1; then pass "integration tests run (skipped without DATABASE_URL)"; else fail "integration test command failed"; fi

# a failing test must fail the gate, and the annotation script must report it
cp test/unit/validate.test.js /tmp/c11-lab03-vt.bak
sed -i 's/assert.equal(r.ok, true);/assert.equal(r.ok, false);/' test/unit/validate.test.js
if npm run --silent test:ci >/dev/null 2>&1; then fail "a planted failing test did not fail test:ci"; else pass "a planted failing test fails test:ci"; fi
if node scripts/report-failures.js reports/junit.xml | grep -q '^::error '; then pass "report-failures.js emits an ::error annotation"; else fail "no ::error annotation produced"; fi
cp /tmp/c11-lab03-vt.bak test/unit/validate.test.js

# a coverage drop must fail the gate (the threshold is enforced by node, not by convention)
if node --test --experimental-test-coverage --test-coverage-lines=99 --test-coverage-include='src/**/*.js' test/unit/ >/dev/null 2>&1; then
  fail "a 99 percent threshold passed; the gate is not enforcing"
else
  pass "a higher coverage threshold fails the run (the gate enforces)"
fi
rm -rf reports coverage
[ "$FAILS" -eq 0 ] && { echo "ALL CHECKS PASSED"; exit 0; }
echo "$FAILS check(s) failed"; exit 1

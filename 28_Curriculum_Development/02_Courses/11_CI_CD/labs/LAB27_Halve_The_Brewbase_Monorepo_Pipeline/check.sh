#!/usr/bin/env bash
# C11-LAB27 check (local part): the optimised workflow has the six optimisations, and the job-graph model meets the targets.
# The measured runs on GitHub (real before/after minutes and run links) are manual evidence in RESULTS.md.
set -uo pipefail
PY=python3; "$PY" -c pass >/dev/null 2>&1 || PY=python
LAB_DIR="${LAB_DIR:-$HOME/c11-lab27}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL no $LAB_DIR (run setup.sh)"; exit 1; }
W=.github/workflows/monorepo.yml
[ -f "$W" ] || { echo "FAIL no $W"; exit 1; }

grep -qE 'cache: (npm|pip)|actions/cache@|cache: true' "$W" && pass "dependency caching is configured" || fail "no dependency cache (setup-* cache: or actions/cache)"
grep -qE 'cache-from:.*type=(gha|registry)' "$W" && grep -qE 'cache-to:.*type=(gha|registry)' "$W" && pass "Docker layer cache (cache-from and cache-to)" || fail "no BuildKit cache-from/cache-to"
grep -qE 'git diff|paths:|paths-ignore:' "$W" && pass "selective execution (change detection or paths filters)" || fail "no change detection (git diff or paths filters)"
[ "$(grep -cE '^[[:space:]]+needs:' "$W")" -ge 3 ] && pass "jobs are connected as a DAG with needs" || fail "fewer than three jobs use needs"
grep -q 'matrix:' "$W" && grep -qE -- '--shard' "$W" && pass "test sharding with a matrix" || fail "no matrix with test sharding (--shard)"
grep -q 'concurrency:' "$W" && grep -q 'cancel-in-progress' "$W" && pass "concurrency group with cancellation" || fail "no concurrency group with cancel-in-progress"
grep -q 'timeout-minutes' "$W" && pass "timeouts are set" || fail "no timeout-minutes"

out="$("$PY" critical_path.py model/baseline.json model/optimised.json --compare)"
echo "$out" | sed -n 's/^wall-clock saving/INFO full run: wall-clock saving/p'
saving="$(echo "$out" | sed -n 's/^wall-clock saving: \([0-9]*\)%.*/\1/p')"
[ "${saving:-0}" -ge 40 ] && pass "model: a full run is at least 40 percent faster ($saving percent)" || fail "model: full-run saving is only ${saving:-0} percent"
web="$("$PY" critical_path.py model/optimised.json --changed web | sed -n 's/^model.*wall-clock \([0-9.]*\) min.*/\1/p')"
"$PY" -c "import sys; sys.exit(0 if float('${web:-99}') < 5 else 1)" && pass "model: a web-only change finishes in $web minutes (target under 5)" || fail "model: web-only change takes ${web:-?} minutes (target under 5)"

if [ -f RESULTS.md ] && grep -qi 'before' RESULTS.md && grep -qi 'after' RESULTS.md; then pass "RESULTS.md has a before/after table"; else fail "RESULTS.md with a before/after table is missing"; fi
n="$(grep -c 'https://github.com/' RESULTS.md 2>/dev/null || true)"
echo "INFO RESULTS.md contains ${n:-0} GitHub run link(s); the lab asks for links to the baseline and optimised runs (manual evidence)"

[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))

#!/usr/bin/env bash
# C11-LAB26 check (local part): the gating policy, then real scanners on the planted project if they are installed.
# The GitHub parts (SARIF alerts on pull requests, main staying green) are manual.
set -uo pipefail
PY=python3; "$PY" -c pass >/dev/null 2>&1 || PY=python
LAB_DIR="${LAB_DIR:-$HOME/c11-lab26}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL no $LAB_DIR (run setup.sh)"; exit 1; }

if "$PY" policy_gate.py --selftest >selftest.log 2>&1; then pass "policy_gate.py self-test"; else fail "policy_gate.py self-test (see selftest.log)"; fi
if "$PY" policy_gate.py sample/trivy-sample.json --exceptions exceptions.json --block CRITICAL,HIGH,MEDIUM --fixed-only >/dev/null; then
  fail "the sample report (critical finding present) should be blocked"; else pass "the original report is blocked by the policy"; fi
if [ -f trivy-fixed.json ]; then
  if "$PY" policy_gate.py trivy-fixed.json --exceptions exceptions.json --block CRITICAL,HIGH,MEDIUM --fixed-only >/dev/null; then
    pass "after the upgrade and a time-limited exception the gate passes"; else fail "the fixed report is still blocked (add the exception for the medium finding and remove the critical one)"; fi
  if "$PY" policy_gate.py trivy-fixed.json --exceptions exceptions.json --block CRITICAL,HIGH,MEDIUM --fixed-only --today 2099-01-01 >/dev/null; then
    fail "expired exceptions must stop waiving findings"; else pass "once the exceptions expire the gate blocks again"; fi
else
  fail "trivy-fixed.json not found (write the fixed report; solution.sh shows one way)"
fi
for needle in gitleaks semgrep 'trivy fs' 'trivy image' cyclonedx upload-sarif; do
  grep -q "$needle" workflows/security.yml && pass "workflow mentions $needle" || fail "workflow does not mention $needle"
done
# real scanners, only if installed
if command -v gitleaks >/dev/null 2>&1; then
  (cd planted && gitleaks dir --no-banner . >/dev/null 2>&1) && echo "INFO gitleaks found nothing in planted/ (plant a fake token to see it fail)" || pass "gitleaks reports a finding in planted/"
else echo "SKIP gitleaks is not installed"; fi
if command -v semgrep >/dev/null 2>&1; then
  (cd planted && semgrep scan --config p/default --error --quiet . >/dev/null 2>&1) && fail "semgrep found no injection flaw in planted/" || pass "semgrep flags the planted command injection"
else echo "SKIP semgrep is not installed"; fi
if command -v trivy >/dev/null 2>&1; then
  echo "INFO trivy is installed: run 'trivy fs --severity HIGH,CRITICAL planted' (needs its vulnerability database from the network)"
else echo "SKIP trivy is not installed"; fi

[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))

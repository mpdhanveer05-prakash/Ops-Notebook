#!/usr/bin/env bash
# C05-LAB21 check (run with sudo):
#   sudo bash check.sh            service run succeeds, timer scheduled, secret protected, lock and dry-run work
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed everything
set -uo pipefail
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ $EUID -ne 0 ]]; then echo "FAIL run with sudo"; exit 1; fi

if [[ ${1:-} == --cleaned ]]; then
  for p in /opt/brewops /etc/brewops /etc/systemd/system/brewops-report.service /etc/systemd/system/brewops-report.timer /var/lib/brewops; do
    if [[ -e $p ]]; then fail "$p still exists"; else pass "$p is gone"; fi
  done
  if id brewops >/dev/null 2>&1; then fail "user brewops still exists"; else pass "user brewops is gone"; fi
  exit $((fails > 0))
fi

# 1. the scheduled service itself
if systemctl start brewops-report.service 2>/dev/null; then pass "systemctl start brewops-report.service exited 0"
else fail "systemctl start brewops-report.service failed (see: journalctl -u brewops-report.service -n 20)"; fi
res=$(systemctl show -p Result --value brewops-report.service 2>/dev/null || true)
if [[ $res == success ]]; then pass "service Result=success"; else fail "service Result=${res:-unknown}"; fi
if [[ -s /var/lib/brewops/report.json ]] && python3 -c 'import json; json.load(open("/var/lib/brewops/report.json"))' 2>/dev/null; then
  pass "report.json exists and is valid JSON"
else
  fail "report.json missing or invalid"
fi

# 2. the unit definition
unit=$(systemctl cat brewops-report.service 2>/dev/null || true)
if grep -q '^ExecStart=/opt/brewops/venv/bin/python ' <<<"$unit"; then pass "ExecStart uses the venv interpreter"; else fail "ExecStart does not use /opt/brewops/venv/bin/python"; fi
if grep -q '^WorkingDirectory=' <<<"$unit"; then pass "WorkingDirectory is set"; else fail "WorkingDirectory is not set"; fi
if grep -q '^EnvironmentFile=' <<<"$unit"; then pass "EnvironmentFile is set"; else fail "EnvironmentFile is not set"; fi

# 3. the secret
mode=$(stat -c %a /etc/brewops/token 2>/dev/null || echo missing)
if [[ $mode == 600 || $mode == 640 || $mode == 400 ]]; then pass "token file mode is $mode"; else fail "token file mode is $mode (expected 600, 640 or 400)"; fi
if runuser -u brewops -- test -r /etc/brewops/token 2>/dev/null; then pass "user brewops can read the token file"; else fail "user brewops cannot read the token file"; fi

# 4. the timer
if systemctl is-enabled --quiet brewops-report.timer 2>/dev/null; then pass "timer is enabled"; else fail "timer is not enabled"; fi
nxt=$(systemctl show -p NextElapseUSecRealtime --value brewops-report.timer 2>/dev/null || true)
if [[ -n $nxt ]]; then pass "timer has a next run: $nxt"; else fail "timer has no next run (is it started?)"; fi

# 5. dry-run and locking, run as brewops with a private state directory
tmp=$(mktemp -d); chown brewops "$tmp"
trap 'rm -rf "$tmp"' EXIT
envs=(env BREWOPS_API_URL=http://127.0.0.1:3000 BREWOPS_TOKEN_FILE=/etc/brewops/token BREWOPS_REPORT_DIR="$tmp" BREWOPS_LOCK="$tmp/lock")
py=/opt/brewops/venv/bin/python
script=/opt/brewops/bin/nightly_report.py
if (cd /opt/brewops && runuser -u brewops -- "${envs[@]}" "$py" "$script" --dry-run >"$tmp/dry.out" 2>&1) && [[ ! -e $tmp/report.json ]]; then
  pass "--dry-run exits 0 and writes no report"
else
  fail "--dry-run missing, failing, or it wrote a report"
fi
(cd /opt/brewops && runuser -u brewops -- "${envs[@]}" "$py" "$script" --hold 4 >"$tmp/first.out" 2>&1) &
sleep 1.5
(cd /opt/brewops && runuser -u brewops -- "${envs[@]}" "$py" "$script" >"$tmp/second.out" 2>&1)
rc=$?
wait
if [[ $rc -eq 75 ]]; then pass "second overlapping run was refused with exit 75"; else fail "second overlapping run exited $rc (expected 75)"; fi
written=$(cat "$tmp/first.out" "$tmp/second.out" | grep -c 'report written' || true)
if [[ $written -eq 1 ]]; then pass "exactly one of two overlapping runs executed"; else fail "$written of two overlapping runs executed (expected 1)"; fi
exit $((fails > 0))

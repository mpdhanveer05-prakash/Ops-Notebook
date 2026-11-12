#!/usr/bin/env bash
# C06-LAB03 check: run ~/c06-lab03/check-orders.sh (or LAB03_SCRIPT=path) against the c06-lab03-orders stub
# in four states (healthy, slow, HTTP 500, stopped) and check its exit status and one-line message.
#   bash check.sh            the harness (uses sudo to change the stub)
#   bash check.sh --cleaned  confirm cleanup.sh removed the stub and ~/c06-lab03
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
script=${LAB03_SCRIPT:-$HOME/c06-lab03/check-orders.sh}
unit=c06-lab03-orders
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e /etc/systemd/system/$unit.service ]] && fail "unit file still installed" || pass "unit file removed"
  [[ -e /usr/local/lib/c06-lab03 || -e /var/lib/c06-lab03 ]] && fail "stub files remain" || pass "stub files removed"
  [[ -e $HOME/c06-lab03 ]] && fail "$HOME/c06-lab03 still exists" || pass "$HOME/c06-lab03 removed"
  exit $((fails > 0))
fi

[[ -f $script ]] || { echo "FAIL $script not found (run setup.sh, then write it)"; exit 1; }
[[ -f /etc/systemd/system/$unit.service ]] || { echo "FAIL stub unit not installed (run setup.sh)"; exit 1; }

set_mode() { echo "$1" | as_root tee /var/lib/c06-lab03/mode >/dev/null; }
wait_up() {
  local _
  for _ in $(seq 1 20); do curl -s -o /dev/null --max-time 1 http://127.0.0.1:13080/healthz && return 0; sleep 0.25; done
  return 1
}
# case NAME EXPECTED_STATUS EXPECTED_PREFIX
run_case() {
  local name=$1 want=$2 prefix=$3 out rc start secs lines
  start=$(date +%s)
  out=$(ORDERS_UNIT=$unit ORDERS_PORT=13080 timeout 20 bash "$script" 2>/dev/null) && rc=0 || rc=$?
  secs=$(( $(date +%s) - start ))
  lines=$(grep -c . <<<"$out" || true)
  [[ $rc -eq $want ]] && pass "$name: exit status $rc" || fail "$name: exit status $rc, expected $want (output: ${out:-none})"
  [[ $out == "$prefix"* && $lines -eq 1 ]] && pass "$name: one line starting '$prefix'" \
    || fail "$name: expected one line starting '$prefix', got: ${out:-nothing}"
  ((secs <= 6)) && pass "$name: finished in ${secs}s" || fail "$name: took ${secs}s (use curl --max-time 2)"
}

as_root systemctl start "$unit"
set_mode ok;    wait_up || fail "stub did not start (systemctl status $unit)"
run_case healthy 0 "OK"
set_mode slow;  run_case slow 1 "DEGRADED"
set_mode error; run_case "HTTP 500" 1 "DEGRADED"
set_mode ok;    as_root systemctl stop "$unit"
run_case stopped 2 "DOWN"
as_root systemctl start "$unit"; wait_up || true

out=$(bash "$script" --no-such-option 2>&1 >/dev/null) && rc=0 || rc=$?
[[ $rc -ne 0 && -n $out ]] && pass "unknown option: exit $rc with a message on stderr" \
  || fail "unknown option: exit $rc, stderr '${out}' (expected non-zero and a usage message)"
[[ $(head -n 1 "$script") == '#!/usr/bin/env bash' || $(head -n 1 "$script") == '#!/bin/bash' ]] \
  && pass "shebang is Bash" || fail "first line is not a Bash shebang"
if command -v shellcheck >/dev/null; then
  shellcheck "$script" >/dev/null 2>&1 && pass "shellcheck: no findings" || fail "shellcheck: findings; run shellcheck $script"
else fail "shellcheck: not installed (run setup.sh)"; fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))

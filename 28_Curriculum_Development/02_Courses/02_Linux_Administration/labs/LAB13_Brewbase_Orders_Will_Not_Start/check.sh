#!/usr/bin/env bash
# C02-LAB13 check: is brewbase-orders running, healthy and fixed the right way?
#   bash check.sh            check your work (no sudo needed)
#   bash check.sh --cleaned  confirm cleanup.sh removed the lab installation
# Prints PASS/FAIL lines; exits 0 only if everything passes.
set -euo pipefail

svc=brewbase-orders.service
unit=/etc/systemd/system/$svc
envf=/etc/brewbase/orders.env
logdir=/var/log/brewbase
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
prop() { systemctl show "$svc" -P "$1" 2>/dev/null || true; }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -f $unit ]] && grep -q 'installed by a C02 lab script' "$unit"; then
    fail "the lab's $unit is still installed"
  else
    pass "the lab's unit file is gone (or your own earlier installation was restored)"
  fi
  [[ $(systemctl is-active orders-debug.service 2>/dev/null || true) == active ]] \
    && fail "orders-debug.service is still running" || pass "orders-debug.service is not running"
  [[ -e /var/lib/c02-orders-lab ]] && fail "/var/lib/c02-orders-lab still exists" || pass "lab state directory is gone"
  exit $((fails > 0))
fi

[[ -f $unit ]] || { echo "FAIL $unit not found (run setup.sh first)"; exit 1; }

load=$(prop LoadState)
[[ $load == loaded ]] && pass "unit loads without errors" || fail "unit LoadState is '$load' (try: systemd-analyze verify $unit)"

state=$(prop ActiveState)/$(prop SubState)
[[ $state == active/running ]] && pass "service is active (running)" || fail "service is '$state', result '$(prop Result)'"

[[ $(systemctl is-enabled "$svc" 2>/dev/null || true) == enabled ]] && pass "service is enabled at boot" \
  || fail "service is not enabled at boot"

user=$(prop User)
[[ $user == brewbase ]] && pass "service runs as the brewbase account" || fail "service runs as '${user:-root}', not brewbase"

restart=$(prop Restart)
[[ $restart == on-failure ]] && pass "Restart=on-failure kept (no Restart=always loop hiding faults)" \
  || fail "Restart is '$restart'; the design is on-failure"

if [[ -f $envf ]]; then
  pass "EnvironmentFile $envf exists"
  if grep -qE '^[A-Z_]+=.*#' "$envf"; then
    fail "$envf has a '#' after a value; systemd keeps it as part of the value"
  else
    pass "$envf has no comments after values"
  fi
else
  fail "EnvironmentFile $envf is missing"
fi

owner=$(stat -c %U "$logdir" 2>/dev/null || echo missing)
mode=$(stat -c %a "$logdir" 2>/dev/null || echo 0)
[[ $owner == brewbase ]] && pass "$logdir belongs to brewbase" || fail "$logdir belongs to '$owner'"
(( (8#$mode & 2) == 0 )) && pass "$logdir is not world-writable ($mode)" || fail "$logdir is world-writable ($mode): use ownership, not 777"

[[ $(systemctl is-active orders-debug.service 2>/dev/null || true) == active ]] \
  && fail "orders-debug.service is still running (it held port 3000)" || pass "no stray debug server is running"

body=$(curl -fsS --max-time 3 http://127.0.0.1:3000/healthz 2>/dev/null || true)
if [[ $body == *'"status": "ok"'* ]]; then
  pass "GET /healthz -> 200 ok"
  hpid=$(sed -n 's/.*"pid": \([0-9]*\).*/\1/p' <<< "$body")
  [[ $hpid == "$(prop MainPID)" ]] && pass "the answer comes from the service's Main PID ($hpid)" \
    || fail "port 3000 answers from PID $hpid, but the service's Main PID is $(prop MainPID)"
else
  fail "GET http://127.0.0.1:3000/healthz did not return ok"
fi
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 -H 'Content-Type: application/json' \
       -d '{"item": "check.sh test", "qty": 1}' http://127.0.0.1:3000/orders || true)
[[ $code == 201 ]] && pass "POST /orders -> 201 (the service can write its log)" || fail "POST /orders -> ${code:-no answer}"

if ((fails == 0)); then echo "All checks passed. Finish your incident note, then: bash setup.sh --reveal"; else echo "$fails check(s) failed."; fi
exit $((fails > 0))

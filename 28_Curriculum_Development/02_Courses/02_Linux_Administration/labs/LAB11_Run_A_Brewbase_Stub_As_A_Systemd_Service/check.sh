#!/usr/bin/env bash
# C02-LAB11 check: is brewbase-orders.service built to the specification, and does it behave?
# It reads the settings as systemd computed them, kills the main process with SIGKILL to test the restart,
# and calls /healthz on port 3000.
#   sudo bash check.sh            check your work (re-runs itself with sudo)
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed everything
# Prints PASS/FAIL lines; exits 0 only if everything passes. The reboot test is yours to do (README step 9).
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

svc=brewbase-orders.service
unit=/etc/systemd/system/$svc
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
prop() { systemctl show -p "$1" --value "$svc" 2>/dev/null || true; }
health() { curl -s -o /dev/null -w '%{http_code}' --max-time 3 "http://127.0.0.1:$1/healthz" 2>/dev/null || true; }

if [[ ${1:-} == --cleaned ]]; then
  for p in "$unit" "$unit.d" /var/lib/c02-lab11; do
    [[ -e $p ]] && fail "$p still exists" || pass "$p is gone"
  done
  [[ $(health 3000) == 200 ]] && fail "something still answers on port 3000" || pass "nothing answers on port 3000"
  exit $((fails > 0))
fi

[[ -f $unit ]] && pass "unit file $unit exists" || { echo "FAIL no $unit: write the unit file"; exit 1; }

# Identity, configuration, restart policy.
[[ $(prop User) == brewbase ]] && pass "User=brewbase" || fail "User is '$(prop User)', expected brewbase"
envfiles=$(prop EnvironmentFiles)
[[ $envfiles == /etc/brewbase/orders.env* ]] && pass "EnvironmentFile=/etc/brewbase/orders.env" \
  || fail "EnvironmentFiles is '${envfiles:-none}', expected /etc/brewbase/orders.env"
[[ -f /etc/brewbase/orders.env ]] && pass "/etc/brewbase/orders.env exists" || fail "/etc/brewbase/orders.env is missing"
[[ $(prop Restart) == on-failure ]] && pass "Restart=on-failure" || fail "Restart is '$(prop Restart)', expected on-failure"

# Limits and sandboxing.
[[ $(prop MemoryMax) == 268435456 ]] && pass "MemoryMax=256M" || fail "MemoryMax is '$(prop MemoryMax)', expected 268435456 (256M)"
[[ $(prop NoNewPrivileges) == yes ]] && pass "NoNewPrivileges=yes" || fail "NoNewPrivileges is not yes"
extra=0
[[ $(prop PrivateTmp) == yes ]] && extra=$((extra + 1))
[[ $(prop ProtectSystem) =~ ^(yes|full|strict)$ ]] && extra=$((extra + 1))
[[ $(prop ProtectHome) =~ ^(yes|read-only|tmpfs)$ ]] && extra=$((extra + 1))
((extra >= 1)) && pass "at least one more sandboxing option ($extra of PrivateTmp/ProtectSystem/ProtectHome)" \
  || fail "no sandboxing option besides NoNewPrivileges (add PrivateTmp, ProtectSystem or ProtectHome)"

# Boot and the drop-in.
[[ $(systemctl is-enabled "$svc" 2>/dev/null || true) == enabled ]] && pass "enabled at boot" || fail "not enabled at boot"
[[ -L /etc/systemd/system/multi-user.target.wants/$svc ]] && pass "wanted by multi-user.target" \
  || fail "no link in multi-user.target.wants (WantedBy=multi-user.target in [Install], then enable)"
if grep -qs 'ORDERS_PORT=3000' "$unit".d/*.conf; then pass "a drop-in in $unit.d sets ORDERS_PORT=3000"
else fail "no drop-in in $unit.d sets ORDERS_PORT=3000"; fi
grep -q 'ORDERS_PORT=3000' "$unit" && fail "ORDERS_PORT=3000 is in the main unit: put it in the drop-in" \
  || pass "the main unit was not edited for the port"

# Running, as the right user, answering on 3000.
[[ $(systemctl is-active "$svc" || true) == active ]] && pass "service is active" || fail "service is not active"
pid=$(prop MainPID)
if [[ -n $pid && $pid != 0 ]]; then
  owner=$(ps -o user= -p "$pid" | tr -d ' ')
  [[ $owner == brewbase ]] && pass "main process $pid runs as brewbase" || fail "main process runs as '$owner'"
fi
[[ $(health 3000) == 200 ]] && pass "GET http://127.0.0.1:3000/healthz -> 200" || fail "GET http://127.0.0.1:3000/healthz -> $(health 3000)"

# Restart after SIGKILL.
if [[ -n $pid && $pid != 0 ]]; then
  before=$(prop NRestarts)
  kill -KILL "$pid"
  new=0
  for _ in $(seq 1 30); do
    new=$(prop MainPID)
    [[ $new != 0 && $new != "$pid" && $(health 3000) == 200 ]] && break
    sleep 0.5
  done
  if [[ $new != 0 && $new != "$pid" && $(health 3000) == 200 ]]; then
    pass "after kill -9 of PID $pid, systemd restarted it as PID $new (NRestarts $before -> $(prop NRestarts))"
  else
    fail "after kill -9 the service did not come back healthy within 15 s"
  fi
fi

if ((fails == 0)); then echo "All checks passed. Now prove the reboot test yourself (README step 9)."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))

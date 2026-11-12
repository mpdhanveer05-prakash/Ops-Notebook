#!/usr/bin/env bash
# C06-LAB18 check: are the jobs timers now, with the required schedules, catch-up, random delay, memory
# limit and a lingering user timer, and is the old cron file gone?
#   sudo bash check.sh            check your work
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed what the lab created
# Prints PASS/FAIL lines; exits 0 only if everything passes.
# shellcheck disable=SC2015  # "test && pass || fail" is safe: pass and fail always return 0
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

u=/etc/systemd/system
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
prop() { systemctl show -p "$2" --value "$1" 2>/dev/null || true; }

if [[ ${1:-} == --cleaned ]]; then
  for p in "$u"/bb-health.service "$u"/bb-health.timer "$u"/bb-nightly.service "$u"/bb-nightly.timer \
    /var/lib/systemd/linger/brewops /var/lib/c06-lab18; do
    [[ -e $p ]] && fail "$p still exists" || pass "$p is gone"
  done
  exit $((fails > 0))
fi

# 1. Timers enabled and armed; services static (not enabled themselves).
for t in bb-health bb-nightly; do
  if [[ ! -f $u/$t.timer || ! -f $u/$t.service ]]; then
    fail "$u/$t.timer and $u/$t.service must both exist"
    continue
  fi
  [[ $(systemctl is-enabled "$t.timer" 2>/dev/null || true) == enabled ]] && pass "$t.timer is enabled" \
    || fail "$t.timer is not enabled (systemctl enable --now $t.timer)"
  [[ $(systemctl is-active "$t.timer" 2>/dev/null || true) == active ]] && pass "$t.timer is active (armed)" \
    || fail "$t.timer is not active"
  st=$(systemctl is-enabled "$t.service" 2>/dev/null || true)
  [[ $st == static ]] && pass "$t.service is static (started by its timer only)" \
    || fail "$t.service is '$st'; enable the timer, not the service, and remove the service's [Install]"
  [[ $(prop "$t.service" Type) == oneshot ]] && pass "$t.service is Type=oneshot" || fail "$t.service is not Type=oneshot"
  [[ $(prop "$t.service" User) == brewbase ]] && pass "$t.service runs as brewbase" || fail "$t.service does not run as brewbase"
done

# 2. Schedules.
mono=$(prop bb-health.timer TimersMonotonic)
cal=$(prop bb-health.timer TimersCalendar)
if [[ $mono == *OnUnitActiveUSec=5min* || $mono == *OnUnitInactiveUSec=5min* || $cal == *'*:00/5:00'* || $cal == *'*:0/5'* ]]; then
  pass "bb-health.timer fires every 5 minutes"
else
  fail "bb-health.timer is not every 5 minutes (monotonic: '${mono:-none}', calendar: '${cal:-none}')"
fi
cal=$(prop bb-nightly.timer TimersCalendar)
[[ $cal == *'02:30:00'* ]] && pass "bb-nightly.timer is scheduled at 02:30" || fail "bb-nightly.timer calendar is '${cal:-none}', expected 02:30"
[[ $(prop bb-nightly.timer Persistent) == yes ]] && pass "bb-nightly.timer has Persistent=true (catch-up)" \
  || fail "bb-nightly.timer has no Persistent=true"
rd=$(prop bb-nightly.timer RandomizedDelayUSec)
[[ -n $rd && $rd != 0 ]] && pass "bb-nightly.timer has a randomised delay ($rd)" || fail "bb-nightly.timer has no RandomizedDelaySec="
mm=$(prop bb-nightly.service MemoryMax)
[[ $mm =~ ^[0-9]+$ ]] && pass "bb-nightly.service has a memory limit ($((mm / 1024 / 1024)) MiB)" \
  || fail "bb-nightly.service has no MemoryMax= (it is '$mm')"
next=$(prop bb-nightly.timer NextElapseUSecRealtime)
[[ -n $next && $next != n/a ]] && pass "list-timers: bb-nightly next run $next" || fail "bb-nightly.timer has no next run"

# 3. Evidence: the health check ran from its timer; the nightly job ran or a catch-up run is pending.
ok=0
for _ in $(seq 1 20); do
  if journalctl -u bb-health.service --since "-2h" -o cat 2>/dev/null | grep -Eq '^(OK|DEGRADED|DOWN):'; then
    ok=1
    break
  fi
  sleep 1
done
((ok)) && pass "bb-health.service has run (journalctl -u bb-health)" || fail "no bb-health.service run in the last 2 hours"

stamp=/var/lib/systemd/timers/stamp-bb-nightly.timer
[[ -e $stamp ]] && pass "bb-nightly.timer has a stamp file (Persistent= remembers the last run)" \
  || fail "no $stamp (Persistent=true missing, or step 7 not done)"
caught=0
journalctl -u bb-nightly.service --since "-2h" -o cat 2>/dev/null | grep -q '^Finished' && caught=1
if ((caught == 0)) && [[ -n $next && $next != n/a ]]; then
  ns=$(date -d "$next" +%s 2>/dev/null || echo 0)
  ((ns > 0 && ns - $(date +%s) <= 16 * 60)) && caught=1
fi
((caught)) && pass "nightly catch-up: a run in the last 2 hours or one pending within the random delay" \
  || fail "no nightly run in the last 2 hours and none pending (simulate the power-off, README step 7)"

# 4. The weekly user timer for brewops, running without a login.
if id brewops >/dev/null 2>&1; then
  uid=$(id -u brewops)
  [[ -e /var/lib/systemd/linger/brewops ]] && pass "linger is enabled for brewops" \
    || fail "linger is not enabled for brewops (loginctl enable-linger brewops)"
  as_brewops() { runuser -u brewops -- env XDG_RUNTIME_DIR="/run/user/$uid" "$@"; }
  ut=$(find /home/brewops/.config/systemd/user -maxdepth 1 -name '*.timer' 2>/dev/null | head -n 1)
  if [[ -n $ut ]]; then
    t=$(basename "$ut")
    [[ $(as_brewops systemctl --user is-enabled "$t" 2>/dev/null || true) == enabled ]] \
      && pass "user timer $t is enabled for brewops" || fail "user timer $t is not enabled"
    [[ $(as_brewops systemctl --user is-active "$t" 2>/dev/null || true) == active ]] \
      && pass "user timer $t is active in brewops' user manager" || fail "user timer $t is not active"
    as_brewops systemctl --user show -p TimersCalendar --value "$t" 2>/dev/null | grep -Eq 'Mon|weekly' \
      && pass "user timer $t runs weekly" || fail "user timer $t is not a weekly calendar schedule"
  else
    fail "no user timer in /home/brewops/.config/systemd/user"
  fi
else
  fail "no brewops account (run setup.sh)"
fi

# 5. The old cron jobs are gone.
if grep -rqs -e check-orders -e bb-nightly-summary /etc/cron.d /etc/crontab /var/spool/cron; then
  fail "a cron entry still runs check-orders or bb-nightly-summary (the jobs would run twice)"
else
  pass "no cron entries for the converted jobs remain"
fi

exit $((fails > 0))

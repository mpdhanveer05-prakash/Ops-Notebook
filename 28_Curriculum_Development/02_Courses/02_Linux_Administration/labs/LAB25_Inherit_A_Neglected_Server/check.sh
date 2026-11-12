#!/usr/bin/env bash
# C02-LAB25 check: is legacy1 healthy and documented?
#   bash check.sh            (uses sudo for a few read-only queries)
#   bash check.sh --cleaned  confirm cleanup.sh removed the lab's units and files
# Prints PASS/FAIL/SKIP lines; exits 0 only if nothing FAILs. SKIP appears only in CI (CI=true).
# shellcheck disable=SC2015  # pass, fail and skip always return 0
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab25_common.sh
source "$here/files/lab25_common.sh"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
skip() { echo "SKIP $*"; }

if [[ ${1:-} == --cleaned ]]; then
  for u in "$FAILED_UNIT" "$DEBUG_UNIT"; do
    [[ -e /etc/systemd/system/$u.service ]] && fail "$u.service still exists" || pass "$u.service is gone"
  done
  [[ -e $LEGACY_DIR ]] && fail "$LEGACY_DIR still exists" || pass "$LEGACY_DIR is gone"
  exit $((fails > 0))
fi

# 1 Time: synchronised by the distribution's time service
if [[ $IN_CI == true ]]; then
  skip "time: the runner's clock is not changed in CI"
else
  sync=$(timedatectl show -p NTPSynchronized --value 2>/dev/null || true)
  ntp=$(timedatectl show -p NTP --value 2>/dev/null || true)
  [[ $ntp == yes ]] && pass "time: NTP synchronisation is enabled" || fail "time: NTP synchronisation is off (timedatectl set-ntp true)"
  systemctl is-enabled --quiet "$(time_unit)" 2>/dev/null && systemctl is-active --quiet "$(time_unit)" \
    && pass "time: $(time_unit) is enabled and running" || fail "time: $(time_unit) is not enabled and running"
  [[ $sync == yes ]] && pass "time: the clock is synchronised" || fail "time: the clock is not synchronised yet (chronyc tracking)"
fi

# 2 No failed units, and the reporting job really works (or was deliberately removed)
if [[ $IN_CI == true ]]; then   # runners may have unrelated failed units: judge only the lab's own
  failed=$(for u in "$FAILED_UNIT" "$DEBUG_UNIT"; do systemctl is-failed --quiet "$u" && echo "$u"; done | paste -sd' ' || true)
else
  failed=$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | paste -sd' ' || true)
fi
[[ -z $failed ]] && pass "units: no failed units" || fail "units: failed units: $failed"
if systemctl is-enabled --quiet "$FAILED_UNIT" 2>/dev/null; then
  exe=$(systemctl show -p ExecStart --value "$FAILED_UNIT" | sed -n 's/.*path=\([^ ;]*\).*/\1/p')
  [[ -x ${exe:-/nonexistent} ]] && pass "units: $FAILED_UNIT runs $exe, which exists" \
                                || fail "units: $FAILED_UNIT is enabled but runs '${exe:-?}', which does not exist"
else
  pass "units: $FAILED_UNIT was disabled (document why in the runbook)"
fi

# 3 The unknown listener is gone, and nothing listens on it
if systemctl is-enabled --quiet "$DEBUG_UNIT" 2>/dev/null || systemctl is-active --quiet "$DEBUG_UNIT" 2>/dev/null; then
  fail "listeners: $DEBUG_UNIT is still enabled or running"
else
  pass "listeners: $DEBUG_UNIT is stopped and disabled"
fi
if grep -Eq "[:.]$DEBUG_PORT\$" <<<"$(as_root ss -tlnH | awk '{print $4}')"; then
  fail "listeners: something still listens on port $DEBUG_PORT"
else
  pass "listeners: nothing listens on port $DEBUG_PORT"
fi

# 4 Kernel: running = newest installed, and no reboot pending
if [[ $IN_CI == true ]]; then
  skip "kernel: CI runners are never rebooted"
else
  newest=$(newest_kernel); running=$(uname -r)
  [[ $running == "$newest" ]] && pass "kernel: running $running is the newest installed" \
                              || fail "kernel: running $running, newest installed $newest (schedule the reboot)"
  reboot_pending && fail "kernel: a reboot is still required" || pass "kernel: no reboot pending"
fi

# 5 Hostname recorded
if [[ $IN_CI == true ]]; then
  skip "hostname: not changed in CI"
else
  [[ $(hostnamectl hostname 2>/dev/null || hostname) == legacy1 ]] && pass "hostname: legacy1" || fail "hostname: is $(hostname), expected legacy1 (do not rename a server you inherit without agreement)"
fi

# 6 Runbook
if [[ -s $RUNBOOK ]]; then
  for section in purpose access services checks "known issues"; do
    grep -Eqi "^#+ .*$section" "$RUNBOOK" && pass "runbook: has a '$section' section" || fail "runbook: no heading containing '$section'"
  done
  for word in "$DEBUG_UNIT" "$FAILED_UNIT" chrony; do
    grep -qi -- "$word" "$RUNBOOK" && pass "runbook: mentions $word" || fail "runbook: does not mention $word"
  done
  n=$(grep -c . "$RUNBOOK")
  ((n >= 25)) && pass "runbook: $n non-empty lines" || fail "runbook: only $n non-empty lines (a useful runbook needs more)"
else
  fail "runbook: $RUNBOOK missing"
fi

if ((fails == 0)); then echo "All checks passed. legacy1 is yours, and documented."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))

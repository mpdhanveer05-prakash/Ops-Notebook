#!/usr/bin/env bash
# C06-LAB19 check: does the next scheduled window produce all five reports, are the faults fixed at their
# cause, and do the incident notes cite evidence?
#   sudo bash check.sh            check your work (moves old reports aside and waits up to 130 s)
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed what the lab created
# Prints PASS/FAIL lines; exits 0 only if everything passes.
# shellcheck disable=SC2015  # "test && pass || fail" is safe: pass and fail always return 0
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
dir=/var/lib/bb-reports
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  for p in /etc/cron.d/bb-lab19 /etc/systemd/system/bb-menu.service /etc/systemd/system/bb-menu.timer \
    /opt/bb-lab19 /usr/local/bin/bbcount "$dir" /var/lib/systemd/linger/bbreport /var/lib/c06-lab19; do
    [[ -e $p ]] && fail "$p still exists" || pass "$p is gone"
  done
  id bbreport >/dev/null 2>&1 && fail "account bbreport still exists" || pass "account bbreport is gone"
  exit $((fails > 0))
fi

[[ -d $dir ]] || {
  echo "FAIL $dir does not exist: run setup.sh"
  exit 1
}

# 1. The next scheduled window must produce every report. Old reports are moved aside so that only
#    reports written by the schedulers from now on count.
old=$(mktemp -d)
find "$dir" -maxdepth 1 -type f -exec mv -t "$old" {} + 2>/dev/null || true
start=$(mktemp)
echo "INFO waiting for the next scheduled window (up to 130 s)..."
want=(orders.txt 'sales-*.txt' stock.txt menu.txt stats.txt)
for _ in $(seq 1 65); do
  missing=0
  for w in "${want[@]}"; do
    [[ -n $(find "$dir" -maxdepth 1 -name "$w" -size +0 -newer "$start" 2>/dev/null) ]] || missing=$((missing + 1))
  done
  ((missing == 0)) && break
  sleep 2
done
for w in "${want[@]}"; do
  f=$(find "$dir" -maxdepth 1 -name "$w" -size +0 -newer "$start" 2>/dev/null | head -n 1)
  if [[ -n $f ]]; then
    owner=$(stat -c %U "$f")
    [[ $owner == bbreport ]] && pass "$(basename "$f") written by the schedule as bbreport" \
      || fail "$(basename "$f") is owned by $owner; it must be produced by the scheduled job, not by hand"
  else
    fail "no fresh $w in $dir after the next window"
  fi
done
# Put back any older reports that were not regenerated (harmless), then tidy up.
find "$old" -maxdepth 1 -type f -exec mv -n -t "$dir" {} + 2>/dev/null || true
rm -rf "$old" "$start"

# 2. Fixed at the cause, not worked around.
cron=/etc/cron.d/bb-lab19
if [[ -f $cron ]]; then
  grep -Ev '^[[:space:]]*#' "$cron" | grep -Eq '(^|[^\\])%' && fail "an unescaped % remains in $cron" \
    || pass "no unescaped % in $cron"
else
  fail "$cron is missing (fix the jobs, do not delete them)"
fi
[[ $(systemctl is-enabled bb-menu.service 2>/dev/null || true) != enabled ]] && pass "bb-menu.service is not enabled" \
  || fail "bb-menu.service is still enabled (it would run once at boot, not on schedule)"
[[ $(systemctl is-enabled bb-menu.timer 2>/dev/null || true) == enabled && $(systemctl is-active bb-menu.timer 2>/dev/null || true) == active ]] \
  && pass "bb-menu.timer is enabled and active" || fail "bb-menu.timer is not enabled and active"
[[ -e /var/lib/systemd/linger/bbreport ]] && pass "linger is enabled for bbreport" || fail "linger is not enabled for bbreport"
if out=$(cd / && runuser -u bbreport -- env -i HOME=/home/bbreport PATH=/usr/bin:/bin /opt/bb-lab19/bin/stock-report 2>&1); then
  pass "stock-report works from any working directory"
else
  fail "stock-report fails when run from / ($out)"
fi

# 3. Incident notes.
notes=$here/incident-notes.md
if [[ -f $notes ]]; then
  n=$(grep -c '^## ' "$notes" || true)
  e=$(grep -ci 'evidence' "$notes" || true)
  ((n >= 5)) && pass "incident notes have $n incidents" || fail "incident notes have $n '## ' sections, need 5"
  ((e >= 5)) && pass "incident notes cite evidence $e times" || fail "incident notes mention evidence $e times, need one per incident"
else
  fail "no $notes (write one '## ' section per job, each with an Evidence: line)"
fi

exit $((fails > 0))

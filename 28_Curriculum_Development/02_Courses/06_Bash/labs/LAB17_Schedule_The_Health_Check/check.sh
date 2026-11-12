#!/usr/bin/env bash
# C06-LAB17 check: is /etc/cron.d/brewbase-ops correct, and is there journal evidence that both jobs ran?
#   sudo bash check.sh            check your work
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed what the lab created
# Prints PASS/FAIL lines; exits 0 only if everything passes.
# shellcheck disable=SC2015  # "test && pass || fail" is safe: pass and fail always return 0
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

f=/etc/cron.d/brewbase-ops
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $f ]] && fail "$f still exists" || pass "$f is gone"
  [[ -e /var/log/brewbase/lab17-sample.log ]] && fail "sample log still exists" || pass "sample log is gone"
  [[ -e /var/lib/c06-lab17 ]] && fail "/var/lib/c06-lab17 still exists" || pass "lab state directory is gone"
  exit $((fails > 0))
fi

unit=cron
[[ -e /usr/lib/systemd/system/crond.service ]] && unit=crond
[[ $(systemctl is-active "$unit" 2>/dev/null || true) == active ]] && pass "$unit.service is active" \
  || fail "$unit.service is not active (sudo systemctl enable --now $unit)"

[[ -f $f ]] || {
  echo "FAIL no $f: write the cron file (README step 3)"
  exit 1
}
pass "$f exists (a name without a dot, so Debian cron reads it)"
[[ $(stat -c '%U:%G %a' "$f") == "root:root 644" ]] && pass "owned by root:root with mode 644" \
  || fail "owner/mode is '$(stat -c '%U:%G %a' "$f")', expected 'root:root 644'"
[[ -z $(tail -c 1 "$f") ]] && pass "file ends with a newline" || fail "last line has no newline; cron ignores it"

# Job lines: not comments, not VAR=value lines.
mapfile -t jobs < <(grep -Ev '^[[:space:]]*(#|$)' "$f" | grep -Ev '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=')
health='' nightly=''
for line in "${jobs[@]}"; do
  [[ $line == *check-orders* ]] && health=$line
  [[ $line == *bb-nightly-summary* || $line == *bb-logs* ]] && nightly=$line
done

if [[ -n $health ]]; then
  read -r m h dom mon dow user _ <<<"$health"
  [[ "$m $h $dom $mon $dow" =~ ^(\*/5|0-59/5|0,5,10,15,20,25,30,35,40,45,50,55)\ \*\ \*\ \*\ \*$ ]] \
    && pass "health job runs every five minutes ($m $h $dom $mon $dow)" \
    || fail "health job schedule is '$m $h $dom $mon $dow', expected */5 * * * *"
  [[ $user == brewbase ]] && pass "health job runs as brewbase" || fail "health job user field is '$user', expected brewbase"
  [[ $health =~ (logger|systemd-cat).*-t[[:space:]]*bb-health ]] && pass "health job logs with the tag bb-health" \
    || fail "health job does not send output to the journal with the tag bb-health"
else
  fail "no job line that runs check-orders"
fi

if [[ -n $nightly ]]; then
  read -r m h dom mon dow user _ <<<"$nightly"
  [[ $m =~ ^[0-9]+$ && $h =~ ^[0-9]+$ && "$dom $mon $dow" == "* * *" ]] \
    && pass "nightly job runs once a day at $(printf '%02d:%02d' "$((10#$h))" "$((10#$m))")" \
    || fail "nightly job schedule is '$m $h $dom $mon $dow', expected one fixed time every day (for example 30 2 * * *)"
  [[ $user == brewbase ]] && pass "nightly job runs as brewbase" || fail "nightly job user field is '$user', expected brewbase"
  [[ $nightly =~ (logger|systemd-cat).*-t[[:space:]]*bb-nightly ]] && pass "nightly job logs with the tag bb-nightly" \
    || fail "nightly job does not send output to the journal with the tag bb-nightly"
else
  fail "no job line that runs bb-nightly-summary or bb-logs"
fi

if grep -Ev '^[[:space:]]*#' "$f" | grep -Eq '(^|[^\\])%'; then
  fail "an unescaped % in a job line (cron turns it into a newline)"
else
  pass "no unescaped % in job lines"
fi

# Evidence in the journal (last 24 hours).
nh=$(journalctl -t bb-health --since "-24h" -o cat 2>/dev/null | grep -Ec '^(OK|DEGRADED|DOWN):' || true)
nn=$(journalctl -t bb-nightly --since "-24h" -o cat 2>/dev/null | grep -c . || true)
((nh >= 1)) && pass "$nh bb-health record(s) with a check-orders result" || fail "no bb-health records in the journal"
((nn >= 1)) && pass "$nn bb-nightly record(s)" || fail "no bb-nightly records in the journal"
((nh + nn >= 3)) && pass "at least three tagged journal records ($((nh + nn)))" \
  || fail "only $((nh + nn)) tagged journal records, need at least 3"

exit $((fails > 0))

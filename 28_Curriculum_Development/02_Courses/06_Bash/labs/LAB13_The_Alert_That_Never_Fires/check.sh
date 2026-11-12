#!/usr/bin/env bash
# C06-LAB13 check: starts ~/c06-lab13/monitor.sh on a fresh log, writes normal traffic and error bursts
# into it while it runs, and counts the alerts. Prints PASS/FAIL lines; exits non-zero on any failure.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C
work="$HOME/c06-lab13"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -f $work/monitor.sh ]] || { fail "$work/monitor.sh missing (run setup.sh first)"; exit 1; }
cd "$work"
tmp=$(mktemp -d)
mon_pid=""
stop_monitor() { if [[ -n $mon_pid ]]; then kill -TERM -- "-$mon_pid" 2>/dev/null || true; wait "$mon_pid" 2>/dev/null || true; mon_pid=""; fi; }
trap 'stop_monitor; rm -rf "$tmp"' EXIT
set -m          # background jobs get their own process group, so the whole pipeline can be stopped

# minute MINUTE TOTAL ERRORS [crlf] - print TOTAL request lines for one minute, ERRORS of them 5xx
minute() {
  local m=$1 total=$2 errors=$3 eol=$'\n' i status
  [[ ${4:-} == crlf ]] && eol=$'\r\n'
  for ((i = 0; i < total; i++)); do
    status=200
    (( i % (total / (errors > 0 ? errors : 1)) == 0 && i / (total / (errors > 0 ? errors : 1)) < errors )) && status=503
    printf '%s:%02dZ\tedge-%d\tGET /api/orders HTTP/1.1\t%d\t%s%s' "$m" $((i % 60)) $((i % 3 + 1)) $((20 + i)) "$status" "$eol"
  done
}

# run_case NAME EXPECTED_ALERTS FILE_WITH_TRAFFIC  - feed traffic to a running monitor, count alerts
run_case() {
  local name=$1 want=$2 traffic=$3 log="$tmp/$1.log" alerts="$tmp/$1.alerts" got
  : > "$log"; : > "$alerts"
  BB_ALERT_FILE="$alerts" bash monitor.sh "$log" > /dev/null 2> "$tmp/$name.err" &
  mon_pid=$!
  sleep 2
  if ! kill -0 "$mon_pid" 2> /dev/null; then
    fail "$name: monitor.sh exited at startup (stderr: $(head -c 200 "$tmp/$name.err" | tr '\n' ' '))"
    mon_pid=""
    return
  fi
  # write in small pieces, like a real log, so buffering problems show up
  rm -f "$tmp"/chunk.*
  split -l 40 "$traffic" "$tmp/chunk."
  for c in "$tmp"/chunk.*; do cat "$c" >> "$log"; sleep 0.2; done
  sleep 3
  stop_monitor
  got=$(grep -c . "$alerts" || true)
  if [[ $got == "$want" ]]; then pass "$name: $got alert(s), as expected"
  else fail "$name: expected $want alert(s), got $got $( [[ -s $alerts ]] && head -n 3 "$alerts" | tr '\n' ' ')"; fi
  cp "$alerts" "$tmp/$name.kept"
}

# Traffic: normal minutes (2% errors), a burst (20%), a burst from a Windows host (CRLF), a borderline
# minute at exactly 5% (must not alert), and one line of the next minute so the last minute is evaluated.
{
  minute 2026-11-10T13:00 100 2
  minute 2026-11-10T13:01 100 20
  minute 2026-11-10T13:02 100 2
  minute 2026-11-10T13:03 100 20 crlf
  minute 2026-11-10T13:04 100 5
  minute 2026-11-10T13:05 1 0
} > "$tmp/bursts.txt"
{
  minute 2026-11-10T14:00 120 3
  minute 2026-11-10T14:01 120 2
  minute 2026-11-10T14:02 1 0
} > "$tmp/normal.txt"

run_case bursts 2 "$tmp/bursts.txt"
if [[ -f $tmp/bursts.kept ]]; then
  if grep -q '13:01' "$tmp/bursts.kept" && grep -q '13:03' "$tmp/bursts.kept"; then
    pass "bursts: alerts name minutes 13:01 and 13:03 (the CRLF burst included)"
  else
    fail "bursts: alerts should name 13:01 and 13:03"
  fi
fi
run_case normal 0 "$tmp/normal.txt"

# Static checks
if grep -v '^[[:space:]]*#' monitor.sh | grep -q '\\d'; then fail "monitor.sh still uses \\d (PCRE) in a POSIX regex"
else pass "no PCRE-only \\d left in monitor.sh"; fi
if grep -q 'logger -p user.err -t bb-monitor' monitor.sh; then pass "real alerts still go to syslog at priority user.err"
else fail "monitor.sh must still send alerts with: logger -p user.err -t bb-monitor"; fi

# Regression sample
if [[ -f samples/regression.log ]]; then
  if grep -qU $'\r' samples/regression.log && grep -q $'\t' samples/regression.log; then
    pass "samples/regression.log contains tab-separated CRLF lines"
  else
    fail "samples/regression.log should contain the tab-separated CRLF lines that used to be missed"
  fi
  run_case regression 1 samples/regression.log
else
  fail "samples/regression.log is missing"
fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))

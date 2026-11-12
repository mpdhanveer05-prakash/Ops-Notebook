#!/usr/bin/env bash
# C02-LAB22 check: is sysstat collecting, were all four workloads recorded, are the answers right and is there a
# report with numbers?   bash check.sh   |   bash check.sh --cleaned
# Answer format in ~/lab22/answers.txt, one line per workload:  W1=cpu  (or memory, disk, or two joined by +)
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
work="$HOME/lab22"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $work ]] && fail "$work still exists" || pass "$work is gone"
  [[ -e /var/tmp/lab22.swap ]] && fail "/var/tmp/lab22.swap still exists" || pass "no lab swap file"
  exit $((fails > 0))
fi

# 1 background collection
if systemctl is-active --quiet sysstat-collect.timer && systemctl is-enabled --quiet sysstat-collect.timer; then
  pass "sysstat: sysstat-collect.timer is enabled and active"
else
  fail "sysstat: background collection is not enabled (sysstat-collect.timer)"
fi
if find /var/log/sysstat /var/log/sa -maxdepth 1 -name 'sa[0-9]*' -newermt "$(date +%F)" 2>/dev/null | grep -q .; then
  pass "sysstat: today's daily data file exists"
else
  fail "sysstat: no daily data file for today in /var/log/sysstat or /var/log/sa"
fi

# 2 recordings
for w in W1 W2 W3 W4; do
  if [[ -s $work/$w.sa ]] && LC_ALL=C sar -u -f "$work/$w.sa" 2>/dev/null | grep -q '^Average:'; then
    pass "recording: $w.sa readable by sar"
  else
    fail "recording: $work/$w.sa missing or unreadable (run: bash files/workload.sh $w)"
  fi
done

# 3 answers (order of a combined answer does not matter)
declare -A key=([W1]=disk [W2]=cpu [W3]=memory [W4]=cpu+disk)
norm() { tr 'A-Z,/ ' 'a-z+++' <<<"$1" | tr '+' '\n' | sed '/^$/d' | sort | paste -sd+; }
for w in W1 W2 W3 W4; do
  got=$(sed -n "s/^[[:space:]]*${w}[[:space:]]*=[[:space:]]*//p" "$work/answers.txt" 2>/dev/null | head -n 1)
  if [[ -n $got && $(norm "$got") == "$(norm "${key[$w]}")" ]]; then
    pass "answer: $w = $got"
  else
    fail "answer: $w = '${got:-missing}' is not right (look again at the recording: sar -u, -q, -W, -d -p)"
  fi
done

# 4 report with numbers for each workload
r="$work/report.md"
if [[ -s $r ]]; then
  for w in W1 W2 W3 W4; do
    grep -E "$w" "$r" | grep -Eq '[0-9]+\.[0-9]+' && pass "report: $w has supporting numbers" || fail "report: no line with numbers for $w in $r"
  done
else
  fail "report: $r missing"
fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))

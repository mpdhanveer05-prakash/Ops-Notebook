#!/usr/bin/env bash
# C05-LAB03 check: runs check_host.py with faked values for six cases.
# Usage: bash check.sh            check ~/c05-lab03/check_host.py
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
work="$HOME/c05-lab03"
PY="${PYTHON:-python3}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
script="$work/check_host.py"
[[ -f $script ]] || { fail "$script does not exist"; exit 1; }

# case: FAKE_DISK | FAKE_LOAD | expected exit | expected first word | text that must appear
cases=$(cat <<'TXT'
all ok|/=45,/var=60|0.70|0|OK|
disk warning|/=45,/var=85|0.70|1|WARNING|/var
disk critical|/=95,/var=60|0.70|2|CRITICAL|disk /
load warning|/=45,/var=60|5.50|1|WARNING|load
load critical|/=45,/var=60|9.00|2|CRITICAL|load
warning and critical|/=82,/var=91|1.00|2|CRITICAL|/var
TXT
)
while IFS='|' read -r name disk load want_rc want_word want_text; do
  rc=0
  out=$(env DISK_WARN=80 DISK_CRIT=90 LOAD_WARN=4 LOAD_CRIT=8 FAKE_DISK="$disk" FAKE_LOAD="$load" "$PY" "$script" 2>&1) || rc=$?
  out=${out//$'\r'/}
  word=${out%% *}
  if (( rc == want_rc )) && [[ $word == "$want_word" && $out == *"$want_text"* ]] && [[ $(wc -l <<< "$out") -eq 1 ]]; then
    pass "$name: exit $rc, '$out'"
  else
    fail "$name: expected exit $want_rc, '$want_word ...' mentioning '$want_text'; got exit $rc, '$out'"
  fi
done <<< "$cases"

# Without fakes the script must read real values and exit 0, 1 or 2.
rc=0; out=$("$PY" "$script" / 2>&1) || rc=$?
if (( rc <= 2 )) && [[ $out =~ ^(OK|WARNING|CRITICAL)\ -\  ]]; then pass "real values: exit $rc, '${out//$'\r'/}'"
else fail "real values: exit $rc, '$out'"; fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))

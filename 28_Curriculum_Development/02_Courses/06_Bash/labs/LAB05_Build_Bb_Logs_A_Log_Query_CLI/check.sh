#!/usr/bin/env bash
# C06-LAB05 check: run 15 invocations of ~/c06-lab05/bb-logs (or LAB05_DIR=folder containing bb-logs and lib/)
# against freshly generated logs; expected line counts are computed independently with awk.
#   bash check.sh            the harness
#   bash check.sh --cleaned  confirm cleanup.sh removed ~/c06-lab05
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work=${LAB05_DIR:-$HOME/c06-lab05}
tool="$work/bb-logs"
fails=0 n=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $HOME/c06-lab05 ]] && fail "$HOME/c06-lab05 still exists" || pass "$HOME/c06-lab05 removed"
  exit $((fails > 0))
fi
[[ -f $tool && -f $work/lib/common.sh ]] || { echo "FAIL $tool or $work/lib/common.sh missing (run setup.sh)"; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bash "$here/files/gen-logs.sh" "$tmp/logs"
D=$tmp/logs
all() { for f in "$D"/*; do if [[ $f == *.gz ]]; then gzip -dc "$f"; else cat "$f"; echo; fi; done; }
# expect LEVEL SERVICE SINCE: number of matching lines, computed with awk
expect() { all | awk -v l="$1" -v s="$2" -v d="$3" 'NF && (l=="" || $2==l) && (s=="" || $3==s) && (d=="" || substr($1,1,10)>=d) {c++} END {print c+0}'; }

# inv WANT_STATUS DESCRIPTION ARGS... : run bb-logs, keep stdout/stderr, check the exit status
inv() {
  local want=$1 desc=$2 rc
  shift 2
  n=$((n + 1))
  (cd "$tmp" && bash "$tool" "$@") >"$tmp/out" 2>"$tmp/err" && rc=0 || rc=$?
  if [[ $rc -eq $want ]]; then pass "$n $desc: exit $rc"; return 0; fi
  fail "$n $desc: exit $rc, expected $want (stderr: $(head -n 1 "$tmp/err"))"
  return 1
}
lines() { grep -c . "$tmp/out" || true; }

inv 0 "-V" -V && { grep -Eq '^bb-logs [0-9]+\.[0-9]+' "$tmp/out" && pass "$n prints 'bb-logs VERSION'" || fail "$n -V output: $(head -n 1 "$tmp/out")"; }
inv 0 "-h" -h && { grep -qi usage "$tmp/out" "$tmp/err" && pass "$n shows usage" || fail "$n -h shows no usage text"; }
inv 0 "--help" --help || true
inv 2 "no arguments" && { [[ -s $tmp/err && ! -s $tmp/out ]] && pass "$n message on stderr only" || fail "$n usage error must go to stderr"; }
inv 2 "unknown option" --bogus "$D" && { grep -q -- --bogus "$tmp/err" && pass "$n names the bad option" || fail "$n stderr does not name --bogus"; }
inv 2 "invalid level" -l FATAL "$D" || true
inv 2 "invalid date" --since 2026-13 "$D" || true
inv 2 "invalid format" --format xml "$D" || true
inv 3 "missing directory" "$tmp/nope" && { [[ -s $tmp/err ]] && pass "$n explains on stderr" || fail "$n no stderr message"; }
inv 0 "-l ERROR" -l ERROR "$D" && { want=$(expect ERROR "" ""); [[ $(lines) -eq $want ]] && pass "$n $want lines" || fail "$n $(lines) lines, expected $want"; }
inv 0 "--level=error --service orders" --level=error --service orders "$D" && {
  want=$(expect ERROR orders ""); [[ $(lines) -eq $want ]] && pass "$n $want lines (level is case-insensitive)" || fail "$n $(lines) lines, expected $want"; }
inv 0 "--since 2026-11-07 -l WARN" --since 2026-11-07 -l WARN "$D" && {
  want=$(expect WARN "" 2026-11-07); [[ $(lines) -eq $want ]] && pass "$n $want lines" || fail "$n $(lines) lines, expected $want"; }
inv 0 "-f csv -l ERROR" -f csv -l ERROR "$D" && {
  want=$(( $(expect ERROR "" "") + 1 ))
  [[ $(head -n 1 "$tmp/out") == timestamp,level,service,message && $(lines) -eq $want ]] \
    && pass "$n CSV header plus $((want - 1)) rows" || fail "$n CSV: expected header 'timestamp,level,service,message' and $want lines"
  grep -v '^timestamp' "$tmp/out" | grep -Evq '^[0-9T:Z-]+,ERROR,[a-z]+,".*"$' && fail "$n CSV rows not in the form ts,level,service,\"message\"" || pass "$n CSV rows well formed"; }
inv 1 "no matching lines" -n nosuchservice "$D" && { [[ ! -s $tmp/out ]] && pass "$n prints nothing" || fail "$n printed output for no matches"; }
inv 2 "option without value" -s || true

# The library
if (bash "$work/lib/common.sh" >/dev/null 2>&1); then fail "lib/common.sh runs when executed directly (add a BASH_SOURCE guard)"
else pass "lib/common.sh refuses to run directly"; fi
grep -Eq '^[[:space:]]*(source|\.)[[:space:]].*common\.sh' "$tool" && pass "bb-logs sources lib/common.sh" || fail "bb-logs does not source lib/common.sh"
if command -v shellcheck >/dev/null; then
  (cd "$work" && shellcheck -x bb-logs lib/common.sh >/dev/null 2>&1) && pass "shellcheck: no findings" || fail "shellcheck: findings; run: cd $work && shellcheck -x bb-logs lib/common.sh"
else fail "shellcheck: not installed"; fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))

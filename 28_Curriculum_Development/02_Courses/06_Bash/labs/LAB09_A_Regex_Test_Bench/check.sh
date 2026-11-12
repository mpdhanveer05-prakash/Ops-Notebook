#!/usr/bin/env bash
# C06-LAB09 check: prints PASS/FAIL lines and exits non-zero if anything fails.
# Usage: bash check.sh            check your work in ~/c06-lab09
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C
work="$HOME/c06-lab09"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -d $work ]] || { fail "$work does not exist (run setup.sh first)"; exit 1; }
cd "$work"

# Hidden samples: NAME|y|sample (should match) or NAME|n|sample (should not match).
hidden=$(cat <<'EOF'
timestamp|y|2026-02-28T09:05:07.010Z
timestamp|n|2026-11-10T08:00:00.121+01:00
timestamp|n|2026-11-10T08:60:00.121Z
ipv4|y|192.0.2.1
ipv4|y|100.64.0.9
ipv4|n|192.0.2.
ipv4|n|192.0.2.300
ipv4|n|192.0.2.1/24
request|y|HEAD /healthz
request|n|POST
request|n|GET /api/menu extra
status|y|418
status|n|1000
status|n|0
latency|y|120ms
latency|n|120 ms
latency|n|ms120
order|y|BB-000000
order|n|BB-0000001
order|n|BB-12345
level|y|WARN
level|n|Warn
level|n|ERRORS
email|y|first.last@sub.example.org
email|n|first last@example.org
email|n|first@example
EOF
)

declare -A re=()
if [[ -f patterns.conf ]]; then
  while IFS= read -r entry || [[ -n $entry ]]; do
    [[ $entry =~ ^[[:space:]]*(#|$) ]] && continue
    re[${entry%%=*}]=${entry#*=}
  done < patterns.conf
else
  fail "patterns.conf is missing"
fi

matches() {   # matches REGEX STRING -> 0 match, 1 no match, 2 invalid regex
  local r=$1 s=$2
  [[ $s =~ $r ]]
}

for name in timestamp ipv4 request status latency order level email; do
  r=${re[$name]:-}
  if [[ -z $r ]]; then fail "$name: no pattern in patterns.conf"; continue; fi
  if [[ $r != ^* || $r != *$ ]]; then fail "$name: pattern should be anchored with ^ and \$"; fi
  wrong=()
  while IFS= read -r s; do matches "$r" "$s" || wrong+=("missed '$s'"); done < "samples/$name.match"
  while IFS= read -r s; do ! matches "$r" "$s" || wrong+=("wrongly matched '$s'"); done < "samples/$name.nomatch"
  while IFS='|' read -r n kind s; do
    [[ $n == "$name" ]] || continue
    if [[ $kind == y ]]; then
      matches "$r" "$s" || wrong+=("missed a hidden sample")
    else
      ! matches "$r" "$s" || wrong+=("matched a hidden near miss")
    fi
  done <<< "$hidden"
  if (( ${#wrong[@]} == 0 )); then pass "$name: all provided and hidden samples classified correctly"
  else fail "$name: ${wrong[*]}"; fi
done

# The bench itself
if [[ -s bench.sh ]] && grep -qv '^[[:space:]]*\(#.*\)\{0,1\}$' bench.sh; then
  if bash bench.sh > /dev/null 2>&1; then pass "bench.sh exits 0 with your patterns"
  else fail "bench.sh exits non-zero with your patterns (run: bash bench.sh)"; fi
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  cp -r samples "$tmp/"
  sed 's/^status=.*/status=[0-9]{3}/' patterns.conf > "$tmp/patterns.conf"
  rc=0; bash bench.sh "$tmp/patterns.conf" > "$tmp/out" 2>&1 || rc=$?
  if (( rc == 1 )); then pass "bench.sh exits 1 when a pattern is wrong (status=[0-9]{3})"
  else fail "bench.sh should exit 1 for a wrong patterns file given as its argument, got $rc"; fi
  if command -v shellcheck > /dev/null; then
    if shellcheck bench.sh > /dev/null; then pass "ShellCheck reports nothing for bench.sh"
    else fail "ShellCheck has findings for bench.sh (run: shellcheck bench.sh)"; fi
  else
    fail "shellcheck is not installed (run setup.sh)"
  fi
else
  fail "bench.sh is still empty"
fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))

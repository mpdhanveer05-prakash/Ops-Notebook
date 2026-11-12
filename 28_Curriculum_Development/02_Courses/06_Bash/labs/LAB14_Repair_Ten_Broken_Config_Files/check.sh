#!/usr/bin/env bash
# C06-LAB14 check: every file in ~/c06-lab14/configs must pass its syntax tool (jq for JSON, yamllint
# for YAML) and load with the values its author intended. Prints PASS/FAIL lines.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C.UTF-8
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab14"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -d $work/configs ]] || { fail "$work/configs does not exist (run setup.sh first)"; exit 1; }
cd "$work/configs"

lint=$(mktemp)
trap 'rm -f "$lint"' EXIT
lintconf='{extends: relaxed, rules: {line-length: disable}}'
for f in *.json; do
  if jq empty "$f" > /dev/null 2>&1; then pass "$f: jq parses it"
  else fail "$f: jq cannot parse it: $(jq empty "$f" 2>&1 | head -n 1)"; fi
done
for f in *.yaml *.yml; do
  if grep -q $'\t' "$f"; then fail "$f: contains a TAB character"; fi
  if yamllint -f parsable -d "$lintconf" "$f" > "$lint" 2>&1; then
    pass "$f: yamllint reports no errors"
  else
    fail "$f: yamllint: $(grep -m1 'error' "$lint" || head -n 1 "$lint")"
  fi
  rm -f "$lint"
done

rc=0
python3 "$here/files/intended.py" . || rc=$?
fails=$((fails + rc))

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))

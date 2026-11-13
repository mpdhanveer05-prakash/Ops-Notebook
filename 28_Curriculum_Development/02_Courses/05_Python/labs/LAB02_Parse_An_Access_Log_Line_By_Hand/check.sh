#!/usr/bin/env bash
# C05-LAB02 check: prints PASS/FAIL lines and exits non-zero if anything fails.
# Usage: bash check.sh            check ~/c05-lab02/parse_line.py
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
work="$HOME/c05-lab02"
PY="${PYTHON:-python3}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
script="$work/parse_line.py"
[[ -f $script ]] || { fail "$script does not exist"; exit 1; }

expected=$(cat <<'TXT'
203.0.113.7     GET    /api/menu                  200   1,843  curl/8.5.0
198.51.100.23   POST   /api/orders                201     512  BrewbaseMobile/3.2 (
203.0.113.150   GET    /static/app.js             304       0  Mozilla/5.0 (Windows
198.51.100.4    GET    /api/inventory?store=7     502  24,871  Mozilla/5.0 (Linux;
203.0.113.99    DELETE /api/orders/BB-004211      404       0  Go-http-client/1.1
TXT
)
rc=0
out=$(cd "$work" && "$PY" parse_line.py lines.txt 2>&1) || rc=$?
out=$(tr -d '\r' <<< "$out" | sed 's/[[:space:]]*$//')   # ignore trailing spaces (and CR on Windows)
if (( rc == 0 )); then pass "parse_line.py lines.txt exits 0"; else fail "parse_line.py exited $rc: $out"; fi
mapfile -t want <<< "$expected"
mapfile -t got <<< "$out"
for i in "${!want[@]}"; do
  if [[ ${got[i]:-} == "${want[i]}" ]]; then pass "line $((i + 1)) formatted exactly"
  else fail "line $((i + 1)): expected '${want[i]}' got '${got[i]:-}'"; fi
done
if (( ${#got[@]} == ${#want[@]} )); then pass "five output lines"; else fail "expected 5 output lines, got ${#got[@]}"; fi
if grep -Eq '^[[:space:]]*(import|from)[[:space:]]+re\b' "$script"; then fail "parse_line.py imports re: this lab is string methods only"
else pass "no regular expressions used"; fi

# A hidden line: the same format, different values.
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
echo '192.0.2.10 - - [10/Nov/2026:09:00:00 +0000] "PUT /api/menu/7 HTTP/2.0" 500 1234567 "-" "Mozilla/5.0 (X11; Linux x86_64) Firefox/133.0" 0.300' > "$tmp"
hidden=$("$PY" "$script" "$tmp" 2>&1 | tr -d '\r' | sed 's/[[:space:]]*$//' || true)
if [[ $hidden == '192.0.2.10      PUT    /api/menu/7                500 1,234,567  Mozilla/5.0 (X11; Li' ]]; then pass "a hidden line is parsed correctly"
else fail "hidden line: got '$hidden'"; fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))

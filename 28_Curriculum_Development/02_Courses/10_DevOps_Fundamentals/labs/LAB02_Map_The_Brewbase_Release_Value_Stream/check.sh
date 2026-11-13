#!/usr/bin/env bash
# C10-LAB02 check: compares results.csv with figures recomputed from steps.csv (5 percent tolerance).
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab02}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
if [ ! -f "$LAB_DIR/results.csv" ] || [ ! -f "$LAB_DIR/steps.csv" ]; then fail "run setup.sh first"; exit 1; fi
EXP="$("$PY" "$HERE/files/expected.py" "$LAB_DIR/steps.csv" | tr -d '\r')"
R="$(tr -d '\r' < "$LAB_DIR/results.csv")"
while IFS='=' read -r key want; do
  [ -n "$key" ] || continue
  got="$(printf '%s\n' "$R" | awk -F, -v k="$key" '$1==k {print $2}' | tr -d ' ')"
  if [ "$key" = "constraint_step" ]; then
    if printf '%s' "$got" | grep -Eqi 'change|advisory|cab|approval|^8$|step8'; then pass "constraint named ($got)"; else fail "constraint_step should name the step with the longest queue in front of it (got '$got')"; fi
    continue
  fi
  if [ -z "$got" ]; then fail "$key is empty"; continue; fi
  ok=$("$PY" -c "
try:
    g = float('$got'); w = float('$want'); print(1 if abs(g - w) <= 0.05 * abs(w) else 0)
except ValueError:
    print(0)")
  if [ "$ok" = "1" ]; then pass "$key = $got (within 5% of the log)"; else fail "$key = '$got' is not within 5% of the value computed from steps.csv"; fi
done <<< "$EXP"
WORDS=$(wc -w < "$LAB_DIR/map.md" 2>/dev/null || echo 0)
if [ "$WORDS" -ge 150 ]; then pass "map.md has $WORDS words"; else fail "map.md needs at least 150 words (has $WORDS): the map, the constraint justification and the predictions"; fi
if grep -qi "constraint" "$LAB_DIR/map.md"; then pass "map.md discusses the constraint"; else fail "map.md must discuss the constraint"; fi
if grep -Eq '[0-9]+ ?(h|hours)' "$LAB_DIR/map.md"; then pass "map.md justifies with numbers"; else fail "map.md must justify the constraint with data (hours)"; fi
if [ "$FAILS" -eq 0 ]; then echo "All checks passed"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi

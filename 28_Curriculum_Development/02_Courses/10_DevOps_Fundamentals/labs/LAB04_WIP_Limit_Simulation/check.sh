#!/usr/bin/env bash
# C10-LAB04 check: recomputes every row of results.csv with the simulator and checks the explanation.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab04}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
if [ ! -f "$LAB_DIR/results.csv" ] || [ ! -f "$LAB_DIR/sim.py" ]; then fail "run setup.sh first"; exit 1; fi
R="$(tr -d '\r' < "$LAB_DIR/results.csv" | tail -n +2 | grep -v '^[[:space:]]*$' || true)"
N=$(printf '%s\n' "$R" | grep -c . || true)
if [ "$N" -ge 6 ]; then pass "$N runs recorded"; else fail "at least 6 runs are needed (found $N)"; fi
DISTINCT=$(printf '%s\n' "$R" | cut -d, -f1,2 | sort -u | grep -c . || true)
if [ "$DISTINCT" -eq "$N" ] && [ "$N" -gt 0 ]; then pass "every run uses a different WIP/batch combination"; else fail "runs must differ in WIP limit or batch size"; fi
WIPS=$(printf '%s\n' "$R" | awk -F, '$2==1 {print $1}' | sort -u | grep -c . || true)
if [ "$WIPS" -ge 3 ]; then pass "$WIPS different WIP limits tried with batch size 1"; else fail "try at least 3 different WIP limits with batch size 1 (found $WIPS)"; fi
BATCHES=$(printf '%s\n' "$R" | cut -d, -f2 | sort -u | grep -c . || true)
if [ "$BATCHES" -ge 2 ]; then pass "$BATCHES different batch sizes tried"; else fail "try at least 2 different batch sizes"; fi
BAD=0
while IFS=, read -r wip batch thr lead; do
  [ -n "$wip" ] || continue
  want="$("$PY" "$LAB_DIR/sim.py" --wip "$wip" --batch "$batch" --csv 2>/dev/null | tr -d '\r')"
  if [ -z "$want" ]; then fail "row $wip,$batch is not a valid run (need 1 <= batch <= wip)"; BAD=1; continue; fi
  ok=$("$PY" -c "
try:
    w = '$want'.split(','); t = float('$thr'); l = float('$lead')
    print(1 if abs(t - float(w[2])) <= 0.02 * float(w[2]) + 0.001 and abs(l - float(w[3])) <= 0.02 * float(w[3]) + 0.01 else 0)
except ValueError:
    print(0)")
  if [ "$ok" != "1" ]; then fail "row $wip,$batch,$thr,$lead does not match the simulator (expected $want)"; BAD=1; fi
done <<< "$R"
[ "$BAD" -eq 0 ] && [ "$N" -gt 0 ] && pass "all rows match the simulator within 2%"
E="$LAB_DIR/explanation.md"
WORDS=$(wc -w < "$E" 2>/dev/null || echo 0)
if [ "$WORDS" -ge 120 ]; then pass "explanation has $WORDS words"; else fail "explanation needs at least 120 words (has $WORDS)"; fi
if grep -qi "little" "$E"; then pass "explanation uses Little's law"; else fail "explanation must use Little's law"; fi
if grep -qi "bottleneck\|constraint" "$E"; then pass "explanation names the bottleneck"; else fail "explanation must say which stage limits throughput (the bottleneck)"; fi
# Trend: if lead time rose with the WIP limit in the learner's own data (batch size 1), the text must say so.
RISES=$(printf '%s\n' "$R" | awk -F, '$2==1 {print $1","$4}' | sort -t, -k1,1n | awk -F, 'NR==1 {first=$2} {last=$2} END {print (last > first) ? 1 : 0}')
if [ "$RISES" = "1" ]; then
  if grep -Eqi "longer|higher|increase|rises?|grow|grew|more" "$E"; then pass "explanation describes the rising lead time"; else fail "your lead times rise with WIP; the explanation must say so (longer, higher, increase, rise)"; fi
fi
if [ "$FAILS" -eq 0 ]; then echo "All checks passed"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi

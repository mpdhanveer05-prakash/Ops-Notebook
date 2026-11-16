#!/usr/bin/env bash
# C12-LAB17 check: validates results.csv against the real images, the reduction target and the report.
#   bash check.sh            validate
#   bash check.sh --cleaned  verify cleanup
set -uo pipefail

ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab17}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  [ ! -d "$WORK" ] && pass "working folder removed" || fail "working folder $WORK still exists"
  [ -z "$("$ENGINE" image ls -q 'c12lab17/orders-api' 2>/dev/null)" ] && pass "lab images removed" || fail "lab images still exist"
  exit $((FAILS > 0))
fi

[ -f "$WORK/results.csv" ] || { echo "FAIL $WORK/results.csv missing: run setup.sh first"; exit 1; }

rows="$(tail -n +2 "$WORK/results.csv" | grep -c . || true)"
[ "$rows" -ge 4 ] && pass "results.csv has a baseline and at least three variants ($rows rows)" || fail "results.csv has a baseline and at least three variants ($rows rows)"

within_one_percent() {   # recorded actual
  python3 -c "import sys; r, a = int(sys.argv[1]), int(sys.argv[2]); sys.exit(0 if a > 0 and abs(r - a) <= 0.01 * a else 1)" "$1" "$2"
}

base_size=0
declare -A sizes=()
while IFS=, read -r name base size layers crit high pull start health; do
  [ "$name" = "variant" ] && continue
  [ -z "$name" ] && continue
  actual="$("$ENGINE" image inspect -f '{{.Size}}' "c12lab17/orders-api:$name" 2>/dev/null || echo 0)"
  if within_one_percent "$size" "$actual"; then pass "$name: recorded size matches the image"; else fail "$name: recorded size ($size) matches the image ($actual)"; fi
  [ "$health" = "ok" ] && pass "$name: health check passed" || fail "$name: health check passed"
  sizes[$name]="$size"
  [ "$name" = "baseline" ] && base_size="$size"
done < "$WORK/results.csv"

[ "$base_size" -gt 0 ] && pass "baseline row present" || fail "baseline row present"

best=0
for n in "${!sizes[@]}"; do
  [ "$n" = "baseline" ] && continue
  red="$(python3 -c "import sys; b, s = int(sys.argv[1]), int(sys.argv[2]); print(int(100 * (1 - s / b)) if b > 0 else 0)" "$base_size" "${sizes[$n]}")"
  [ "$red" -gt "$best" ] && best="$red"
done
[ "$best" -ge 50 ] && pass "best size reduction is $best percent (target 50 or more)" || fail "best size reduction is $best percent (target 50 or more)"

if [ -f "$WORK/REPORT.md" ] && [ "$(wc -w < "$WORK/REPORT.md")" -ge 80 ]; then pass "REPORT.md written (80 words or more)"; else fail "REPORT.md written (80 words or more)"; fi

echo "----"
[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))

#!/usr/bin/env bash
# C05-LAB04 check: compares answers.py output with expected.txt, then with a hidden extended inventory.
# Usage: bash check.sh            check ~/c05-lab04/answers.py
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab04"
PY="${PYTHON:-python3}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -f $work/answers.py ]] || { fail "$work/answers.py does not exist"; exit 1; }

compare() {   # compare LABEL DIR EXPECTED_TEXT
  local label=$1 dir=$2 want=$3 got q
  got=$(cd "$dir" && "$PY" answers.py 2>&1 | tr -d '\r') || true
  for q in 1 2 3 4 5 6 7 8; do
    local w g
    w=$(grep "^Q$q " <<< "$want" || true)
    g=$(grep "^Q$q " <<< "$got" || true)
    if [[ -n $g && $g == "$w" ]]; then pass "$label Q$q"
    else fail "$label Q$q: expected '$w' got '${g:-<no Q$q line>}'"; fi
  done
}
compare "provided:" "$work" "$(cat "$here/files/expected.txt")"

# Hidden inventory: two extra hosts. Hard-coded answers fail here.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$work/answers.py" "$tmp/"
"$PY" - "$here/files/inventory.py" "$tmp/inventory.py" <<'PYEOF'
import sys
src = open(sys.argv[1], encoding="utf-8").read()
extra = ("    {'name': 'cache-stag-01', 'role': 'cache', 'env': 'staging', 'os': 'centos-7', 'tags': ['pci'], 'patched': '2026-04-01'},\n"
         "    {'name': 'db-prod-03', 'role': 'db', 'env': 'prod', 'os': 'centos-7', 'tags': ['pci'], 'patched': '2026-03-15'},\n")
open(sys.argv[2], "w", encoding="utf-8").write(src.replace("]\n\n# Host", extra + "]\n\n# Host", 1))
PYEOF
hidden=$(cat <<'TXT'
Q1 dev=14 prod=22 staging=6
Q2 cache-prod-01,db-prod-03,menu-prod-02,orders-prod-04,orders-prod-05,worker-prod-02
Q3 monitoring
Q4 rocky-9:11,ubuntu-22.04:11,ubuntu-24.04:9
Q5 cache-dev-01,cache-stag-01,db-dev-02
Q6 cache=2 db=3 menu-api=2 monitoring=2 orders-api=6 web=5 worker=2
Q7 unmonitored=cache-stag-01,db-prod-03,menu-prod-01,orders-prod-02,orders-prod-06 unknown=db-stag-02,web-prod-09
Q8 cache:cache-prod-01(2026-06-11) db:db-prod-03(2026-03-15) menu-api:menu-prod-01(2026-05-09) monitoring:monitoring-prod-02(2026-06-24) orders-api:orders-prod-01(2026-07-03) web:web-prod-01(2026-06-28) worker:worker-prod-02(2026-06-24)
TXT
)
compare "hidden:" "$tmp" "$hidden"

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))

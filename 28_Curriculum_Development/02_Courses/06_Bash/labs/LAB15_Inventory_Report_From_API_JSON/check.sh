#!/usr/bin/env bash
# C06-LAB15 check: runs ~/c06-lab15/inventory-report.sh against a stub API on port 8066, compares its
# five outputs with answers computed in Python, then serves an inventory with a missing field and
# expects a clean failure. Prints PASS/FAIL lines; exits non-zero on any failure.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab15"
port=8066
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -x $work/inventory-report.sh || -f $work/inventory-report.sh ]] || { fail "$work/inventory-report.sh is missing"; exit 1; }
cd "$work"
tmp=$(mktemp -d)
trap 'bash "$here/files/serve-api.sh" stop "$port" > /dev/null; rm -rf "$tmp"' EXIT

# ---- normal data ----
mkdir -p "$tmp/expected" "$tmp/out" "$tmp/api"
cp "$here"/files/api/*.json "$tmp/api/"
python3 "$here/files/expected.py" "$tmp/api" samples "$tmp/expected" CUP-08 16
bash "$here/files/serve-api.sh" start "$tmp/api" "$port" > /dev/null
rc=0
BB_SKU=CUP-08 BB_LEVEL=16 bash inventory-report.sh "http://127.0.0.1:$port" "$tmp/out" > /dev/null 2> "$tmp/err" || rc=$?
if (( rc == 0 )); then pass "inventory-report.sh exits 0 on good data"
else fail "inventory-report.sh exited $rc on good data: $(head -n 2 "$tmp/err" | tr '\n' ' ')"; fi

for f in low-stock.tsv orders-by-status.csv unowned-instances.txt pods-not-running.txt; do
  if [[ -f $tmp/out/$f ]] && cmp -s "$tmp/out/$f" "$tmp/expected/$f"; then pass "$f matches"
  else fail "$f missing or different (expected first line: $(head -n 1 "$tmp/expected/$f"))"; fi
done
if [[ -f $tmp/out/inventory-updated.json ]] && python3 - "$tmp/out/inventory-updated.json" "$tmp/expected/inventory-updated.json" <<'PY'
import json, sys
sys.exit(json.load(open(sys.argv[1])) != json.load(open(sys.argv[2])))
PY
then pass "inventory-updated.json has CUP-08's reorder_level set to the number 16 and nothing else changed"
else fail "inventory-updated.json missing or different from the expected document"; fi

if grep -v '^[[:space:]]*#' inventory-report.sh | grep -q -- '--arg'; then pass "values are passed to jq with --arg/--argjson"
else fail "pass BB_SKU and BB_LEVEL into jq with --arg / --argjson"; fi

# ---- broken data: one item without "stock" ----
bash "$here/files/serve-api.sh" stop "$port" > /dev/null
python3 - "$tmp/api/inventory.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); del d["items"][3]["stock"]
json.dump(d, open(sys.argv[1], "w"), indent=2)
PY
bash "$here/files/serve-api.sh" start "$tmp/api" "$port" > /dev/null
rm -rf "$tmp/out2"
rc=0
bash inventory-report.sh "http://127.0.0.1:$port" "$tmp/out2" > /dev/null 2> "$tmp/err2" || rc=$?
if (( rc != 0 )) && [[ -s $tmp/err2 ]]; then pass "fails cleanly (exit $rc, message on stderr) when an item has no stock field"
else fail "should exit non-zero with a message on stderr when an item has no stock field (exit was $rc)"; fi
if [[ ! -s $tmp/out2/low-stock.tsv ]]; then pass "no low-stock report was written from bad data"
else fail "a low-stock report was written although the data was bad"; fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))

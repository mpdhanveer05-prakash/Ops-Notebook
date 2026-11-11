#!/usr/bin/env bash
# C01-LAB13 check: prints PASS/FAIL lines and exits non-zero if anything fails.
# Usage: bash check.sh            check your work in ~/c01-lab13
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C   # compare bytes, not characters, so the checks behave the same everywhere

WORK="$HOME/c01-lab13"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $WORK ]]; then fail "$WORK still exists"; else pass "$WORK has been removed"; fi
  exit "$fails"
fi

if [[ ! -d $WORK ]]; then
  fail "$WORK does not exist (run setup.sh first)"
  exit 1
fi
cd "$WORK"

is_utf8() { iconv -f UTF-8 -t UTF-8 "$1" > /dev/null 2>&1; }
has_cr()  { grep -qU $'\r' "$1"; }   # -U stops Windows ports of grep hiding CRs; it changes nothing on Linux

# ---------- Part A: the same three items as CSV, JSON and YAML ----------
for f in excerpt.csv excerpt.json excerpt.yaml; do
  if [[ ! -f $f ]]; then fail "Part A: $f is missing"; continue; fi
  if is_utf8 "$f"; then pass "Part A: $f is valid UTF-8"; else fail "Part A: $f is not valid UTF-8"; fi
  if has_cr "$f"; then fail "Part A: $f contains CR characters (save it with LF line endings)"; fi
  for name in "Espresso" "Café au lait" "Crème brûlée latte"; do
    grep -qF "$name" "$f" || fail "Part A: $f does not contain the item name '$name' spelled exactly"
  done
done

if [[ -f excerpt.csv ]]; then
  if [[ $(head -n 1 excerpt.csv | tr -d '\r') == "id,name,price_cents" && $(wc -l < excerpt.csv) -eq 4 ]]; then
    pass "Part A: excerpt.csv has the header line and three data rows"
  else
    fail "Part A: excerpt.csv should be exactly 4 lines starting with the header id,name,price_cents"
  fi
fi

if [[ -f excerpt.json ]]; then
  if python3 - excerpt.json <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
ok = (isinstance(data, list) and len(data) == 3
      and all(isinstance(d, dict) and set(d) == {"id", "name", "price_cents"} for d in data)
      and [d["price_cents"] for d in data] == [240, 320, 420]
      and all(isinstance(d["id"], int) for d in data))
sys.exit(0 if ok else 1)
PY
  then pass "Part A: excerpt.json parses as a list of 3 objects with id, name and price_cents (numbers, not strings)"
  else fail "Part A: excerpt.json must parse as JSON: a list of 3 objects with keys id, name, price_cents and number values for id and price_cents"
  fi
fi

if [[ -f excerpt.yaml ]]; then
  if python3 -c "import yaml" 2> /dev/null; then
    if python3 - excerpt.yaml <<'PY'
import sys, yaml
data = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
ok = (isinstance(data, list) and len(data) == 3
      and [d.get("price_cents") for d in data] == [240, 320, 420]
      and [d.get("name") for d in data] == ["Espresso", "Café au lait", "Crème brûlée latte"])
sys.exit(0 if ok else 1)
PY
    then pass "Part A: excerpt.yaml parses as a list of 3 items with the right names and prices"
    else fail "Part A: excerpt.yaml must parse as a YAML list of 3 items (id, name, price_cents)"
    fi
  else
    # python3-yaml is not installed: fall back to a structural check.
    if [[ $(grep -c '^- ' excerpt.yaml) -eq 3 ]]; then pass "Part A: excerpt.yaml has three list items (PyYAML not installed, structure checked only)"
    else fail "Part A: excerpt.yaml should contain three list items, each starting with '- '"
    fi
  fi
fi

# ---------- Part B: menu.csv = the till export converted to UTF-8 with LF endings ----------
if [[ ! -f menu.csv ]]; then
  fail "Part B: menu.csv does not exist yet (convert menu_export.csv into menu.csv)"
else
  if is_utf8 menu.csv; then pass "Part B: menu.csv is valid UTF-8"; else fail "Part B: menu.csv is not valid UTF-8 (was it converted from WINDOWS-1252?)"; fi
  if has_cr menu.csv; then fail "Part B: menu.csv still contains CR characters (CRLF line endings)"; else pass "Part B: menu.csv has LF line endings only"; fi
  if grep -qF 'Ã' menu.csv; then fail "Part B: menu.csv contains 'Ã': the text was converted twice or decoded with the wrong encoding"; fi
  if [[ $(head -n 1 menu.csv | tr -d '\r') == "item_id,name,category,price_cents,available" ]]; then pass "Part B: menu.csv header is intact"
  else fail "Part B: the first line of menu.csv must be item_id,name,category,price_cents,available"
  fi
  if [[ $(wc -l < menu.csv) -eq 21 ]]; then pass "Part B: menu.csv has 21 lines (header + 20 items)"; else fail "Part B: menu.csv should have 21 lines, found $(wc -l < menu.csv)"; fi
  if [[ $(awk -F, 'NF != 5' menu.csv | wc -l) -eq 0 ]]; then pass "Part B: every row of menu.csv has 5 fields"; else fail "Part B: some rows of menu.csv do not have exactly 5 fields"; fi
  missing=0
  for name in "Café au lait" "Caffè latte" "Crème brûlée latte" "Jalapeño cornbread" "Crêpe with honey"; do
    grep -qF ",$name," menu.csv || { fail "Part B: menu.csv does not contain '$name' correctly encoded"; missing=1; }
  done
  [[ $missing -eq 0 ]] && pass "Part B: all accented item names are correct UTF-8"
  avail=$(grep -cU ',yes$' menu.csv || true)
  if [[ $avail -eq 17 ]]; then pass "Part B: grep finds 17 available items"; else fail "Part B: grep -c ',yes\$' finds $avail available items, expected 17"; fi
fi

# ---------- Part C: specials.csv with LF line endings ----------
if [[ ! -f specials.csv ]]; then
  fail "Part C: specials.csv is missing (re-run setup.sh)"
else
  if has_cr specials.csv; then fail "Part C: specials.csv still contains CR characters"; else pass "Part C: specials.csv has no CR characters"; fi
  if [[ $(wc -l < specials.csv) -eq 4 ]]; then pass "Part C: specials.csv has 4 lines (header + 3 specials)"; else fail "Part C: specials.csv should have 4 lines, wc -l reports $(wc -l < specials.csv)"; fi
  if [[ $(head -n 1 specials.csv) == "day,item_id,special_price_cents" ]]; then pass "Part C: specials.csv header is on its own line"
  else fail "Part C: the first line of specials.csv should be day,item_id,special_price_cents"
  fi
fi

echo
if [[ $fails -eq 0 ]]; then echo "All checks passed."; else echo "$fails check(s) failed."; fi
[[ $fails -eq 0 ]]

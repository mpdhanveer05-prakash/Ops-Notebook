#!/usr/bin/env bash
# C16-LAB02 check: validates matrix.csv and recommendation.md. Prints PASS/FAIL lines, exits non-zero on any FAIL.
set -uo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c16-lab02}"
M="$LAB_DIR/matrix.csv"
R="$LAB_DIR/recommendation.md"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if [ ! -f "$M" ]; then fail "matrix.csv not found in $LAB_DIR (run setup.sh)"; exit 1; fi
M_CLEAN="$(mktemp)"; trap 'rm -f "$M_CLEAN"' EXIT
tr -d '\r' < "$M" > "$M_CLEAN"

# 1. header and row count
head -n 1 "$M_CLEAN" | grep -qx 'component,option,model,patches,backs_up,scales,secures_access' \
  && pass "header is correct" || fail "header must be: component,option,model,patches,backs_up,scales,secures_access"
ROWS=$(tail -n +2 "$M_CLEAN" | grep -c . || true)
[ "$ROWS" -eq 21 ] && pass "21 data rows" || fail "expected 21 data rows (7 components x 3 options), found $ROWS"

# 2. every component/option present exactly once, values valid, rules satisfied
RESULT=$(awk -F, '
  BEGIN {
    n = split("web orders-api inventory-api worker postgres cache queue", comps, " ")
    split("provider customer shared", v, " "); for (i in v) ok[v[i]] = 1
    split("IaaS PaaS CaaS FaaS SaaS", m, " "); for (i in m) okm[m[i]] = 1
  }
  NR == 1 { next }
  NF == 0 { next }
  {
    key = $1 "/" $2; seen[key]++
    if (!($2 == "A" || $2 == "B" || $2 == "C")) print "FAIL " key ": option must be A, B or C"
    if (!($3 in okm)) print "FAIL " key ": model must be IaaS, PaaS, CaaS, FaaS or SaaS (got \"" $3 "\")"
    for (c = 4; c <= 7; c++) if (!($c in ok)) print "FAIL " key ": column " c " must be provider, customer or shared (got \"" $c "\")"
    if ($7 == "provider") print "FAIL " key ": secures_access can never be provider-only"
    if ($3 == "IaaS" && $4 != "customer") print "FAIL " key ": IaaS requires patches=customer"
    if (($3 == "PaaS" || $3 == "FaaS" || $3 == "SaaS") && $4 == "customer") print "FAIL " key ": " $3 " requires patches=provider or shared"
    if ($3 == "IaaS" && $6 == "provider") print "FAIL " key ": IaaS cannot have scales=provider (you add the capacity)"
    if ($1 == "postgres" && $2 == "A" && $3 != "IaaS") print "FAIL " key ": option A runs everything on VMs, so model must be IaaS"
    if ($1 == "postgres" && $2 != "A" && $3 != "PaaS") print "FAIL " key ": options B and C use a managed database, so model must be PaaS"
  }
  END {
    for (i = 1; i <= n; i++) for (o = 1; o <= 3; o++) {
      k = comps[i] "/" substr("ABC", o, 1)
      if (seen[k] != 1) print "FAIL " k ": expected exactly one row, found " (seen[k] + 0)
    }
  }
' "$M_CLEAN")
if [ -z "$RESULT" ]; then
  pass "all rows present with valid values and consistent with their service model"
else
  echo "$RESULT"; FAILS=$((FAILS + $(echo "$RESULT" | grep -c '^FAIL')))
fi

# 3. recommendation
if [ ! -f "$R" ]; then
  fail "recommendation.md not found"
else
  W=$(wc -w < "$R" | tr -d ' ')
  if [ "$W" -ge 200 ] && [ "$W" -le 500 ]; then pass "recommendation has $W words"; else fail "recommendation must be 200 to 500 words (found $W)"; fi
  grep -qiE 'option [ABC]' "$R" && pass "recommendation names an option" || fail "recommendation must name one option (for example 'option C')"
  grep -qi 'what does not change' "$R" && pass "has the 'What does not change' section" || fail "missing section 'What does not change whichever option we pick'"
  for kw in peak backup identity; do
    grep -qi "$kw" "$R" && pass "mentions '$kw'" || fail "recommendation should mention '$kw'"
  done
  grep -qiE 'building|region|zone' "$R" && pass "addresses loss of the building" || fail "recommendation should address loss of the building (region or zone)"
fi

if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi

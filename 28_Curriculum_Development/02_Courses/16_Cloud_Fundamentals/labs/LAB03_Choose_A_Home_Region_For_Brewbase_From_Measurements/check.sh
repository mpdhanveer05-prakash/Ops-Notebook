#!/usr/bin/env bash
# C16-LAB03 check: validates measurements.csv, region_notes.csv and decision.md offline.
# Prints PASS/FAIL lines and exits non-zero on any FAIL.
set -uo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c16-lab03}"
M="$LAB_DIR/measurements.csv"
N="$LAB_DIR/region_notes.csv"
D="$LAB_DIR/decision.md"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

# 1. measurements
if [ ! -f "$M" ]; then
  fail "measurements.csv not found (run measure.sh)"
else
  NUM=$(tail -n +2 "$M" | tr -d '\r' | awk -F, '$6 ~ /^[0-9]+$/ && $5 >= 5 { c++ } END { print c + 0 }')
  [ "$NUM" -ge 6 ] && pass "$NUM regions measured with at least 5 samples" || fail "need at least 6 regions with numeric medians from 5 or more samples (found $NUM); run measure.sh with SAMPLES=5"
  PROV=$(tail -n +2 "$M" | tr -d '\r' | awk -F, '$6 ~ /^[0-9]+$/ { print $1 }' | sort -u | wc -l | tr -d ' ')
  [ "$PROV" -ge 2 ] && pass "$PROV providers measured" || fail "need measurements from at least 2 providers (found $PROV)"
  # physical floor: Mumbai to anywhere cannot be below about 1 ms; anything below 2 ms is suspicious (edge or loopback)
  LOW=$(tail -n +2 "$M" | tr -d '\r' | awk -F, '$6 ~ /^[0-9]+$/ && $6 < 2 { c++ } END { print c + 0 }')
  [ "$LOW" -eq 0 ] && pass "no median below 2 ms" || fail "$LOW median(s) below 2 ms: you probably measured a local proxy or loopback"
fi

# 2. region notes
if [ ! -f "$N" ]; then
  fail "region_notes.csv not found"
else
  BAD=$(tail -n +2 "$N" | tr -d '\r' | awk -F, '{ for (i = 1; i <= 9; i++) if ($i == "" || $i == "TODO") { bad++; break } } END { print bad + 0 }')
  TOTAL=$(tail -n +2 "$N" | grep -c . || true)
  if [ "$BAD" -eq 0 ] && [ "$TOTAL" -ge 6 ]; then pass "region_notes.csv complete for $TOTAL regions"; else fail "region_notes.csv has $BAD row(s) with empty or TODO fields (rows: $TOTAL, need at least 6 complete)"; fi
fi

# 3. decision
if [ ! -f "$D" ]; then
  fail "decision.md not found"
else
  P=$(grep -iE '^Primary region:' "$D" | head -n 1 | sed 's/^[^:]*:[ ]*//' | tr -d '\r' | awk '{ print $1 }')
  B=$(grep -iE '^Backup region:' "$D" | head -n 1 | sed 's/^[^:]*:[ ]*//' | tr -d '\r' | awk '{ print $1 }')
  india_of() { awk -F, -v r="$1" 'NR > 1 && $2 == r { print $4 }' "$M" 2>/dev/null | tr -d '\r' | head -n 1; }
  if [ -n "$P" ] && [ "$P" != "TODO" ] && [ "$(india_of "$P")" = "yes" ]; then pass "primary region $P is measured and inside India"; else fail "Primary region must be a measured region with in_india=yes (got '${P:-none}')"; fi
  if [ -n "$B" ] && [ "$B" != "TODO" ] && [ "$(india_of "$B")" = "yes" ]; then pass "backup region $B is measured and inside India"; else fail "Backup region must be a measured region with in_india=yes (got '${B:-none}')"; fi
  if [ -n "$P" ] && [ "$P" = "$B" ]; then fail "primary and backup must be different regions"; fi
  grep -qE '[0-9]+ ?ms' "$D" && pass "decision cites a measured figure in ms" || fail "decision must cite at least one measured number in ms"
  grep -qi 'residency' "$D" && pass "mentions residency" || fail "decision should discuss residency"
  grep -qi 'public' "$D" && pass "states the deployment model" || fail "decision should state the deployment model (public cloud)"
  if grep -q 'TODO' "$D"; then fail "decision.md still contains TODO"; else pass "no TODO left in decision.md"; fi
fi

if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi

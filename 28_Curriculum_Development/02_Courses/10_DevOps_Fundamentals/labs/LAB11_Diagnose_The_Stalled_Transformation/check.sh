#!/usr/bin/env bash
# C10-LAB11 structural check (a person still reviews the content with the rubric).
#   bash check.sh            check $C10_LAB11_DIR/work (default ~/c10-lab11/work)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work folder
set -euo pipefail
base=${C10_LAB11_DIR:-$HOME/c10-lab11}
w=$base/work
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then echo "FAIL $base still exists"; exit 1; else echo "PASS $base is gone"; exit 0; fi
fi
id_re='(S[1-9]|O[1-8]|C[1-8]|I(0[1-9]|1[0-6])|P-20[0-9]{2}-[0-9]{2})'

if [[ -f $w/anti_patterns.md ]]; then
  n=$(grep -c '^### ' "$w/anti_patterns.md" || true)
  if (( n >= 4 )); then pass "anti_patterns.md has $n entries (### headings)"; else fail "anti_patterns.md needs at least 4 entries, found $n"; fi
  # every entry needs an Evidence line that cites at least one dossier ID
  bad=$(awk -v re="$id_re" '
    /^### /{ if (inentry && !ok) bad++; inentry=1; ok=0; next }
    /^Evidence:/ { if ($0 ~ re) ok=1 }
    END { if (inentry && !ok) bad++; print bad+0 }' "$w/anti_patterns.md")
  if (( bad == 0 )); then pass "every anti-pattern has an Evidence line citing a dossier ID"; else fail "$bad anti-pattern(s) lack an 'Evidence:' line citing a dossier ID (S1, O5, C7, I03, P-2026-11 ...)"; fi
else
  fail "work/anti_patterns.md not found"
fi

if [[ -f $w/plan_90_days.md ]]; then
  for ph in "Days 1-30" "Days 31-60" "Days 61-90"; do
    if grep -q "$ph" "$w/plan_90_days.md"; then pass "plan has phase '$ph'"; else fail "plan lacks phase '$ph'"; fi
  done
  t=$(grep -ci 'target:.*[0-9]' "$w/plan_90_days.md" || true)
  if (( t >= 3 )); then pass "plan has $t lines with a numeric 'Target:'"; else fail "plan needs at least 3 'Target:' lines containing a number, found $t"; fi
  if grep -qi 'review' "$w/plan_90_days.md"; then pass "plan mentions a review cadence"; else fail "plan lacks a review cadence"; fi
else
  fail "work/plan_90_days.md not found"
fi

if [[ -f $w/case_study.md ]]; then
  if grep -q '^Source:.\{8,\}' "$w/case_study.md"; then pass "case study cites its source"; else fail "case study needs a 'Source:' line"; fi
  for h in Context Problem Practice Evidence Transferability; do
    words=$(awk -v h="## $h" '$0==h{f=1;next} /^## /{f=0} f' "$w/case_study.md" | wc -w)
    if (( words >= 15 )); then pass "case study section $h ($words words)"; else fail "case study section '$h' missing or under 15 words"; fi
  done
else
  fail "work/case_study.md not found"
fi
if cat "$w"/*.md 2>/dev/null | grep -qiE 'incompetent|lazy|idiot|their fault'; then fail "blame language found; keep the writing blameless"; else pass "no blame language"; fi
exit $((fails > 0))

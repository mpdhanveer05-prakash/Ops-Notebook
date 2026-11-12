#!/usr/bin/env bash
# C06-LAB11 check: tests ~/c06-lab11/redact.sh and ~/c06-lab11/set-config.sh. Prints PASS/FAIL lines.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab11"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -d $work ]] || { fail "$work does not exist (run setup.sh first)"; exit 1; }
cd "$work"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# ---------- Part A: redaction ----------
cat > "$tmp/hidden.log" <<'EOF'
2026-11-11T09:00:00.000Z INFO orders-api contact Ana.Lopez-2@mail.example.com.au now
2026-11-11T09:00:01.000Z INFO orders-api Bearer abc.DEF_ghi-123~xyz end
2026-11-11T09:00:02.000Z WARN orders-api pan=378282246310005 cvv=***
2026-11-11T09:00:03.000Z WARN orders-api pan 6011 0009 9013 9424, again
2026-11-11T09:00:04.000Z INFO orders-api order=BB-000042 took 12345ms at 2026-11-11T09:00:04
EOF
cat > "$tmp/hidden.expected" <<'EOF'
2026-11-11T09:00:00.000Z INFO orders-api contact [REDACTED-EMAIL] now
2026-11-11T09:00:01.000Z INFO orders-api Bearer [REDACTED-TOKEN] end
2026-11-11T09:00:02.000Z WARN orders-api pan=[REDACTED-CARD] cvv=***
2026-11-11T09:00:03.000Z WARN orders-api pan [REDACTED-CARD], again
2026-11-11T09:00:04.000Z INFO orders-api order=BB-000042 took 12345ms at 2026-11-11T09:00:04
EOF
if [[ ! -s redact.sh ]]; then
  fail "Part A: redact.sh is missing or empty"
else
  for t in sample hidden; do
    if [[ $t == sample ]]; then in="$here/files/sample.log" exp="$here/files/expected/sample.redacted"
    else in="$tmp/hidden.log" exp="$tmp/hidden.expected"; fi
    if bash redact.sh < "$in" > "$tmp/$t.out" 2> "$tmp/$t.err" && diff -u "$exp" "$tmp/$t.out" > "$tmp/$t.diff"; then
      pass "Part A: $t lines redacted exactly as expected"
    else
      fail "Part A: $t lines differ from the expected output (see: diff, first lines) $(grep '^[-+][^-+]' "$tmp/$t.diff" | head -n 2 | tr '\n' ' ')"
    fi
  done
  if grep -qE '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]{2,}' "$tmp/sample.out" "$tmp/hidden.out" 2>/dev/null; then
    fail "Part A: an email address survived redaction"
  else
    pass "Part A: no email address left in the output"
  fi
fi

# ---------- Part B: idempotent configuration ----------
value_of() {   # value_of FILE SECTION KEY -> prints the value, fails on duplicates or absence
  python3 - "$@" <<'PY'
import configparser, sys
p = configparser.ConfigParser(strict=True, interpolation=None)
p.read(sys.argv[1], encoding="utf-8")
print(p.get(sys.argv[2], sys.argv[3]))
PY
}
if [[ ! -s set-config.sh ]]; then
  fail "Part B: set-config.sh is missing or empty"
else
  for v in a b c; do
    cp "$here/files/configs/$v.ini" "$tmp/$v.ini"
    sums=()
    for run in 1 2 3; do
      if ! bash set-config.sh "$tmp/$v.ini" > /dev/null 2>&1; then fail "Part B: $v.ini run $run exited non-zero"; break; fi
      sums+=("$(sha256sum < "$tmp/$v.ini")")
    done
    (( ${#sums[@]} == 3 )) || continue
    if [[ ${sums[0]} == "${sums[1]}" && ${sums[1]} == "${sums[2]}" ]]; then pass "Part B: $v.ini identical after runs 1, 2 and 3"
    else fail "Part B: $v.ini changes on every run (not idempotent)"; fi
    got="$(value_of "$tmp/$v.ini" server workers 2>&1 || true) $(value_of "$tmp/$v.ini" server timeout 2>&1 || true) $(value_of "$tmp/$v.ini" cache ttl 2>&1 || true)"
    if [[ $got == "4 30 60" ]]; then pass "Part B: $v.ini has workers=4, timeout=30 in [server] and ttl=60 in [cache], no duplicates"
    else fail "Part B: $v.ini values or structure wrong (parser says: ${got//$'\n'/ })"; fi
  done
  if [[ $(value_of "$tmp/c.ini" database workers 2>/dev/null) == 8 && $(value_of "$tmp/c.ini" database timeout 2>/dev/null) == 10 ]]; then
    pass "Part B: keys with the same names in [database] were left alone"
  else
    fail "Part B: [database] workers/timeout in c.ini were changed"
  fi
  if grep -q '^;timeout = 30$' "$tmp/b.ini" 2>/dev/null; then pass "Part B: the commented-out line in b.ini is untouched"
  else fail "Part B: the commented-out ';timeout = 30' line in b.ini was changed or removed"; fi
fi

for s in redact.sh set-config.sh; do
  [[ -s $s ]] || continue
  if shellcheck "$s" > /dev/null; then pass "ShellCheck reports nothing for $s"; else fail "ShellCheck has findings for $s"; fi
done

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))

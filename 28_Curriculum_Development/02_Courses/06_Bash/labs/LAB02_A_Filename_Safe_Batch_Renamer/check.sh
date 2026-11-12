#!/usr/bin/env bash
# C06-LAB02 check: test ~/c06-lab02/rename-receipts.sh (or LAB02_SCRIPT=path) on fresh copies of the fixture.
#   bash check.sh            dry run, real run, second run, a collision, usage error, ShellCheck
#   bash check.sh --cleaned  confirm cleanup.sh removed ~/c06-lab02
# shellcheck disable=SC2015  # pass and fail always return 0
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script=${LAB02_SCRIPT:-$HOME/c06-lab02/rename-receipts.sh}
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $HOME/c06-lab02 ]] && fail "$HOME/c06-lab02 still exists" || pass "$HOME/c06-lab02 removed"
  exit $((fails > 0))
fi

[[ -f $script ]] || { echo "FAIL $script not found (run setup.sh, then write it)"; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
listing() { (cd "$1" && LC_ALL=C ls -A); }

# Parameter expansion only
if grep -Eq '(^|[^[:alnum:]_-])(sed|tr|awk|perl|rename)([[:space:]]|$)' "$script"; then
  fail "uses sed/tr/awk/perl/rename; this lab is about parameter expansion only"
else pass "no external text tools used"; fi

# 1 dry run
bash "$here/files/make-fixture.sh" "$tmp/a"
before=$(listing "$tmp/a")
out=$(bash "$script" --dry-run "$tmp/a" 2>&1) && rc=0 || rc=$?
[[ $rc -eq 0 ]] && pass "dry run: exit status 0" || fail "dry run: exit status $rc"
[[ $(listing "$tmp/a") == "$before" ]] && pass "dry run: nothing renamed" || fail "dry run: files changed"
grep -q 'receipt-2026-11-03-store-4.csv' <<<"$out" && pass "dry run: reports planned new names" \
  || fail "dry run: output does not mention receipt-2026-11-03-store-4.csv"

# 2 real run
out=$(bash "$script" "$tmp/a" 2>&1) && rc=0 || rc=$?
[[ $rc -eq 0 ]] && pass "run 1: exit status 0" || fail "run 1: exit status $rc. Output: $(tail -n 3 <<<"$out")"
if diff <(listing "$tmp/a") "$here/files/expected-after.txt" >"$tmp/diff"; then pass "run 1: every name matches the expected scheme"
else fail "run 1: names differ from expected (< yours, > expected):"; sed 's/^/     /' "$tmp/diff"; fi
grep -qx 'receipt export: receipt 2026-11-05.csv' "$tmp/a/receipt-2026-11-05.csv" 2>/dev/null \
  && pass "run 1: file contents kept (name with a newline)" || fail "run 1: receipt-2026-11-05.csv missing or wrong content"

# 3 second run changes nothing
before=$(listing "$tmp/a")
bash "$script" "$tmp/a" >/dev/null 2>&1 && rc=0 || rc=$?
[[ $rc -eq 0 && $(listing "$tmp/a") == "$before" ]] && pass "run 2: exit 0 and nothing changed (idempotent)" \
  || fail "run 2: exit $rc or names changed"

# 4 collision: never overwrite, exit 1
mkdir -p "$tmp/b"
echo old >"$tmp/b/receipt-2026-11-07.csv"
echo new >"$tmp/b/Receipt 2026-11-07.csv"
bash "$script" "$tmp/b" >/dev/null 2>"$tmp/err" && rc=0 || rc=$?
[[ $(cat "$tmp/b/receipt-2026-11-07.csv") == old && -f "$tmp/b/Receipt 2026-11-07.csv" ]] \
  && pass "collision: existing file not overwritten" || fail "collision: an existing file was overwritten or removed"
[[ $rc -eq 1 && -s $tmp/err ]] && pass "collision: exit 1 with a message on stderr" || fail "collision: exit $rc (expected 1) or no stderr message"

# 5 usage
bash "$script" >/dev/null 2>&1 && rc=0 || rc=$?
[[ $rc -eq 2 ]] && pass "usage: no argument gives exit 2" || fail "usage: no argument gives exit $rc (expected 2)"

if command -v shellcheck >/dev/null; then
  shellcheck "$script" >/dev/null 2>&1 && pass "shellcheck: no findings" || fail "shellcheck: findings; run shellcheck $script"
else fail "shellcheck: not installed"; fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))

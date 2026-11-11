#!/usr/bin/env bash
# C01-LAB09 check: prints PASS/FAIL lines and exits non-zero if anything failed. Ubuntu 24.04.
# Usage: bash check.sh            check your work (it runs start-shop.sh and reads the output)
#        bash check.sh --cleaned  confirm cleanup.sh removed everything
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c01-lab09}"
failures=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; failures=$((failures + 1)); }
finish() {
  echo "----"
  if [ "$failures" -eq 0 ]; then echo "All checks passed."; exit 0; fi
  echo "$failures check(s) failed."
  exit 1
}

if [ "${1:-}" = "--cleaned" ]; then
  if [ -e "$LAB_DIR" ]; then fail "$LAB_DIR still exists"; else pass "$LAB_DIR has been removed"; fi
  if pgrep -f 'apps/brew-(ticker|timer)' >/dev/null 2>&1; then fail "brew-ticker or brew-timer is still running"
  else pass "no lab programs are running"; fi
  finish
fi

if [ ! -f "$LAB_DIR/start-shop.sh" ]; then
  fail "$LAB_DIR/start-shop.sh not found; run setup.sh first"
  finish
fi

# Run the shop start-up exactly as a learner would, and keep its output.
output="$(cd "$LAB_DIR" && timeout 60 bash ./start-shop.sh 2>&1 || true)"

expect() {   # expect APP TEXT HINT
  if printf '%s\n' "$output" | grep -qF -- "$2"; then pass "$1 starts and prints its success message"
  else fail "$1 does not start: $3"; fi
}
expect menu-board   "OK menu-board: 5 drinks on today's menu"   "read the line that names the interpreter"
expect stock-report "OK stock-report: 3 items below reorder level" "read the last line of the Python traceback"
expect open-shop    "OK open-shop: shop 12 is open for orders"  "look at the file's permissions with ls -l"
expect price-list   "OK price-list: loaded 5 prices"            "which directory is the relative path looked up from?"

# The fixes should be the right kind of fix, not a workaround.
if [ -x "$LAB_DIR/apps/open-shop" ]; then pass "apps/open-shop has execute permission"
else fail "apps/open-shop still has no execute permission"; fi

first="$(head -n 1 "$LAB_DIR/apps/menu-board" 2>/dev/null || true)"
interp="$(printf '%s' "${first#\#!}" | awk '{print $1}')"
if [ "$interp" = "/usr/bin/env" ]; then interp="$(command -v "$(printf '%s' "${first#\#!}" | awk '{print $2}')" 2>/dev/null || true)"; fi
if [ "${first:0:2}" = "#!" ] && [ -n "$interp" ] && [ -x "$interp" ]; then pass "menu-board's shebang names an interpreter that exists ($interp)"
else fail "menu-board's first line does not name an existing interpreter"; fi

# One explanation per app in fixes.txt.
for app in menu-board stock-report open-shop price-list; do
  line="$(grep -E "^$app:" "$LAB_DIR/fixes.txt" 2>/dev/null | head -n 1 || true)"
  words="$(printf '%s' "${line#*:}" | wc -w)"
  if [ "$words" -ge 5 ]; then pass "fixes.txt explains the $app fix"
  else fail "fixes.txt needs a one-sentence explanation after '$app:'"; fi
done

finish

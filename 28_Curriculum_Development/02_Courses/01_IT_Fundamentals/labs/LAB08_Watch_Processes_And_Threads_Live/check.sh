#!/usr/bin/env bash
# C01-LAB08 check: prints PASS/FAIL lines and exits non-zero if anything failed. Ubuntu 24.04.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup.sh removed everything
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c01-lab08}"
PATTERN='c01lab08_(ticket_printer|supervisor|cpu_burner|memory_filler)'
failures=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; failures=$((failures + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  if [ -e "$LAB_DIR" ]; then fail "$LAB_DIR still exists"; else pass "$LAB_DIR has been removed"; fi
  if pgrep -f "$PATTERN" >/dev/null 2>&1; then fail "lab processes are still running"; else pass "no lab processes are running"; fi
  [ "$failures" -eq 0 ] && exit 0 || exit 1
fi

answer() {   # answer KEY -> the value after KEY= in answers.txt, with spaces removed
  { grep -E "^$1=" "$LAB_DIR/answers.txt" 2>/dev/null || true; } | head -n 1 | cut -d= -f2- | tr -d ' \r'
}

if [ ! -f "$LAB_DIR/answers.txt" ] || [ ! -f "$LAB_DIR/.state/printer.pid" ]; then
  fail "lab files not found in $LAB_DIR; run setup.sh first"
  exit 1
fi
real_pid="$(cat "$LAB_DIR/.state/printer.pid")"
real_ppid="$(cat "$LAB_DIR/.state/supervisor.pid")"

v="$(answer printer_pid)"
if [ "$v" = "$real_pid" ]; then pass "printer_pid is correct"
else fail "printer_pid is '$v'; look for c01lab08_ticket_printer.py in ps or System Monitor"; fi

v="$(answer printer_ppid)"
if [ "$v" = "$real_ppid" ]; then pass "printer_ppid is correct"
else fail "printer_ppid is '$v'; read the PPID column of ps for the printer"; fi

v="$(answer printer_threads)"
if [ "$v" = "4" ]; then pass "printer_threads is correct"
else fail "printer_threads is '$v'; count threads with ps -o nlwp or ps -L"; fi

v="$(answer printer_state | cut -c1)"
if [ "$v" = "S" ]; then pass "printer_state is correct (S, sleeping)"
else fail "printer_state is '$v'; read the first letter of the STAT column"; fi

v="$(answer burner_children)"
if [ -f "$LAB_DIR/burner.log" ] && grep -q '^finished:' "$LAB_DIR/burner.log"; then
  pass "the CPU burner was run to the end"
  expected="$(grep '^finished:' "$LAB_DIR/burner.log" | tail -n 1 | sed -E 's/.*workers=([0-9]+).*/\1/')"
  if [ "$v" = "$expected" ]; then pass "burner_children is correct"
  else fail "burner_children is '$v'; count the child PIDs the burner printed on its last run"; fi
else
  fail "burner.log not found; run c01lab08_cpu_burner.py and let it finish"
fi

if [ -f "$LAB_DIR/filler.log" ] && grep -q '^finished:' "$LAB_DIR/filler.log"; then
  pass "the memory filler was run to the end"
else
  fail "filler.log not found; run c01lab08_memory_filler.py and let it finish"
fi

if pgrep -f 'c01lab08_ticket_printer.py' >/dev/null 2>&1; then
  fail "the hung ticket printer is still running"
else
  pass "the hung ticket printer has been ended"
fi

if grep -q 'received SIGTERM' "$LAB_DIR/printer.log" 2>/dev/null; then
  pass "you tried the polite stop (SIGTERM) first"
else
  fail "printer.log shows no SIGTERM; always try the polite stop first"
fi

if grep -q 'ended with exit status 137' "$LAB_DIR/printer.log" 2>/dev/null; then
  pass "the printer was ended by SIGKILL (exit status 137 = 128 + 9)"
else
  fail "printer.log does not show a forced kill (exit status 137)"
fi

v="$(answer stop_signal | tr '[:lower:]' '[:upper:]')"
case "$v" in
  9|KILL|SIGKILL) pass "stop_signal is correct" ;;
  *) fail "stop_signal is '$v'; which signal could the printer not ignore?" ;;
esac

echo "----"
if [ "$failures" -eq 0 ]; then
  echo "All checks passed."
  exit 0
fi
echo "$failures check(s) failed."
exit 1

#!/usr/bin/env bash
# C02-LAB10 check: prints PASS/FAIL lines and exits non-zero if anything failed. No sudo needed.
#   bash check.sh            check your work
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c02-lab10}"
pattern='c02lab10_(hog|stubborn|spawner|export)'
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $LAB_DIR ]] && fail "$LAB_DIR still exists" || pass "$LAB_DIR has been removed"
  pgrep -f "$pattern" >/dev/null && fail "lab processes are still running" || pass "no lab processes are running"
  exit $((fails > 0))
fi

[[ -f $LAB_DIR/.state/hog.pid ]] || { echo "FAIL lab files not found in $LAB_DIR: run setup.sh first"; exit 1; }
hog=$(cat "$LAB_DIR/.state/hog.pid")
stubborn=$(cat "$LAB_DIR/.state/stubborn.pid")
spawner=$(cat "$LAB_DIR/.state/spawner.pid")
answer() { { grep -E "^$1=" "$LAB_DIR/answers.txt" || true; } | head -n 1 | cut -d= -f2- | tr -d ' \r'; }

v=$(answer hog_pid)
[[ $v == "$hog" ]] && pass "hog_pid is correct" || fail "hog_pid is '$v'; sort ps or top by CPU"
v=$(answer zombie_parent_pid)
[[ $v == "$spawner" ]] && pass "zombie_parent_pid is correct" || fail "zombie_parent_pid is '$v'; read the PPID of a <defunct> process"
v=$(answer stubborn_final_signal | tr '[:lower:]' '[:upper:]')
case $v in KILL|SIGKILL|9) pass "stubborn_final_signal is SIGKILL" ;;
  *) fail "stubborn_final_signal is '$v'; which signal finally ended it?" ;; esac

# 1 The hog keeps running, with lower priority.
if kill -0 "$hog" 2>/dev/null; then
  ni=$(ps -o ni= -p "$hog" | tr -d ' ')
  ((ni >= 10)) && pass "the hog still runs, with nice $ni (>= 10)" || fail "the hog runs with nice $ni; lower its priority to 10 or more"
else
  fail "the hog is not running: it is legitimate work, lower its priority instead of killing it"
fi

# 2 The stubborn process is gone, and SIGTERM was tried first.
kill -0 "$stubborn" 2>/dev/null && fail "the SIGTERM-ignoring process is still running" || pass "the SIGTERM-ignoring process is gone"
grep -q 'received SIGTERM' "$LAB_DIR/stubborn.log" 2>/dev/null && pass "its log shows you tried SIGTERM first" \
  || fail "its log shows no SIGTERM: always try the polite stop first"

# 3 The zombie parent was asked to stop, and its zombies were reaped.
kill -0 "$spawner" 2>/dev/null && fail "the zombie-producing parent is still running" || pass "the zombie-producing parent is gone"
grep -q 'received SIGTERM' "$LAB_DIR/spawner.log" 2>/dev/null && pass "the parent was stopped politely (SIGTERM)" \
  || fail "the parent's log shows no SIGTERM: it handles SIGTERM, so SIGKILL was not needed"
z=$(ps -eo ppid=,stat= | awk -v p="$spawner" '$1 == p && $2 ~ /^Z/' | wc -l)
((z == 0)) && pass "no zombies of the parent remain" || fail "$z zombie(s) of the parent remain"

# 4 The export runs and has outlived the shell that started it.
exp=$(pgrep -o -f c02lab10_export.sh || true)
if [[ -z $exp ]]; then
  fail "the export is not running: start it, move it to the background and keep it alive after logout"
else
  pass "the export is running (PID $exp)"
  pcomm=$(ps -o comm= -p "$(ps -o ppid= -p "$exp" | tr -d ' ')" 2>/dev/null || echo '?')
  case $pcomm in
    bash|sh|dash|zsh|fish|sudo|su) fail "the export's parent is still a shell ($pcomm): log out and in again to prove it survives" ;;
    *) pass "the export has outlived the shell that started it (parent is now $pcomm)" ;;
  esac
  if [[ -f $LAB_DIR/export.log ]] && (( $(date +%s) - $(stat -c %Y "$LAB_DIR/export.log") <= 15 )); then
    pass "export.log is still growing"
  else
    fail "export.log has not changed in the last 15 s"
  fi
fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))

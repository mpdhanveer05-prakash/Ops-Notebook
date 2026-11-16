#!/usr/bin/env bash
# C12-LAB04 check. Usage: check.sh   (static and measurement checks)    check.sh --cleaned   (after cleanup.sh)
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab04}"
GRACE="${GRACE:-10}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi

if [ "${1:-}" = "--cleaned" ]; then
  [ ! -d "$LAB_DIR" ] && pass "working folder removed" || fail "$LAB_DIR still exists"
  if docker info >/dev/null 2>&1; then
    left="$(docker ps -a --filter 'name=c12-lab04-' --format '{{.Names}}')"
    [ -z "$left" ] && pass "no c12-lab04-* containers remain" || fail "containers remain: $left"
    imgs="$(docker image ls c12-lab04 --format '{{.Repository}}:{{.Tag}}')"
    [ -z "$imgs" ] && pass "no c12-lab04 images remain" || fail "images remain: $imgs"
  else
    echo "NOTE docker not usable: container and image cleanup not verified"
  fi
  [ "$FAILS" -eq 0 ]; exit $?
fi

R="$LAB_DIR/results.txt"
if [ ! -f "$R" ]; then fail "run setup.sh first (no results.txt)"; exit 1; fi
val() { grep "^$1=" "$R" | head -n 1 | cut -d= -f2- | tr -d ' \r'; }
isnum() { printf '%s' "$1" | grep -Eq '^[0-9]+(\.[0-9]+)?$'; }
ge() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'; }
lt() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a < b) }'; }

# static: Dockerfile lint
if "$PY" "$LAB_DIR/lint_dockerfile.py" "$LAB_DIR/Dockerfile.exec" >/dev/null; then pass "Dockerfile.exec has no shell-form CMD or ENTRYPOINT"; else fail "Dockerfile.exec still uses shell form"; fi
if "$PY" "$LAB_DIR/lint_dockerfile.py" "$LAB_DIR/Dockerfile.shell" >/dev/null; then fail "Dockerfile.shell should be flagged (it is the deliberate shell-form example); did you change it?"; else pass "Dockerfile.shell is flagged as shell form"; fi

# measurements
for k in shell_stop_seconds exec_stop_seconds init_stop_seconds; do
  v="$(val $k)"; isnum "$v" && pass "$k = $v" || fail "$k must be a number of seconds, got '$v'"
done
s="$(val shell_stop_seconds)"; e="$(val exec_stop_seconds)"; i="$(val init_stop_seconds)"
lim=$((GRACE - 1))
if isnum "$s" && ge "$s" "$lim"; then pass "shell form took about the grace period (>= $lim s)"; else fail "shell_stop_seconds '$s' should be at least $lim (grace period $GRACE s)"; fi
if isnum "$e" && lt "$e" 3; then pass "exec form with handler stopped quickly (< 3 s)"; else fail "exec_stop_seconds '$e' should be under 3"; fi
if isnum "$i" && lt "$i" 3; then pass "shell form with --init stopped quickly (< 3 s)"; else fail "init_stop_seconds '$i' should be under 3"; fi
[ "$(val shell_exit_code)" = "137" ] && pass "shell form exit code 137 (SIGKILL)" || fail "shell_exit_code should be 137, got '$(val shell_exit_code)'"
[ "$(val exec_exit_code)" = "0" ] && pass "exec form exit code 0 (graceful)" || fail "exec_exit_code should be 0, got '$(val exec_exit_code)'"
printf '%s' "$(val init_exit_code)" | grep -Eq '^[0-9]+$' && pass "init_exit_code recorded ($(val init_exit_code))" || fail "init_exit_code must be an integer"
[ "$(val restart_count)" = "2" ] && pass "restart_count is 2" || fail "restart_count should be 2 for --restart on-failure:2, got '$(val restart_count)'"
[ "$(val crash_exit_code)" = "3" ] && pass "crash_exit_code is 3" || fail "crash_exit_code should be 3, got '$(val crash_exit_code)'"

# explanation
W=$(wc -w < "$LAB_DIR/explanation.md" 2>/dev/null || echo 0)
if [ "$W" -ge 80 ] && [ "$W" -le 220 ]; then pass "explanation.md has $W words"; else fail "explanation.md needs 80 to 200 words (has $W)"; fi
for term in "PID 1" "SIGTERM" "SIGKILL"; do
  if grep -q "$term" "$LAB_DIR/explanation.md" 2>/dev/null; then pass "explanation mentions $term"; else fail "explanation.md should mention $term"; fi
done
[ "$FAILS" -eq 0 ]

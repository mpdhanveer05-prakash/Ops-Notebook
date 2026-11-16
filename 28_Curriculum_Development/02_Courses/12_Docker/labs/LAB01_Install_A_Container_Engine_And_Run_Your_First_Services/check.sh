#!/usr/bin/env bash
# C12-LAB01 check. Usage: check.sh            validates evidence and (if running) the live container
#                        check.sh --cleaned   verifies cleanup left no c12-lab01-* container
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab01}"
LAB_PORT="${LAB_PORT:-8080}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
if docker info >/dev/null 2>&1; then D=docker; elif command -v docker >/dev/null 2>&1 && sudo -n docker info >/dev/null 2>&1; then D="sudo docker"; else D=""; fi

if [ "${1:-}" = "--cleaned" ]; then
  if [ -z "$D" ]; then fail "docker is not usable, cannot check for leftovers"; exit 1; fi
  left="$($D ps -a --filter 'name=c12-lab01-' --format '{{.Names}}')"
  if [ -z "$left" ]; then pass "no c12-lab01-* containers remain"; else fail "containers remain: $left"; fi
  [ "$FAILS" -eq 0 ]; exit $?
fi

if [ -z "$D" ]; then fail "docker is not installed or not usable (run setup.sh for instructions)"; exit 1; fi
if $D --version >/dev/null 2>&1; then pass "docker client works"; else fail "docker client missing"; fi
if $D compose version >/dev/null 2>&1; then pass "compose plugin works"; else fail "docker compose plugin missing"; fi
if $D buildx version >/dev/null 2>&1; then pass "buildx plugin works"; else fail "docker buildx plugin missing"; fi
if [ ! -f "$LAB_DIR/evidence.txt" ]; then fail "no $LAB_DIR/evidence.txt (run setup.sh)"; exit 1; fi
"$PY" "$HERE/files/validate_evidence.py" "$LAB_DIR/evidence.txt" || FAILS=$((FAILS + 1))

state="$($D inspect --format '{{.State.Running}}' c12-lab01-web 2>/dev/null || echo missing)"
if [ "$state" = "true" ]; then
  code="$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:${LAB_PORT}" || true)"
  if [ "$code" = "200" ]; then pass "live: http://localhost:${LAB_PORT} returns 200"; else fail "live: port ${LAB_PORT} returned '$code'"; fi
  live_pid="$($D inspect --format '{{.State.Pid}}' c12-lab01-web)"
  rec_pid="$(grep '^container_pid=' "$LAB_DIR/evidence.txt" | cut -d= -f2- | tr -d ' ')"
  if [ "$live_pid" = "$rec_pid" ]; then pass "container_pid matches the live container"; else fail "container_pid=$rec_pid but the live container's PID is $live_pid"; fi
else
  echo "NOTE container c12-lab01-web is not running; live checks skipped (state: $state)"
fi
WORDS=$(wc -w < "$LAB_DIR/recommendation.md" 2>/dev/null || echo 0)
if [ "$WORDS" -ge 120 ] && [ "$WORDS" -le 220 ]; then pass "recommendation.md has $WORDS words"; else fail "recommendation.md needs 120 to 200 words (has $WORDS)"; fi
[ "$FAILS" -eq 0 ]

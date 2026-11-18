#!/usr/bin/env bash
# C13-LAB08 check (broken-start lab: FAILS after setup.sh, PASSES after solution.sh):
# plan is clean, nothing was destroyed (IDs unchanged), the hand-made volume is adopted, the legacy network survives
# without being managed, the manual restart-policy change is reverted, and decisions.md exists.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab08}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

cd "$LAB_DIR/env" 2>/dev/null || { fail "$LAB_DIR/env missing (run setup.sh)"; exit 1; }
"$TF" init -input=false -no-color >/dev/null 2>&1

"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
RC=$?
[ "$RC" -eq 0 ] && pass "plan reports no changes" || fail "plan exit code $RC (0 expected: the estate still disagrees with the code)"

LIST="$("$TF" state list 2>/dev/null)"
echo "$LIST" | grep -qx 'docker_container.web' && pass "container tracked as docker_container.web" || fail "docker_container.web not in state"
echo "$LIST" | grep -qx 'docker_container.app' && fail "old address docker_container.app still in state" || pass "old address is gone"
echo "$LIST" | grep -qx 'docker_volume.cache' && pass "hand-made volume adopted into state" || fail "docker_volume.cache not in state"
echo "$LIST" | grep -qx 'docker_network.legacy' && fail "legacy network is still managed (use a removed block)" || pass "legacy network is no longer managed"

CUR_WEB="$(docker inspect -f '{{.Id}}' c13-lab08-web 2>/dev/null)"
[ -n "$CUR_WEB" ] && [ "$CUR_WEB" = "$(cat "$LAB_DIR/ids/web.id")" ] && pass "web container was not recreated (same ID)" || fail "web container is missing or was recreated"
CUR_LEG="$(docker network inspect -f '{{.Id}}' c13-lab08-legacy 2>/dev/null)"
[ -n "$CUR_LEG" ] && [ "$CUR_LEG" = "$(cat "$LAB_DIR/ids/legacy.id")" ] && pass "legacy network still exists (same ID)" || fail "legacy network was destroyed or recreated"
docker volume inspect c13-lab08-cache >/dev/null 2>&1 && pass "cache volume still exists" || fail "cache volume is gone"

POL="$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' c13-lab08-web 2>/dev/null)"
if [ "$POL" = "no" ] || [ -z "$POL" ]; then pass "restart policy reverted by the code"; else fail "restart policy is '$POL' (the manual change is still there)"; fi

if [ -x "$LAB_DIR/drift_check.sh" ]; then
  TOOL_BIN="$TF" "$LAB_DIR/drift_check.sh" >/dev/null 2>&1
  [ $? -eq 0 ] && pass "drift_check.sh exits 0" || fail "drift_check.sh does not exit 0"
fi

if [ -f "$LAB_DIR/decisions.md" ] && [ "$(wc -w < "$LAB_DIR/decisions.md")" -ge 60 ] && grep -qi 'revert' "$LAB_DIR/decisions.md" && grep -qi 'adopt\|import' "$LAB_DIR/decisions.md"; then
  pass "decisions.md documents the revert and adopt decisions"
else
  fail "decisions.md missing, too short, or does not mention revert and adopt/import"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1

#!/usr/bin/env bash
# C13-LAB01 check: the script duplicates on re-run, the declaration converges, comparison.md exists.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab01}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

[ -d "$LAB_DIR" ] || { fail "$LAB_DIR missing (run setup.sh)"; exit 1; }

N="$(grep -c 'listen_port' "$LAB_DIR/script/site/conf/brewbase.conf" 2>/dev/null || true)"; N="${N:-0}"
if [ "$N" -ge 2 ]; then pass "script re-run duplicated the config line ($N copies)"; else fail "script config has $N listen_port line(s); run brewbase.sh twice"; fi

cd "$LAB_DIR/decl" 2>/dev/null || { fail "decl/ missing"; exit 1; }
"$TF" plan -detailed-exitcode -input=false >/dev/null 2>&1
RC=$?
if [ "$RC" -eq 0 ]; then pass "declarative plan reports no changes"; else fail "declarative plan exit code $RC (0 expected; run apply)"; fi

COUNT="$("$TF" state list 2>/dev/null | wc -l | tr -d ' ')"
if [ "$COUNT" -eq 3 ]; then pass "state tracks 3 resources"; else fail "state tracks $COUNT resources (3 expected)"; fi

if docker network inspect c13-lab01-decl >/dev/null 2>&1 && [ -f site/conf/brewbase.conf ] && [ -f site/motd.txt ]; then
  pass "network, config file and message file exist"
else
  fail "a resource is missing in the real world"
fi
if [ "$(grep -c 'listen_port' site/conf/brewbase.conf)" -eq 1 ]; then pass "declared config has exactly one listen_port line"; else fail "declared config content is wrong"; fi

if [ -s "$LAB_DIR/comparison.md" ] && grep -qi 'script' "$LAB_DIR/comparison.md" && grep -qi 'declar' "$LAB_DIR/comparison.md"; then
  pass "comparison.md written"
else
  fail "comparison.md missing or does not mention both approaches"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1

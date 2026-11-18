#!/usr/bin/env bash
# C13-LAB03 check: the for_each stack applies (3 running containers), the graph renders, and removing the middle service
# deletes exactly one container with for_each but at least two with count. Destroys everything at the end unless KEEP=1.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab03}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

# number of docker_container resources a saved plan would delete (a replacement counts)
container_deletes() {
  "$TF" show -json "$1" | jq '[.resource_changes[]? | select(.type=="docker_container") | select(.change.actions | index("delete"))] | length'
}

[ -f "$LAB_DIR/foreach/main.tf" ] && [ -f "$LAB_DIR/count/main.tf" ] || { fail "lab folders missing (run setup.sh)"; exit 1; }

cd "$LAB_DIR/foreach" || exit 1
if "$TF" init -input=false -no-color >/dev/null 2>&1; then pass "foreach: init"; else fail "foreach: init"; exit 1; fi
if "$TF" validate -no-color >/dev/null 2>&1; then pass "foreach: validate"; else fail "foreach: validate"; fi
if grep -q 'for_each' main.tf; then pass "foreach: main.tf uses for_each"; else fail "foreach: main.tf does not use for_each"; fi
if "$TF" apply -auto-approve -input=false -no-color >/dev/null 2>&1; then pass "foreach: apply"; else fail "foreach: apply failed"; fi
sleep 3
RUNNING="$(docker ps --filter 'name=c13-lab03-' --filter status=running --format '{{.Names}}' | grep -vc 'c13-lab03-c-' || true)"
if [ "${RUNNING:-0}" -eq 3 ]; then pass "foreach: 3 containers running"; else fail "foreach: ${RUNNING:-0} containers running (3 expected)"; fi
if "$TF" graph 2>/dev/null | grep -q 'digraph'; then pass "foreach: graph renders"; else fail "foreach: graph failed"; fi
if [ -f without_cache.tfvars ]; then
  "$TF" plan -var-file=without_cache.tfvars -out=removed.plan -input=false -no-color >/dev/null 2>&1
  N="$(container_deletes removed.plan 2>/dev/null)"
  if [ "$N" = "1" ]; then pass "foreach: removing cache deletes exactly 1 container"; else fail "foreach: removing cache deletes '${N:-none}' containers (1 expected)"; fi
else
  fail "foreach: without_cache.tfvars missing"
fi
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
RC=$?
if [ "$RC" -eq 0 ]; then pass "foreach: plan after apply shows no changes"; else fail "foreach: plan exit code $RC"; fi

cd "$LAB_DIR/count" || exit 1
if "$TF" init -input=false -no-color >/dev/null 2>&1; then pass "count: init"; else fail "count: init"; fi
if "$TF" apply -auto-approve -input=false -no-color >/dev/null 2>&1; then pass "count: apply"; else fail "count: apply failed"; fi
"$TF" plan -var-file=without_cache.tfvars -out=removed.plan -input=false -no-color >/dev/null 2>&1
N="$(container_deletes removed.plan 2>/dev/null)"
if [ -n "$N" ] && [ "$N" -ge 2 ]; then pass "count: removing the middle name deletes or replaces $N containers (index shift)"; else fail "count: expected at least 2 container deletions, got '${N:-none}'"; fi

if [ "${KEEP:-0}" != "1" ]; then
  (cd "$LAB_DIR/count" && "$TF" destroy -auto-approve -input=false -no-color >/dev/null 2>&1)
  (cd "$LAB_DIR/foreach" && "$TF" destroy -auto-approve -input=false -no-color >/dev/null 2>&1)
  if [ -z "$(docker ps -aq --filter 'name=c13-lab03-')" ]; then pass "destroy left no c13-lab03 containers"; else fail "containers left after destroy"; fi
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1

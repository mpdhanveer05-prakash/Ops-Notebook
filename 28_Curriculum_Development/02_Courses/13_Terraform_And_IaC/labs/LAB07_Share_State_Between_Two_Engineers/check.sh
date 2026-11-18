#!/usr/bin/env bash
# C13-LAB07 check: both stacks use the pg backend, the states are rows in PostgreSQL, the lock error was captured,
# the network stack is consistent after a killed apply, and the consumer reads the network output.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab07}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
psqlq() { docker exec c13-lab07-pg psql -U postgres -d terraform_state -tAc "$1" 2>/dev/null; }

docker exec c13-lab07-pg pg_isready -U postgres >/dev/null 2>&1 && pass "PostgreSQL backend is running" || { fail "PostgreSQL container c13-lab07-pg is not ready (run setup.sh)"; exit 1; }

for s in network consumer; do
  D="$LAB_DIR/$s"
  [ -d "$D/.terraform" ] || { fail "$s: not initialised"; continue; }
  BT="$(jq -r '.backend.type // empty' "$D/.terraform/terraform.tfstate" 2>/dev/null)"
  [ "$BT" = "pg" ] && pass "$s: backend type is pg" || fail "$s: backend type is '$BT' (pg expected)"
  N="$(psqlq "select count(*) from $s.states")"
  [ "${N:-0}" -ge 1 ] && pass "$s: state stored in PostgreSQL ($N row)" || fail "$s: no state row in schema $s"
  (cd "$D" && "$TF" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1)
  RC=$?
  [ "$RC" -eq 0 ] && pass "$s: plan clean" || fail "$s: plan exit code $RC"
done

if [ -s "$LAB_DIR/lock_error.txt" ] && grep -q 'Error acquiring the state lock' "$LAB_DIR/lock_error.txt"; then
  pass "lock error from the second concurrent apply was captured"
else
  fail "lock_error.txt missing or does not contain 'Error acquiring the state lock'"
fi

NET="$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' c13-lab07-web 2>/dev/null)"
echo "$NET" | grep -q 'c13-lab07-net' && pass "consumer container is attached to the network read from remote state" || fail "web container not on c13-lab07-net (got: $NET)"

if [ "${KEEP:-0}" != "1" ]; then
  (cd "$LAB_DIR/consumer" && "$TF" destroy -auto-approve -input=false -no-color >/dev/null 2>&1)
  (cd "$LAB_DIR/network" && "$TF" destroy -auto-approve -input=false -no-color >/dev/null 2>&1)
  [ -z "$(docker ps -aq --filter 'name=c13-lab07-web')" ] && pass "destroy removed the web container" || fail "web container left after destroy"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1

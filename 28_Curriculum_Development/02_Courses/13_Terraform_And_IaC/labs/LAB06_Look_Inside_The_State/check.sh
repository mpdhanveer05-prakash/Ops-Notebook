#!/usr/bin/env bash
# C13-LAB06 check: the renamed container is tracked under its new address, the volume is re-imported, plans are clean,
# the password is findable in state, -replace shows a delete and create, and (OpenTofu) the encrypted state hides the secret.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab06}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

cd "$LAB_DIR/stack" 2>/dev/null || { fail "$LAB_DIR/stack missing (run setup.sh)"; exit 1; }
LIST="$("$TF" state list 2>/dev/null)"
echo "$LIST" | grep -qx 'docker_container.database' && pass "state tracks docker_container.database" || fail "docker_container.database not in state (state mv?)"
echo "$LIST" | grep -qx 'docker_container.db' && fail "old address docker_container.db is still in state" || pass "old address is gone from state"
echo "$LIST" | grep -qx 'docker_volume.data' && pass "docker_volume.data is in state (re-imported)" || fail "docker_volume.data missing from state"
grep -q 'resource "docker_container" "database"' main.tf && pass "code renamed to database" || fail "main.tf still uses the old resource name"

"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
RC=$?
[ "$RC" -eq 0 ] && pass "plan reports no changes" || fail "plan exit code $RC (0 expected)"

if jq -e '[.resources[] | select(.type=="docker_container") | .instances[0].attributes.env[]] | any(. == "POSTGRES_PASSWORD=lab-only-password")' terraform.tfstate >/dev/null 2>&1; then
  pass "the database password is visible in clear text in state (that is the lesson)"
else
  fail "could not find the password in terraform.tfstate with jq"
fi

"$TF" plan -replace=docker_volume.data -out=replace.plan -input=false -no-color >/dev/null 2>&1
if "$TF" show -json replace.plan 2>/dev/null | jq -e '.resource_changes[] | select(.address=="docker_volume.data") | .change.actions == ["delete","create"]' >/dev/null 2>&1; then
  pass "-replace plans delete then create for docker_volume.data"
else
  fail "-replace did not plan a delete+create for docker_volume.data"
fi

if have tofu && [ -d "$LAB_DIR/enc" ]; then
  cd "$LAB_DIR/enc" || exit 1
  if grep -q 'encrypted_data' terraform.tfstate && ! grep -q 'top-secret-lab-value' terraform.tfstate; then pass "OpenTofu state is encrypted and does not contain the secret"; else fail "state is not encrypted (expected encrypted_data and no secret)"; fi
  tofu plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
  [ $? -eq 0 ] && pass "tofu reads its own encrypted state (plan clean)" || fail "tofu cannot plan with the encryption config"
  mv encryption.tofu encryption.tofu.off
  if tofu plan -input=false -no-color >/dev/null 2>&1; then fail "state was readable without the key"; else pass "state is unreadable without the key"; fi
  mv encryption.tofu.off encryption.tofu
else
  echo "SKIP encryption checks: tofu is not installed (Terraform has no state encryption)"
fi

if [ "${KEEP:-0}" != "1" ]; then
  cd "$LAB_DIR/stack" && "$TF" destroy -auto-approve -input=false -no-color >/dev/null 2>&1
  have tofu && [ -d "$LAB_DIR/enc" ] && (cd "$LAB_DIR/enc" && tofu destroy -auto-approve -input=false -no-color >/dev/null 2>&1)
  [ -z "$(docker ps -aq --filter 'name=c13-lab06-')" ] && pass "destroy left no c13-lab06 containers" || fail "containers left after destroy"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1

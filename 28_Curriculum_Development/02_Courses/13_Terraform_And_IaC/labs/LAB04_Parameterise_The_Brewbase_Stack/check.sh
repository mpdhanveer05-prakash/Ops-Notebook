#!/usr/bin/env bash
# C13-LAB04 check: dev.tfvars and test.tfvars produce two different stacks from the same code (separate state files),
# validation rejects a bad environment, secrets stay hidden in the output listing, and variable precedence is as taught.
# Destroys both stacks at the end unless KEEP=1.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab04}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

cd "$LAB_DIR" 2>/dev/null || { fail "$LAB_DIR missing (run setup.sh)"; exit 1; }
for f in variables.tf main.tf outputs.tf dev.tfvars test.tfvars; do
  [ -f "$f" ] || { fail "$f missing (copy the finished files or write them)"; exit 1; }
done
[ -f templates/orders.env.tftpl ] && pass "template file present" || fail "templates/orders.env.tftpl missing"

if "$TF" init -input=false -no-color >/dev/null 2>&1; then pass "init"; else fail "init failed"; exit 1; fi
if "$TF" fmt -check -recursive -no-color >/dev/null 2>&1; then pass "fmt -check"; else fail "files are not formatted (run $TF fmt -recursive)"; fi
if "$TF" validate -no-color >/dev/null 2>&1; then pass "validate"; else fail "validate failed"; exit 1; fi

# the validation rule rejects an unknown environment, with the lab's message
OUT="$("$TF" plan -var-file=dev.tfvars -var environment=staging -input=false -no-color 2>&1)"
if echo "$OUT" | grep -q 'environment must be one of'; then pass "validation rejects environment=staging"; else fail "validation did not reject environment=staging"; fi

if "$TF" apply -auto-approve -input=false -no-color -var-file=dev.tfvars -state=dev.tfstate >/dev/null 2>&1; then pass "apply dev"; else fail "apply dev failed"; fi
if "$TF" apply -auto-approve -input=false -no-color -var-file=test.tfvars -state=test.tfstate >/dev/null 2>&1; then pass "apply test"; else fail "apply test failed"; fi
sleep 3

D="$(docker ps --filter 'name=c13-lab04-dev-' --format '{{.Names}}' | wc -l | tr -d ' ')"
T="$(docker ps --filter 'name=c13-lab04-test-' --format '{{.Names}}' | wc -l | tr -d ' ')"
[ "$D" -eq 3 ] && pass "dev runs 3 containers" || fail "dev runs $D containers (3 expected)"
[ "$T" -eq 4 ] && pass "test runs 4 containers (web has 2 replicas)" || fail "test runs $T containers (4 expected)"

for pair in 8084:dev 8085:test; do
  P="${pair%%:*}"; E="${pair##*:}"
  OK=0
  for _ in $(seq 1 15); do curl -fsS -m 3 "http://127.0.0.1:$P/" >/dev/null 2>&1 && { OK=1; break; }; sleep 1; done
  [ "$OK" -eq 1 ] && pass "$E web answers on port $P" || fail "$E web does not answer on port $P"
done

grep -q 'DB_HOST=c13-lab04-dev-db-1' rendered/dev.env 2>/dev/null && grep -q 'WEB_HOST_PORT=8084' rendered/dev.env && pass "rendered/dev.env has the expected lines" || fail "rendered/dev.env content wrong"
grep -q 'WEB_HOST_PORT=8085' rendered/test.env 2>/dev/null && pass "rendered/test.env has port 8085" || fail "rendered/test.env content wrong"

PUB="$("$TF" output -state=dev.tfstate -json summary 2>/dev/null | jq -r '.published["web-1"]')"
[ "$PUB" = "8084" ] && pass "output summary reports the published port" || fail "output summary published web-1 = '$PUB'"
if "$TF" output -state=dev.tfstate 2>/dev/null | grep -q 'connection_string = <sensitive>'; then pass "connection_string is hidden in the output listing"; else fail "connection_string is not shown as <sensitive>"; fi

# precedence: -var-file beats TF_VAR_ environment variables
ENVV="$(echo 'var.environment' | TF_VAR_environment=test "$TF" console -var-file=dev.tfvars 2>/dev/null | tr -d '"[:space:]')"
[ "$ENVV" = "dev" ] && pass "precedence: -var-file (dev) overrides TF_VAR_environment (test)" || fail "precedence check returned '$ENVV'"
CIDR="$(echo 'cidrsubnet("10.0.0.0/16", 8, 2)' | "$TF" console -var-file=dev.tfvars 2>/dev/null | tr -d '"[:space:]')"
[ "$CIDR" = "10.0.2.0/24" ] && pass "console: cidrsubnet(\"10.0.0.0/16\", 8, 2) = 10.0.2.0/24" || fail "console cidrsubnet returned '$CIDR'"

for e in dev test; do
  "$TF" plan -detailed-exitcode -input=false -no-color -var-file="$e.tfvars" -state="$e.tfstate" >/dev/null 2>&1
  RC=$?
  [ "$RC" -eq 0 ] && pass "$e: plan after apply shows no changes" || fail "$e: plan exit code $RC"
done

if [ "${KEEP:-0}" != "1" ]; then
  "$TF" destroy -auto-approve -input=false -no-color -var-file=dev.tfvars -state=dev.tfstate >/dev/null 2>&1
  "$TF" destroy -auto-approve -input=false -no-color -var-file=test.tfvars -state=test.tfstate >/dev/null 2>&1
  [ -z "$(docker ps -aq --filter 'name=c13-lab04-')" ] && pass "destroy left no c13-lab04 containers" || fail "containers left after destroy"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1

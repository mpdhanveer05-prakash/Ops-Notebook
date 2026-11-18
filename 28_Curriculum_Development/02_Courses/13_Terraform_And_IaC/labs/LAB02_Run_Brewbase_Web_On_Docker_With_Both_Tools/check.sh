#!/usr/bin/env bash
# C13-LAB02 check: for each installed tool run init, fmt, validate, apply, curl, a second plan (no changes) and destroy (no containers).
# The two tools use the same container name, so they are tested one after the other, each ending with destroy.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab02}"
PORT="${HOST_PORT:-8082}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

[ -f "$LAB_DIR/terraform/main.tf" ] || { fail "$LAB_DIR/terraform/main.tf missing (run setup.sh)"; exit 1; }

for T in $TOOLS; do
  case "$T" in terraform) D="$LAB_DIR/terraform" ;; tofu) D="$LAB_DIR/opentofu" ;; esac
  [ -f "$D/main.tf" ] || { fail "$T: $D/main.tf missing"; continue; }
  cd "$D" || continue
  if "$T" init -input=false -no-color >/dev/null 2>&1; then pass "$T: init"; else fail "$T: init failed"; continue; fi
  if "$T" fmt -check -no-color >/dev/null 2>&1; then pass "$T: fmt -check"; else fail "$T: files are not formatted (run $T fmt)"; fi
  if "$T" validate -no-color >/dev/null 2>&1; then pass "$T: validate"; else fail "$T: validate failed"; continue; fi
  [ -f .terraform.lock.hcl ] && pass "$T: lock file exists" || fail "$T: .terraform.lock.hcl missing"
  if "$T" apply -auto-approve -input=false -no-color >/dev/null 2>&1; then pass "$T: apply"; else fail "$T: apply failed"; "$T" destroy -auto-approve -input=false -no-color >/dev/null 2>&1; continue; fi
  OK=0
  for _ in $(seq 1 20); do
    if curl -fsS -m 3 "http://127.0.0.1:$PORT/" 2>/dev/null | grep -q 'Brewbase'; then OK=1; break; fi
    sleep 1
  done
  [ "$OK" -eq 1 ] && pass "$T: curl returns the Brewbase page" || fail "$T: curl did not return the page on port $PORT"
  "$T" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
  RC=$?
  [ "$RC" -eq 0 ] && pass "$T: second plan shows no changes" || fail "$T: second plan exit code $RC (0 expected)"
  "$T" destroy -auto-approve -input=false -no-color >/dev/null 2>&1
  if [ -z "$(docker ps -aq --filter name=c13-lab02-web)" ]; then pass "$T: destroy left no container"; else fail "$T: container still present after destroy"; fi
done

if [ -f "$LAB_DIR/terraform/main.tf" ] && [ -f "$LAB_DIR/opentofu/main.tf" ]; then
  if cmp -s "$LAB_DIR/terraform/main.tf" "$LAB_DIR/opentofu/main.tf"; then pass "the two main.tf files are identical"; else fail "terraform/main.tf and opentofu/main.tf differ"; fi
fi
[ "$(echo $TOOLS | wc -w)" -ge 2 ] || echo "NOTE only tested: $TOOLS (install both for full marks)"
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1

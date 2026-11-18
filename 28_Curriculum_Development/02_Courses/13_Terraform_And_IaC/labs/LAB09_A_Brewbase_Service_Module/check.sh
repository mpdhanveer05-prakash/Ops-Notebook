#!/usr/bin/env bash
# C13-LAB09 check: module repo has tags v1.0.0 and v1.1.0 plus README and CHANGELOG, the root pins a tag, four module
# instances run, and the upgraded root plans no changes. Destroys everything at the end unless KEEP=1.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab09}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

R="$LAB_DIR/module-repo"; ROOT="$LAB_DIR/root"
[ -d "$R/.git" ] || { fail "$R is not a git repository (run setup.sh)"; exit 1; }
TAGS="$(git -C "$R" tag)"
echo "$TAGS" | grep -qx 'v1.0.0' && pass "tag v1.0.0 exists" || fail "tag v1.0.0 missing"
echo "$TAGS" | grep -qx 'v1.1.0' && pass "tag v1.1.0 exists" || fail "tag v1.1.0 missing"
[ -f "$R/README.md" ] && [ -f "$R/CHANGELOG.md" ] && pass "module has README.md and CHANGELOG.md" || fail "README.md or CHANGELOG.md missing in the module"
for f in main.tf variables.tf outputs.tf versions.tf; do [ -f "$R/$f" ] || fail "module file $f missing"; done
grep -q 'validation' "$R/variables.tf" 2>/dev/null && pass "module validates its inputs" || fail "no validation block in the module"
grep -q 'description' "$R/variables.tf" 2>/dev/null && pass "module variables are described" || fail "module variables have no descriptions"

cd "$ROOT" || exit 1
grep -Eq '\?ref=v[0-9]+\.[0-9]+\.[0-9]+' main.tf && pass "root pins the module to a Git tag" || fail "root does not pin a module tag (?ref=vX.Y.Z)"
grep -q '?ref=v1.1.0' main.tf && pass "root consumes v1.1.0" || fail "root still consumes an older version"
if "$TF" init -input=false -no-color >/dev/null 2>&1; then pass "init"; else fail "init failed"; exit 1; fi
if "$TF" apply -auto-approve -input=false -no-color >/dev/null 2>&1; then pass "apply"; else fail "apply failed"; fi
N="$("$TF" state list 2>/dev/null | grep -c '^module\.svc\[.*\]\.docker_container\.this$' || true)"
[ "${N:-0}" -eq 4 ] && pass "four service module instances in state" || fail "$N service module instances (4 expected)"
sleep 3
RUN="$(docker ps --filter 'name=c13-lab09-' --filter status=running --format '{{.Names}}' | wc -l | tr -d ' ')"
[ "$RUN" -eq 4 ] && pass "four containers running" || fail "$RUN containers running"
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
RC=$?
[ "$RC" -eq 0 ] && pass "plan after the upgrade reports no changes" || fail "plan exit code $RC (0 expected)"

if [ "${KEEP:-0}" != "1" ]; then
  "$TF" destroy -auto-approve -input=false -no-color >/dev/null 2>&1
  [ -z "$(docker ps -aq --filter 'name=c13-lab09-')" ] && pass "destroy left no containers" || fail "containers left after destroy"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1

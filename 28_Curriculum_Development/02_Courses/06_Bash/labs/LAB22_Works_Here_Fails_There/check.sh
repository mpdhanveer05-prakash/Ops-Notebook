#!/usr/bin/env bash
# C06-LAB22 check: does a fresh clone of the toolkit install and pass its tests on a simulated clean machine,
# with each cause fixed in the toolkit and a 1.x release tag?
#   bash check.sh            check ~/c06-lab22/brewbase-ops (or $C06_LAB22_DIR/brewbase-ops)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
# Prints PASS/FAIL lines; exits 0 only if everything passes.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C06_LAB22_DIR:-$HOME/c06-lab22}
repo=$base/brewbase-ops
fails=0
pass() { echo "PASS $*"; }
fail() {
  echo "FAIL $*"
  fails=$((fails + 1))
}
ok_if() { # ok_if "message when true" "message when false" command...
  local yes=$1 no=$2
  shift 2
  if "$@"; then pass "$yes"; else fail "$no"; fi
}

if [[ ${1:-} == --cleaned ]]; then
  ok_if "$base is gone" "$base still exists" test ! -e "$base"
  exit $((fails > 0))
fi
[[ -d $repo/.git ]] || {
  echo "FAIL no repository at $repo (run setup.sh)"
  exit 1
}

# Causes fixed in the toolkit (committed: the clean machine sees only what is in Git).
tree() { git -C "$repo" grep -q "$@" HEAD -- bin lib; }
ok_if "no hard-coded /home path in bin/ or lib/" "a hard-coded /home path remains" bash -c "! git -C '$repo' grep -q '[/]home/' HEAD -- bin lib"
ok_if "no gawk-only asort/asorti/gensub" "a gawk-only awk function remains (mawk is Ubuntu's default awk)" \
  bash -c "! git -C '$repo' grep -qE 'asorti?\\(|gensub\\(' HEAD -- bin lib"
ok_if "no BSD-style sed -i ''" "sed -i '' remains (BSD syntax; GNU sed reads '' as the script)" \
  bash -c "! git -C '$repo' grep -qF \"sed -i ''\" HEAD -- bin lib"
ok_if "jq is declared in DEPENDENCIES" "jq is used but not declared in DEPENDENCIES" \
  bash -c "git -C '$repo' show HEAD:DEPENDENCIES | grep -qx jq"
if tree 'need_cmd jq'; then pass "jq is checked with need_cmd"; else fail "no need_cmd jq check before jq is used"; fi
ok_if "README declares supported platforms" "README does not declare supported platforms" \
  bash -c "git -C '$repo' show HEAD:README.md | grep -qi 'supported platforms'"
ok_if "a v1.x release tag exists" "no v1.x tag (git tag -a v1.0.0)" bash -c "git -C '$repo' tag -l 'v1.*' | grep -q ."
ok_if "CHANGELOG has a 1.x entry" "CHANGELOG has no 1.x entry" bash -c "git -C '$repo' show HEAD:CHANGELOG.md | grep -q '^## 1\\.'"
ok_if "working tree committed" "uncommitted changes (the clean machine only sees commits)" \
  bash -c "[[ -z \$(git -C '$repo' status --porcelain) ]]"

# The real test: a fresh clone on a simulated clean machine.
if out=$(bash "$here/files/cleanroom.sh" "$repo" 2>&1); then
  pass "make install test passes on the simulated clean machine"
else
  fail "the clean machine fails; last lines:"
  tail -n 15 <<<"$out" | sed 's/^/INFO   /'
fi

exit $((fails > 0))

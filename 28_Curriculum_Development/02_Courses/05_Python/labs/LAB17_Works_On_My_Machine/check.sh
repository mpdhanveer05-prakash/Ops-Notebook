#!/usr/bin/env bash
# C05-LAB17 check: the committed repository installs and passes lint and tests from a fresh clone with one command.
#   bash check.sh            check ~/c05-lab17/brewctl (or $C05_LAB17_DIR/brewctl)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
set -euo pipefail
base=${C05_LAB17_DIR:-$HOME/c05-lab17}
repo=$base/brewctl
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -d $repo/.git ]] || { echo "FAIL no repository at $repo (run setup.sh)"; exit 1; }
if [[ -d $base/tools/bin ]]; then export PATH="$base/tools/bin:$PATH"; else export PATH="$base/tools/Scripts:$PATH"; fi
tracked() { git -C "$repo" cat-file -e "HEAD:$1" 2>/dev/null; }

# Fault 3: a top-level file named like an imported module shadows it (the current directory comes first on sys.path).
shadow=""
for m in requests json logging yaml pytest responses brewctl; do
  if tracked "$m.py"; then shadow+=" $m.py"; fi
done
if [[ -z $shadow ]]; then pass "no top-level file shadows an imported module"; else fail "shadowing file(s) committed:$shadow"; fi

# Fault 1: the job must not depend on whichever python3 is first on PATH.
if git -C "$repo" show HEAD:scripts/nightly-report | grep -Eq '(^|[^/.])python3? -m|/usr/bin/python'; then
  fail "scripts/nightly-report still runs a bare/system python3 instead of the project's venv"
else
  pass "scripts/nightly-report does not use a bare python3"
fi

# Fault 2: a lock file pins every package, transitive ones included.
if tracked uv.lock && git -C "$repo" show HEAD:uv.lock | grep -q 'name = "urllib3"'; then
  pass "uv.lock committed and pins transitive dependencies (urllib3 present)"
elif tracked requirements.lock && git -C "$repo" show HEAD:requirements.lock | grep -q '^urllib3==.*' \
  && git -C "$repo" show HEAD:requirements.lock | grep -q -- '--hash=sha256:'; then
  pass "requirements.lock committed with hashes and transitive pins"
else
  fail "no committed lock file pinning transitive dependencies (uv.lock or requirements.lock with hashes)"
fi

# Quality gate: pre-commit configuration with ruff hooks.
if tracked .pre-commit-config.yaml && git -C "$repo" show HEAD:.pre-commit-config.yaml | grep -q 'ruff-format' \
  && git -C "$repo" show HEAD:.pre-commit-config.yaml | grep -Eq 'id: ruff(-check)?$'; then
  pass ".pre-commit-config.yaml runs ruff check and ruff format"
else
  fail ".pre-commit-config.yaml with ruff-check and ruff-format hooks is not committed"
fi

# The real test: a fresh clone, one command.
clean=$(mktemp -d)
trap 'rm -rf "$clean"' EXIT
git clone --quiet "$repo" "$clean/brewctl"
if (cd "$clean/brewctl" && env -u VIRTUAL_ENV bash ./bootstrap.sh) >"$base/clean-clone.log" 2>&1; then
  pass "fresh clone: ./bootstrap.sh installs, lints and passes the tests"
  if out=$(env -u VIRTUAL_ENV "$clean/brewctl/scripts/nightly-report" "$clean/brewctl/data/access.log" 2>&1) \
    && grep -q '"status": "WARN"' <<<"$out"; then
    pass "fresh clone: scripts/nightly-report runs with the project's environment"
  else
    fail "fresh clone: scripts/nightly-report failed: $(tail -n 1 <<<"$out")"
  fi
else
  fail "fresh clone: ./bootstrap.sh failed (last lines below; full log in $base/clean-clone.log)"
  tail -n 5 "$base/clean-clone.log"
fi
exit $((fails > 0))

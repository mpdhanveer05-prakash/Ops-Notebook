#!/usr/bin/env bash
# C05-LAB18 check: the tagged commit builds a wheel with an entry point and package data; the wheel installs with
# pipx into an empty environment; brewctl --version run outside the source tree matches the Git tag.
#   bash check.sh            check ~/c05-lab18/brewctl (or $C05_LAB18_DIR/brewctl)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB18_DIR:-$HOME/c05-lab18}
repo=$base/brewctl
fails=0
pass() { echo "PASS $*"; }
fail() {
  echo "FAIL $*"
  fails=$((fails + 1))
}

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -d $repo/.git ]] || {
  echo "FAIL no repository at $repo (run setup.sh)"
  exit 1
}
if [[ -x $base/tools/bin/python ]]; then tpy=$base/tools/bin/python; else tpy=$base/tools/Scripts/python.exe; fi

tag=$(git -C "$repo" describe --tags --abbrev=0 2>/dev/null || true)
if [[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  pass "release tag $tag"
else
  fail "no vX.Y.Z tag found"
  exit 1
fi
want=${tag#v}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone --quiet --branch "$tag" "$repo" "$work/src" 2>/dev/null
if git -C "$work/src" ls-files | grep -q '^src/brewctl/__init__.py$'; then pass "src layout"; else fail "package is not under src/brewctl"; fi

if "$tpy" -m build --outdir "$work/dist" "$work/src" >"$base/build.log" 2>&1; then
  pass "python -m build produced: $(cd "$work/dist" && ls | tr '\n' ' ')"
else
  fail "build failed (see $base/build.log)"
  tail -n 5 "$base/build.log"
  exit 1
fi
whl=$(ls "$work"/dist/*.whl 2>/dev/null | head -n 1 || true)
if ls "$work"/dist/*.tar.gz >/dev/null 2>&1; then pass "sdist built"; else fail "no sdist (.tar.gz) built"; fi
if [[ $(basename "${whl:-none}") == "brewctl-$want-py3-none-any.whl" ]]; then
  pass "pure-Python wheel named for version $want"
else
  fail "wheel name $(basename "${whl:-none}") does not match brewctl-$want-py3-none-any.whl"
fi

inspect=$("$tpy" "$here/files/inspect_wheel.py" "$whl")
if grep -qx defaults <<<"$inspect"; then pass "wheel contains package data brewctl/defaults.toml"; else fail "brewctl/defaults.toml missing from the wheel"; fi
if grep -qx entry <<<"$inspect"; then pass "wheel declares console script brewctl = brewctl.cli:main"; else fail "no [project.scripts] brewctl entry point in the wheel"; fi
if grep -qx no-tests <<<"$inspect"; then pass "tests are not shipped inside the wheel"; else fail "tests/ was packaged into the wheel"; fi

# Install from the wheel alone, in an empty pipx home, and run from a directory without the source tree.
export PIPX_HOME=$work/pipx PIPX_BIN_DIR=$work/bin PIPX_MAN_DIR=$work/man
mkdir -p "$work/elsewhere"
if (cd "$work/elsewhere" && "$tpy" -m pipx install --quiet "$whl") >"$base/pipx.log" 2>&1; then
  pass "pipx installed the wheel into an isolated environment"
else
  fail "pipx install failed (see $base/pipx.log)"
  tail -n 5 "$base/pipx.log"
fi
exe=$work/bin/brewctl
[[ -x $exe ]] || exe=$work/bin/brewctl.exe
got=$(cd "$work/elsewhere" && "$exe" --version 2>&1 || true)
got=${got%$'\r'}
if [[ $got == "brewctl $want" ]]; then
  pass "brewctl --version prints '$got', matching tag $tag"
else
  fail "brewctl --version printed '$got', expected 'brewctl $want'"
fi
cp "$work/src/data/access.log" "$work/elsewhere/access.log"
out=$(cd "$work/elsewhere" && "$exe" --output json logs report access.log 2>&1 || true)
if grep -q '"status": "WARN"' <<<"$out"; then
  pass "installed brewctl reads its packaged defaults (status WARN at 1.0%)"
else
  fail "installed brewctl logs report failed: $(tail -n 1 <<<"$out")"
fi
exit $((fails > 0))

#!/usr/bin/env bash
# C05-LAB22 check: tests, lint, types, the acceptance suite against the mock Brewbase, a wheel that installs
# into a clean environment, and the documents the on-call reader needs.
#   bash check.sh            check ~/c05-lab22/brewops (or $C05_LAB22_DIR/brewops)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
# The acceptance suite starts and stops its own mock on port $BREWOPS_LAB_PORT (default 18080..18083).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB22_DIR:-$HOME/c05-lab22}
proj=$base/brewops
port=${BREWOPS_LAB_PORT:-18080}
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -d $proj ]] || { echo "FAIL no project at $proj (run setup.sh)"; exit 1; }
if [[ -x $proj/.venv/bin/python ]]; then py=$proj/.venv/bin/python; vbin=bin; else py=$proj/.venv/Scripts/python.exe; vbin=Scripts; fi
cd "$proj"

if "$py" -m pytest -q -p no:cacheprovider >"$base/pytest.out" 2>&1; then pass "pytest passes ($(tail -n 1 "$base/pytest.out"))"
else fail "pytest failed (see $base/pytest.out)"; tail -n 12 "$base/pytest.out"; fi
n_tests=$(grep -c '^def test_' tests/*.py | awk -F: '{s+=$2} END {print s+0}')
if [[ $n_tests -ge 8 ]]; then pass "at least 8 test functions ($n_tests)"; else fail "only $n_tests test functions (expected 8 or more)"; fi
if "$py" -m ruff check src tests >"$base/ruff.out" 2>&1; then pass "ruff finds no problems"; else fail "ruff reported problems (see $base/ruff.out)"; fi
if "$py" -m mypy >"$base/mypy.out" 2>&1; then pass "mypy strict finds no problems"; else fail "mypy reported problems (see $base/mypy.out)"; fi

if "$py" "$here/files/acceptance.py" --base-port "$port" >"$base/acceptance.out" 2>&1; then
  pass "acceptance suite passes ($(grep -c '^PASS' "$base/acceptance.out") criteria)"
else
  fail "acceptance suite has failures:"; grep '^FAIL' "$base/acceptance.out" || tail -n 10 "$base/acceptance.out"
fi

# Wheel: build here, install into a brand-new environment from the wheel only, run from another directory.
rm -rf "$base/dist" "$base/clean-venv"
if "$py" -m pip wheel --quiet --disable-pip-version-check --no-deps --no-build-isolation -w "$base/dist" . >"$base/wheel.out" 2>&1; then
  whl=$(ls "$base"/dist/brewops-*.whl 2>/dev/null | head -n 1)
  pass "wheel built: $(basename "${whl:-none}")"
  "$py" -m venv "$base/clean-venv"
  cpy=$base/clean-venv/$vbin/python
  [[ -x $cpy || -f $cpy ]] || cpy=$base/clean-venv/Scripts/python.exe
  if "$cpy" -m pip install --quiet --disable-pip-version-check --no-index --find-links "$base/wheelhouse" --find-links "$base/dist" brewops >"$base/install.out" 2>&1; then
    ver=$(cd / && "$cpy" -m brewops.cli --version 2>&1 || true)
    if [[ $ver == "brewops 0.1.0" ]]; then pass "installed from the wheel in a clean environment: $ver"; else fail "clean install printed '$ver' (expected 'brewops 0.1.0')"; fi
  else
    fail "wheel did not install into a clean environment (see $base/install.out)"
  fi
else
  fail "wheel build failed (see $base/wheel.out)"
fi

# Documents
for doc in README.md DESIGN.md; do
  if [[ -f $doc ]]; then pass "$doc exists"; else fail "$doc is missing"; fi
done
if [[ -f README.md ]]; then
  for word in "Install" "Configuration" "Exit codes" "Failure modes"; do
    if grep -qi "^#.*$word" README.md; then pass "README has a '$word' section"; else fail "README has no '$word' section"; fi
  done
fi
if [[ -f DESIGN.md ]]; then
  words=$(wc -w <DESIGN.md)
  if [[ $words -ge 120 ]]; then pass "DESIGN.md has $words words"; else fail "DESIGN.md has $words words (expected 120 or more)"; fi
fi
exit $((fails > 0))

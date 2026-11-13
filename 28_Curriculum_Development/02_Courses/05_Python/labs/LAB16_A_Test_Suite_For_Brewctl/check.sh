#!/usr/bin/env bash
# C05-LAB16 check: tests pass with sockets disabled, branch coverage >= 80 percent, each area has a test file,
# and an off-by-one mutation in thresholds.py makes the suite fail.
#   bash check.sh            check ~/c05-lab16/brewctl (or $C05_LAB16_DIR/brewctl)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
set -euo pipefail
base=${C05_LAB16_DIR:-$HOME/c05-lab16}
proj=$base/brewctl
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -d $proj ]] || { echo "FAIL no project at $proj (run setup.sh)"; exit 1; }
if [[ -x $proj/.venv/bin/python ]]; then py=$proj/.venv/bin/python; else py=$proj/.venv/Scripts/python.exe; fi

for area in logparse thresholds client cli; do
  if [[ -f $proj/tests/test_$area.py ]]; then pass "tests/test_$area.py exists"; else fail "tests/test_$area.py missing"; fi
done

cd "$proj"
if "$py" -m pytest -q --disable-socket --cov=brewctl --cov-branch --cov-fail-under=80 -p no:cacheprovider >"$base/pytest.out" 2>&1; then
  pass "tests pass offline with branch coverage >= 80% ($(grep -o 'Total coverage: [0-9.]*%' "$base/pytest.out"))"
else
  fail "tests failed or coverage below 80% (see $base/pytest.out)"; tail -n 15 "$base/pytest.out"
fi

# Mutation: make the WARN boundary exclusive (>= becomes >). A good suite must notice.
mut=$(mktemp -d)
cp -r "$proj/src" "$proj/tests" "$proj/pyproject.toml" "$mut/"
sed -i 's/if value >= warn:/if value > warn:/' "$mut/src/brewctl/thresholds.py"
if ! grep -q 'value > warn' "$mut/src/brewctl/thresholds.py"; then
  fail "could not apply the mutation (was thresholds.py changed?)"
elif (cd "$mut" && PYTHONPATH=src "$py" -m pytest -q --disable-socket -p no:cacheprovider -p no:cov >/dev/null 2>&1); then
  fail "the off-by-one mutation in classify() was NOT caught: add a test at exactly the warn threshold"
else
  pass "the off-by-one mutation in classify() is caught"
fi
rm -rf "$mut"
exit $((fails > 0))

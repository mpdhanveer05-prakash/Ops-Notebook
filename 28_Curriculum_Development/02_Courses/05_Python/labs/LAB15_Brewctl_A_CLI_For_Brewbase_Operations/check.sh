#!/usr/bin/env bash
# C05-LAB15 check: runs the contract script (exit codes, output streams, precedence) against your brewctl.
#   bash check.sh            check ~/c05-lab15/brewctl (or $C05_LAB15_DIR/brewctl)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
set -euo pipefail
base=${C05_LAB15_DIR:-$HOME/c05-lab15}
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
cd "$proj"

if "$py" -m brewctl.cli --help >"$base/help.txt" 2>&1 && grep -q orders "$base/help.txt" && grep -q health "$base/help.txt" && grep -q logs "$base/help.txt"; then
  pass "brewctl --help documents orders, health and logs"
else
  fail "brewctl --help does not document every command"
fi

run_contract() {  # $1 = module name
  local out="$base/contract-$1.txt"
  if BREWCTL_CMD="$py -m brewctl.$1" PYTHON="$py" bash "$base/contract.sh" data/access.log >"$out" 2>&1; then
    pass "contract script passes for brewctl.$1 ($(grep -c '^PASS' "$out") checks)"
  else
    fail "contract script failed for brewctl.$1 (full output: $out)"
    grep '^FAIL' "$out" | head -n 12
  fi
}
run_contract cli
if [[ -f src/brewctl/cli_typer.py ]]; then
  run_contract cli_typer
else
  echo "SKIP stretch: no src/brewctl/cli_typer.py (the Typer version is optional)"
fi
exit $((fails > 0))

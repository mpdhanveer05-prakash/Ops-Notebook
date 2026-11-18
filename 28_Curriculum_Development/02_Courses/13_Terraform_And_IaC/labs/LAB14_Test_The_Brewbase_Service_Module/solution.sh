#!/usr/bin/env bash
# What a learner would type: add the plan-mode tests and the apply-mode test.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${C13_LAB14_DIR:-$HOME/c13-lab14}"
[ -d "$WORK" ] || bash "$HERE/setup.sh"
mkdir -p "$WORK/tests"
cp "$HERE/files/solution/tests/"*.tftest.hcl "$WORK/tests/"
mkdir -p "$WORK/integration"
cp "$HERE/files/solution/integration/"*.tftest.hcl "$WORK/integration/"
echo "Tests copied to $WORK/tests and $WORK/integration."

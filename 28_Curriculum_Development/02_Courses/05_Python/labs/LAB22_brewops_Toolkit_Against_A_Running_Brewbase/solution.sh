#!/usr/bin/env bash
# C05-LAB22 reference solution: install the reference modules, tests and documents into the learner's project.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB22_DIR:-$HOME/c05-lab22}
src=$here/files/solution
cp "$src"/src/brewops/*.py "$base/brewops/src/brewops/"
cp "$src"/tests/*.py "$base/brewops/tests/"
cp "$src"/README.md "$src"/DESIGN.md "$base/brewops/"
echo "reference solution copied to $base/brewops"

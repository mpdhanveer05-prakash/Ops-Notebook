#!/usr/bin/env bash
# C05-LAB16 reference solution: install the reference test suite into the learner's project.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB16_DIR:-$HOME/c05-lab16}
cp "$here"/files/reference_tests/*.py "$base/brewctl/tests/"
echo "reference tests copied to $base/brewctl/tests"

#!/usr/bin/env bash
# C06-LAB21 reference solution: install the reference suite (29 tests) into the work directory.
#   bash solution.sh
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=${C06_LAB21_DIR:-$HOME/c06-lab21}
cp "$here"/files/reference-tests/*.bats "$here/files/reference-tests/test_helper.bash" "$work/tests/"
"$work/tests/test_helper/bats-core/bin/bats" "$work/tests"

#!/usr/bin/env bash
# C05-LAB20 reference solution: replace the starter with the finished cloudaudit.py and its tests.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB20_DIR:-$HOME/c05-lab20}
[[ -d $base/work ]] || { echo "run setup.sh first" >&2; exit 1; }
cp "$here/files/solution/cloudaudit.py" "$base/work/cloudaudit.py"
cp "$here/files/solution/tests/test_audit.py" "$base/work/tests/test_audit.py"
echo "solution copied to $base/work"

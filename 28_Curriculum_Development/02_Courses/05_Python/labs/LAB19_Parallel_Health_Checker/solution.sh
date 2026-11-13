#!/usr/bin/env bash
# C05-LAB19 reference solution: replace the starter with the finished healthcheck.py.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB19_DIR:-$HOME/c05-lab19}
[[ -d $base/work ]] || { echo "run setup.sh first" >&2; exit 1; }
cp "$here/files/solution/healthcheck.py" "$base/work/healthcheck.py"
echo "solution copied to $base/work/healthcheck.py"

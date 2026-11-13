#!/usr/bin/env bash
# C05-LAB09 reference solution: install the finished svc_health.py into ~/c05-lab09.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab09"
mkdir -p "$work"
cp "$here/files/solution/svc_health.py" "$work/svc_health.py"
python3 "$work/svc_health.py" c05-demo-web || true

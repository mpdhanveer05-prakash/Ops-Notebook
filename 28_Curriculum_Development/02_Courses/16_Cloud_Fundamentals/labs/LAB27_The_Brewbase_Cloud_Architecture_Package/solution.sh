#!/usr/bin/env bash
# C16-LAB27 reference solution: install the reference package into the workspace.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=${C16_LAB27_DIR:-$HOME/c16-lab27}
[[ -d $work/package ]] || { echo "run setup.sh first" >&2; exit 1; }
cp "$here"/files/reference_package/* "$work/package/"
echo "Reference package installed in $work/package"

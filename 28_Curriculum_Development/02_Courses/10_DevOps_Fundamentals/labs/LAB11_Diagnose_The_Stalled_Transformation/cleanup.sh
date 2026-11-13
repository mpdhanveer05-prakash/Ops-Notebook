#!/usr/bin/env bash
# C10-LAB11 cleanup: remove the work folder.
set -euo pipefail
base=${C10_LAB11_DIR:-$HOME/c10-lab11}
rm -rf "$base"
echo "removed $base"

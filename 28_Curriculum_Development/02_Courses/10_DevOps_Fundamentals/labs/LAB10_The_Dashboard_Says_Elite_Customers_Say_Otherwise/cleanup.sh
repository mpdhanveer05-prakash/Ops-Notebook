#!/usr/bin/env bash
# C10-LAB10 cleanup: remove the work folder.
set -euo pipefail
base=${C10_LAB10_DIR:-$HOME/c10-lab10}
rm -rf "$base"
echo "removed $base"

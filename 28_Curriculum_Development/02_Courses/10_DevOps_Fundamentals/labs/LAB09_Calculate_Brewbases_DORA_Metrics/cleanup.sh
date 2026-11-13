#!/usr/bin/env bash
# C10-LAB09 cleanup: remove the work folder.
set -euo pipefail
base=${C10_LAB09_DIR:-$HOME/c10-lab09}
rm -rf "$base"
echo "removed $base"

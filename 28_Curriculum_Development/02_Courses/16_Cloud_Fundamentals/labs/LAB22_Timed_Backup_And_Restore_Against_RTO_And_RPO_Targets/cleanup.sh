#!/usr/bin/env bash
# C16-LAB22 cleanup: remove the working directory (no processes were started).
set -euo pipefail
base=${C16_LAB22_DIR:-$HOME/c16-lab22}
rm -rf "$base"
echo "removed $base"

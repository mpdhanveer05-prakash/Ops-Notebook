#!/usr/bin/env bash
# C16-LAB16 cleanup: remove ~/c16-lab16.
set -euo pipefail
base=${C16_LAB16_DIR:-$HOME/c16-lab16}
rm -rf "$base"
echo "Removed $base"

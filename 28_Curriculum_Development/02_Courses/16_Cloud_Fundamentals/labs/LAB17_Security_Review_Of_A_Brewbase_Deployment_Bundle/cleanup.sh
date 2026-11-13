#!/usr/bin/env bash
# C16-LAB17 cleanup: remove ~/c16-lab17 (including the demo keys).
set -euo pipefail
base=${C16_LAB17_DIR:-$HOME/c16-lab17}
rm -rf "$base"
echo "Removed $base"

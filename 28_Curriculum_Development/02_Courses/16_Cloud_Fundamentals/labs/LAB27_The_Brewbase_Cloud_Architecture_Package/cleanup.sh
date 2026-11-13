#!/usr/bin/env bash
# C16-LAB27 cleanup: remove the workspace. Nothing was created in any cloud.
set -euo pipefail
rm -rf "${C16_LAB27_DIR:-$HOME/c16-lab27}"
echo "Removed ${C16_LAB27_DIR:-$HOME/c16-lab27}"

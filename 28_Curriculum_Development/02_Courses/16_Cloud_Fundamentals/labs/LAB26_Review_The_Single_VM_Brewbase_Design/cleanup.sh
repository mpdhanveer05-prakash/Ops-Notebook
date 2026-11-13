#!/usr/bin/env bash
# C16-LAB26 cleanup: remove the workspace. Nothing was created in any cloud.
set -euo pipefail
rm -rf "${C16_LAB26_DIR:-$HOME/c16-lab26}"
echo "Removed ${C16_LAB26_DIR:-$HOME/c16-lab26}"

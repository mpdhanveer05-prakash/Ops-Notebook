#!/usr/bin/env bash
# C06-LAB22 cleanup: remove the work directory (the packages installed by setup.sh stay).
#   bash cleanup.sh
set -euo pipefail
base=${C06_LAB22_DIR:-$HOME/c06-lab22}
rm -rf -- "$base"
echo "cleanup: removed $base"

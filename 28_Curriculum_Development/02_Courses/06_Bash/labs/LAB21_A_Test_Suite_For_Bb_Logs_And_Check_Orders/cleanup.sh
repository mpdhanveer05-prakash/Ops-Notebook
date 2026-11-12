#!/usr/bin/env bash
# C06-LAB21 cleanup: remove the work directory.
#   bash cleanup.sh
set -euo pipefail
work=${C06_LAB21_DIR:-$HOME/c06-lab21}
rm -rf -- "$work"
echo "cleanup: removed $work"

#!/usr/bin/env bash
# C16-LAB25 cleanup: remove the work directory. Nothing was created in any cloud.
set -euo pipefail
work=${C16_LAB25_DIR:-$HOME/c16-lab25}
rm -rf "$work"
echo "Removed $work"

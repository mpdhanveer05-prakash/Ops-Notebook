#!/usr/bin/env bash
# C05-LAB16 cleanup: remove the work directory (project, virtual environment, outputs).
set -euo pipefail
base=${C05_LAB16_DIR:-$HOME/c05-lab16}
rm -rf "$base"
echo "removed $base"

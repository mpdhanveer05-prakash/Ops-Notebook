#!/usr/bin/env bash
# C05-LAB22 cleanup: stop any mock left running by this lab and remove the work directory.
set -euo pipefail
base=${C05_LAB22_DIR:-$HOME/c05-lab22}
if [[ -f $base/mock.pid ]]; then
  kill "$(cat "$base/mock.pid")" 2>/dev/null || true
fi
rm -rf "$base"
echo "removed $base"

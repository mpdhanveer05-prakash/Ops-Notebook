#!/usr/bin/env bash
# C05-LAB19 cleanup: stop a mock fleet left running by hand and remove the work directory.
set -euo pipefail
base=${C05_LAB19_DIR:-$HOME/c05-lab19}
if [[ -f $base/mock.pid ]]; then kill "$(cat "$base/mock.pid")" 2>/dev/null || true; fi
rm -rf "$base"
echo "removed $base"

#!/usr/bin/env bash
# C05-LAB15 cleanup: stop any mock server left running and remove the work directory.
set -euo pipefail
base=${C05_LAB15_DIR:-$HOME/c05-lab15}
if [[ -f $base/mock.pid ]]; then
  kill "$(cat "$base/mock.pid")" 2>/dev/null || true
fi
rm -rf "$base"
echo "removed $base"

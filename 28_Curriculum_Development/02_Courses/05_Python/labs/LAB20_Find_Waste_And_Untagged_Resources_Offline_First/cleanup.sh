#!/usr/bin/env bash
# C05-LAB20 cleanup: stop a moto server left running by hand and remove the work directory.
set -euo pipefail
base=${C05_LAB20_DIR:-$HOME/c05-lab20}
if [[ -f $base/moto.pid ]]; then kill "$(cat "$base/moto.pid")" 2>/dev/null || true; fi
rm -rf "$base"
echo "removed $base"

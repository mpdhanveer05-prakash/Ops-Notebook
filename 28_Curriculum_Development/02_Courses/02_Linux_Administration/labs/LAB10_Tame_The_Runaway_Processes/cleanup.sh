#!/usr/bin/env bash
# C02-LAB10 cleanup: stop every lab process and remove ~/c02-lab10. Verify with: bash check.sh --cleaned
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c02-lab10}"
pkill -KILL -f 'c02lab10_(hog|stubborn|spawner|export)' 2>/dev/null || true
sleep 1
rm -rf "$LAB_DIR"
echo "cleanup: done"

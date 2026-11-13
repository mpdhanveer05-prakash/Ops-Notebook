#!/usr/bin/env bash
# C10-LAB12 cleanup: remove the local rehearsal folder. (The GitHub repository you made for Part B is yours to delete in its Settings.)
set -euo pipefail
base=${C10_LAB12_DIR:-$HOME/c10-lab12}
rm -rf "$base"
echo "removed $base"

#!/usr/bin/env bash
# C16-LAB18 cleanup: remove ~/c16-lab18.
set -euo pipefail
base=${C16_LAB18_DIR:-$HOME/c16-lab18}
chmod -R u+w "$base" 2>/dev/null || true
rm -rf "$base"
echo "Removed $base"

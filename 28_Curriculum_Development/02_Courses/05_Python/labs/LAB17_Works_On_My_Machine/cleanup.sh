#!/usr/bin/env bash
# C05-LAB17 cleanup: remove the repository, the tools venv and logs.
set -euo pipefail
base=${C05_LAB17_DIR:-$HOME/c05-lab17}
rm -rf "$base"
echo "removed $base"

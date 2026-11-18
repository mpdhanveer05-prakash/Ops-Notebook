#!/usr/bin/env bash
# C11-LAB03 cleanup: remove the local folder (delete the GitHub repository yourself).
set -euo pipefail
rm -rf "${LAB_DIR:-$HOME/c11-lab03}"
echo "cleanup: done"

#!/usr/bin/env bash
# C06-LAB06 cleanup: remove ~/c06-lab06 (check.sh's own temporary folders remove themselves).
# Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c06-lab06"
echo "C06-LAB06 removed ~/c06-lab06"

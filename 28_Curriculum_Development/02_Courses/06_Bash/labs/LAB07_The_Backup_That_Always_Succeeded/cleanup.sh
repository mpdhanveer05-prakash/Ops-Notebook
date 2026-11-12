#!/usr/bin/env bash
# C06-LAB07 cleanup: remove ~/c06-lab07.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c06-lab07"
echo "C06-LAB07 removed ~/c06-lab07"

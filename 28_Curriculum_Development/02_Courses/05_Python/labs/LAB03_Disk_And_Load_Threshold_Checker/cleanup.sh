#!/usr/bin/env bash
# C05-LAB03 cleanup: remove ~/c05-lab03.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c05-lab03"
echo "C05-LAB03 removed ~/c05-lab03"

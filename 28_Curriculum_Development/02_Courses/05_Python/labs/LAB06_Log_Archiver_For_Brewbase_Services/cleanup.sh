#!/usr/bin/env bash
# C05-LAB06 cleanup: remove ~/c05-lab06.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c05-lab06"
echo "C05-LAB06 removed ~/c05-lab06"

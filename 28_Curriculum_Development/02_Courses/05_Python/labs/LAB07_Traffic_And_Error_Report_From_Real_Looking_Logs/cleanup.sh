#!/usr/bin/env bash
# C05-LAB07 cleanup: remove ~/c05-lab07.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c05-lab07"
echo "C05-LAB07 removed ~/c05-lab07"

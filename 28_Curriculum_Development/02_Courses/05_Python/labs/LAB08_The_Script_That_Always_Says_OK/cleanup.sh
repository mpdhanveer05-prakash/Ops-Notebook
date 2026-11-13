#!/usr/bin/env bash
# C05-LAB08 cleanup: remove ~/c05-lab08.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c05-lab08"
echo "C05-LAB08 removed ~/c05-lab08"

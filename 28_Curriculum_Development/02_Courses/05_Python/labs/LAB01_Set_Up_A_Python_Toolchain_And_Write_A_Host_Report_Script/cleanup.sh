#!/usr/bin/env bash
# C05-LAB01 cleanup: remove ~/c05-lab01.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c05-lab01"
echo "C05-LAB01 removed ~/c05-lab01"

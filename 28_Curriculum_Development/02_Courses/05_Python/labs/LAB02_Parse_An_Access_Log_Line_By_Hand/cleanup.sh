#!/usr/bin/env bash
# C05-LAB02 cleanup: remove ~/c05-lab02.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c05-lab02"
echo "C05-LAB02 removed ~/c05-lab02"

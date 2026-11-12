#!/usr/bin/env bash
# C06-LAB02 cleanup: remove ~/c06-lab02.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c06-lab02"
echo "C06-LAB02 removed ~/c06-lab02"

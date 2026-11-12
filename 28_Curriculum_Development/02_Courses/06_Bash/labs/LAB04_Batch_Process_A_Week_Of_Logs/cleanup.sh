#!/usr/bin/env bash
# C06-LAB04 cleanup: remove ~/c06-lab04.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c06-lab04"
echo "C06-LAB04 removed ~/c06-lab04"

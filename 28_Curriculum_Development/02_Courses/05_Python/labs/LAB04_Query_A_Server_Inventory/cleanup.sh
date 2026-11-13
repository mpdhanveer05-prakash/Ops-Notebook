#!/usr/bin/env bash
# C05-LAB04 cleanup: remove ~/c05-lab04.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c05-lab04"
echo "C05-LAB04 removed ~/c05-lab04"

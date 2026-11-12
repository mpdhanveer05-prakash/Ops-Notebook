#!/usr/bin/env bash
# C06-LAB05 cleanup: remove ~/c06-lab05.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c06-lab05"
echo "C06-LAB05 removed ~/c06-lab05"

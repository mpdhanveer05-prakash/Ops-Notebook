#!/usr/bin/env bash
# C05-LAB05 cleanup: remove ~/c05-lab05.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "${HOME:?}/c05-lab05"
echo "C05-LAB05 removed ~/c05-lab05"

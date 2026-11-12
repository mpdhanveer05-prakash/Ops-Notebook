#!/usr/bin/env bash
# C06-LAB01 cleanup: remove ~/c06-lab01.  Verify with: bash check.sh --cleaned
set -euo pipefail
rm -rf "$HOME/c06-lab01"
echo "C06-LAB01 removed ~/c06-lab01"

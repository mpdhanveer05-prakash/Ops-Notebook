#!/usr/bin/env bash
# C01-LAB13 cleanup: remove the lab's work directory.
set -euo pipefail

WORK="$HOME/c01-lab13"
rm -rf "$WORK"
echo "Removed $WORK"

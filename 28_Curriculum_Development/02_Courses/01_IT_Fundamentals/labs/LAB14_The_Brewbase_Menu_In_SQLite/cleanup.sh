#!/usr/bin/env bash
# C01-LAB14 cleanup: remove the lab's work directory (the sqlite3 package is left installed;
# remove it with "sudo apt remove sqlite3" if you want to).
set -euo pipefail

WORK="$HOME/c01-lab14"
rm -rf "$WORK"
echo "Removed $WORK"

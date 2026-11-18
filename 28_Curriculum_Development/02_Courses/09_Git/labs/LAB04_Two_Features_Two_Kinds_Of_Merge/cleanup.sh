#!/usr/bin/env bash
# C09-LAB04 cleanup.sh — remove all lab work directories
set -euo pipefail

WORKDIR="$HOME/c09-work/lab04"
if [[ -d "$WORKDIR" ]]; then
  echo "==> Removing $WORKDIR"
  rm -rf "$WORKDIR"
  echo "    Done."
else
  echo "==> Nothing to remove (directory not found: $WORKDIR)"
fi

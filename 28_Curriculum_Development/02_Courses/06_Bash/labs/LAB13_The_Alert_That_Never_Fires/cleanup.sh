#!/usr/bin/env bash
# C06-LAB13 cleanup: stop any monitor left running and remove ~/c06-lab13.
set -euo pipefail
pkill -f "c06-lab13/monitor.sh" 2>/dev/null || true
rm -rf "$HOME/c06-lab13"
echo "removed $HOME/c06-lab13"

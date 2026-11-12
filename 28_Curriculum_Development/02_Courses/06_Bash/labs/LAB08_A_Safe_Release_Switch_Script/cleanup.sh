#!/usr/bin/env bash
# C06-LAB08 cleanup: stop a test server started from ~/c06-lab08 and remove ~/c06-lab08.
# Verify with: bash check.sh --cleaned
set -euo pipefail
pkill -f "c06-lab08/release_server.py" 2>/dev/null || true
rm -rf "${HOME:?}/c06-lab08"
echo "C06-LAB08 removed ~/c06-lab08"

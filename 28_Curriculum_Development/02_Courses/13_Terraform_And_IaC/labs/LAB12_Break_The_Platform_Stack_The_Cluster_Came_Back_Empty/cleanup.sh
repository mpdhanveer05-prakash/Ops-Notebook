#!/usr/bin/env bash
set -euo pipefail
WORK="${C13_LAB12_DIR:-$HOME/c13-lab12}"
if command -v kind >/dev/null 2>&1; then
  for c in c13lab12 c13lab12-b; do kind delete cluster --name "$c" >/dev/null 2>&1 || true; done
fi
rm -rf "$WORK"
echo "Removed clusters c13lab12, c13lab12-b and $WORK"

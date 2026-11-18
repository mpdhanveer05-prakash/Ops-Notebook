#!/usr/bin/env bash
# Injects the broken pull request: the baseline configuration, no policy yet.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${C13_LAB15_DIR:-$HOME/c13-lab15}"
mkdir -p "$WORK/policy"
cp "$HERE/files/baseline/main.tf" "$WORK/main.tf"
echo "Baseline copied to $WORK. The gate should be failing: run check.sh."

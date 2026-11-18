#!/usr/bin/env bash
# Reference fix: hardened configuration plus the tag policy and its tests.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${C13_LAB15_DIR:-$HOME/c13-lab15}"
[ -d "$WORK" ] || bash "$HERE/setup.sh"
cp "$HERE/files/solution/main.tf" "$WORK/main.tf"
mkdir -p "$WORK/policy"
cp "$HERE/files/policy/tags.rego" "$HERE/files/policy/tags_test.rego" "$WORK/policy/"
echo "Solution files copied to $WORK."

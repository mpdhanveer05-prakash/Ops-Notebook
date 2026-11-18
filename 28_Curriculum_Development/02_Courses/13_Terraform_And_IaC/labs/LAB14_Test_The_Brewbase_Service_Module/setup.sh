#!/usr/bin/env bash
# Creates the starting state: the module without any tests, in ~/c13-lab14.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${C13_LAB14_DIR:-$HOME/c13-lab14}"
mkdir -p "$WORK"
cp -r "$HERE/files/module/." "$WORK/"
rm -rf "$WORK/tests"
mkdir -p "$WORK/tests"
echo "Starting module copied to $WORK (no tests yet)."

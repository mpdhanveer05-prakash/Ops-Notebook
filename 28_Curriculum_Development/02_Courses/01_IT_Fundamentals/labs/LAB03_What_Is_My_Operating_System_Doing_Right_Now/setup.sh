#!/usr/bin/env bash
# C01-LAB03 setup (Linux host path): create the lab folder with an empty profile and confirm the tools exist.
# Safe to run more than once: an existing os-profile.txt is kept. Does not need root.
set -euo pipefail

LAB_DIR="${C01_LAB03_DIR:-$HOME/c01-lab03}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

missing=0
for tool in uname ps who awk sed readlink; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "MISSING tool: $tool"
    missing=1
  fi
done
if [ "$missing" -ne 0 ]; then
  echo "Install the missing tools (on Ubuntu: sudo apt install procps coreutils gawk) and run setup again."
  exit 1
fi

mkdir -p "$LAB_DIR"
if [ ! -f "$LAB_DIR/os-profile.txt" ]; then
  cp "$HERE/files/os-profile-template.txt" "$LAB_DIR/os-profile.txt"
fi
echo "Lab folder ready: $LAB_DIR"
echo "Fill in $LAB_DIR/os-profile.txt (see README.md), then run check.sh."

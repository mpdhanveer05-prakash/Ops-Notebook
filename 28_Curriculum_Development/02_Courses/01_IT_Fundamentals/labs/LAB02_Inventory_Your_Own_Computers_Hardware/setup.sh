#!/usr/bin/env bash
# C01-LAB02 setup (Linux host path): create the lab folder and confirm the tools exist.
# Safe to run more than once. Does not need root.
set -euo pipefail

LAB_DIR="${C01_LAB02_DIR:-$HOME/c01-lab02}"

missing=0
for tool in lscpu lsblk nproc df awk uname; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "MISSING tool: $tool"
    missing=1
  fi
done
if [ "$missing" -ne 0 ]; then
  echo "Install the missing tools (on Ubuntu: sudo apt install util-linux coreutils gawk) and run setup again."
  exit 1
fi

mkdir -p "$LAB_DIR"
echo "Lab folder ready: $LAB_DIR"
echo "Write inventory.txt and vm-plan.txt there (see README.md), then run check.sh."

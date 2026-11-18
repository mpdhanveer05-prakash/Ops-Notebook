#!/usr/bin/env bash
# C04-LAB01 cleanup: remove the work folder (copy answers.txt elsewhere first if you want to keep it).
set -euo pipefail
work="${LAB_WORKDIR:-$HOME/c04-lab01}"
rm -rf -- "$work"
echo "removed $work"

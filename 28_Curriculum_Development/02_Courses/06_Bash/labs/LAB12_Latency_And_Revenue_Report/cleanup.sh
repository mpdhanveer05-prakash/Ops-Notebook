#!/usr/bin/env bash
# C06-LAB12 cleanup: remove ~/c06-lab12 (mawk and gawk stay installed).
set -euo pipefail
rm -rf "$HOME/c06-lab12"
echo "removed $HOME/c06-lab12"

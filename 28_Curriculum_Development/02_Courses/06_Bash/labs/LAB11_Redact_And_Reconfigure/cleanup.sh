#!/usr/bin/env bash
# C06-LAB11 cleanup: remove ~/c06-lab11 (ShellCheck stays installed).
set -euo pipefail
rm -rf "$HOME/c06-lab11"
echo "removed $HOME/c06-lab11"

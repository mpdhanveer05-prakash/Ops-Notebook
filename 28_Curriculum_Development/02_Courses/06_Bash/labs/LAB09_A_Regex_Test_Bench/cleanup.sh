#!/usr/bin/env bash
# C06-LAB09 cleanup: remove ~/c06-lab09 (ShellCheck stays installed).
set -euo pipefail
rm -rf "$HOME/c06-lab09"
echo "removed $HOME/c06-lab09"

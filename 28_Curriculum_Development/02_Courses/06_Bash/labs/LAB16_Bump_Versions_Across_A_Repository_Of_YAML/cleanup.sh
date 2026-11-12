#!/usr/bin/env bash
# C06-LAB16 cleanup: remove ~/c06-lab16 (yq, yamllint and PyYAML stay installed).
set -euo pipefail
rm -rf "$HOME/c06-lab16"
echo "removed $HOME/c06-lab16"

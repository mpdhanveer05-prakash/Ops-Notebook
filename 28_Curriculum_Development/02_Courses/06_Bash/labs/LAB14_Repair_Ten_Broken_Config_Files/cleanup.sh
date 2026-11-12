#!/usr/bin/env bash
# C06-LAB14 cleanup: remove ~/c06-lab14 (jq, yamllint and PyYAML stay installed).
set -euo pipefail
rm -rf "$HOME/c06-lab14"
echo "removed $HOME/c06-lab14"

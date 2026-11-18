#!/usr/bin/env bash
# C11-LAB27 setup: copy the baseline workflow, the job-graph model and the critical-path tool to ~/c11-lab27.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab27}"
rm -rf "$LAB_DIR"; mkdir -p "$LAB_DIR"
cp -r "$LAB_SRC/files/baseline/." "$LAB_DIR/"
cp -r "$LAB_SRC/files/model" "$LAB_SRC/files/critical_path.py" "$LAB_DIR/"
chmod +x "$LAB_DIR/critical_path.py"
echo "lab ready in $LAB_DIR: .github/workflows/monorepo.yml is the slow baseline; model/ holds the job graphs."

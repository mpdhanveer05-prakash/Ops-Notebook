#!/usr/bin/env bash
# C11-LAB16 cleanup: remove the working folder and results. Azure DevOps objects (repo, pipeline, runs) are removed in the portal.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab16}"
rm -rf "$LAB_DIR"
echo "cleaned"

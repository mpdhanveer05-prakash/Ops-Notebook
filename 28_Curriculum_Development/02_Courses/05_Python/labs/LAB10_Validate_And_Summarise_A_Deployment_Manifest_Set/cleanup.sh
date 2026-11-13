#!/usr/bin/env bash
# C05-LAB10 cleanup: delete ~/c05-lab10 (manifests, schemas, virtual environment, your script).
set -euo pipefail
rm -rf "$HOME/c05-lab10"
echo "C05-LAB10 cleaned up"

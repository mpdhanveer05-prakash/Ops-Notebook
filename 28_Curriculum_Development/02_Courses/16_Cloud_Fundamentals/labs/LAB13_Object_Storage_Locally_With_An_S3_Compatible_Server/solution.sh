#!/usr/bin/env bash
# C16-LAB13 reference solution: bucket, versioning, overwrite, restore, lifecycle rule, presigned URL.
set -euo pipefail
base=${C16_LAB13_DIR:-$HOME/c16-lab13}
cd "$base"
if [[ -x .venv/bin/python ]]; then py=.venv/bin/python; else py=.venv/Scripts/python.exe; fi
"$py" s3lab.py solve

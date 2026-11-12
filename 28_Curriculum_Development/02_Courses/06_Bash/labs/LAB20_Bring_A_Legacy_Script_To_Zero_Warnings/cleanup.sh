#!/usr/bin/env bash
# C06-LAB20 cleanup: remove the work repository. ShellCheck and shfmt stay installed (C06-L21/L22 use them).
#   bash cleanup.sh
set -euo pipefail
work=${C06_LAB20_DIR:-$HOME/c06-lab20}
rm -rf -- "$work"
echo "cleanup: removed $work"

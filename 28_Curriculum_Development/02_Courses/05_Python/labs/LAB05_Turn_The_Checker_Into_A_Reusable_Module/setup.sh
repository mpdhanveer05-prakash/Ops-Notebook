#!/usr/bin/env bash
# C05-LAB05 setup: create ~/c05-lab05 with the LAB03 checker as one script and a targets file.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab05"
mkdir -p "$work"
cp "$here/files/check_host_lab03.py" "$here/files/targets.txt" "$work/"
echo "Created $work: check_host_lab03.py (to refactor) and targets.txt."

#!/usr/bin/env bash
# C16-LAB26 reference solution: install the reference review (15 risks, 3 ADRs, ranked backlog).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=${C16_LAB26_DIR:-$HOME/c16-lab26}
[[ -d $work/review ]] || { echo "run setup.sh first" >&2; exit 1; }
cp "$here/files/reference_review/risks.csv" "$work/review/risks.csv"
cp "$here/files/reference_review/backlog.csv" "$work/review/backlog.csv"
mkdir -p "$work/review/adr"
cp "$here"/files/reference_review/adr/ADR-*.md "$work/review/adr/"
echo "Reference review installed in $work/review"

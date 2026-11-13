#!/usr/bin/env bash
# C16-LAB26 setup: create the review workspace in $C16_LAB26_DIR (default ~/c16-lab26) with the design to review and empty templates.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=${C16_LAB26_DIR:-$HOME/c16-lab26}
mkdir -p "$work/review/adr"
cp "$here/files/design_single_vm.md" "$work/design_single_vm.md"
[[ -f $work/review/risks.csv ]] || echo "id,pillar,risk,impact,likelihood,severity,owner,mitigation" > "$work/review/risks.csv"
[[ -f $work/review/backlog.csv ]] || echo "rank,risk_id,action,effort" > "$work/review/backlog.csv"
cat > "$work/review/adr/ADR-TEMPLATE.txt" <<'EOT'
# ADR-00N: <short decision title>

## Status
Proposed | Accepted | Superseded. Date, owner. Risks addressed: R..

## Context
The forces at play: the risk, the constraints, which pillars pull against each other.

## Decision
What we will do.

## Consequences
Positive and negative results, including costs and new risks.

## Rejected alternatives
- Option A: why not
- Option B: why not
EOT
echo "Workspace ready in $work. Read design_single_vm.md, then fill review/risks.csv, review/adr/ and review/backlog.csv (see README)."

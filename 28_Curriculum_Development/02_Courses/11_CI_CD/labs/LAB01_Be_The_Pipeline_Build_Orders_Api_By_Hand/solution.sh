#!/usr/bin/env bash
# C11-LAB01 reference solution: install the Makefile and timing script, run make ci, record the timing table.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab01}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$LAB_DIR/brewbase"
cp "$HERE/files/Makefile" Makefile
mkdir -p scripts
cp "$HERE/files/scripts/timings.sh" scripts/timings.sh
make ci
rm -rf orders-api/node_modules orders-api/dist orders-api/coverage orders-api/reports
bash scripts/timings.sh timings.md
cat > FAILURE_ORDER.md <<'MDEOF'
# Which failure do I want to see first?

1. Lint and formatting: seconds to run, catches typos and unused variables, never flaky.
2. Unit tests with the coverage gate: tens of seconds, catches logic errors.
3. Build and package: only worth running once the cheap checks are green; the package is
   the artifact that later stages would promote.

Cheap and frequent failures go first so a developer learns about them in under a minute.
MDEOF
echo "solution: done"

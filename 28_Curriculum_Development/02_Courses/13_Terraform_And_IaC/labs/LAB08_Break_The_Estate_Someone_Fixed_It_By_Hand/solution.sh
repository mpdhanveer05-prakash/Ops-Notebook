#!/usr/bin/env bash
# C13-LAB08 reference solution: moved + removed + import blocks, revert the manual change, record the decisions.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab08}"
. "$HERE/files/lib.sh"
find_tools
cd "$LAB_DIR/env"
cp "$HERE/files/main_fixed.tf" main.tf
"$TF" plan -input=false -no-color | grep -E 'has moved|will be removed from the state|will be imported|Plan:' || true
"$TF" apply -auto-approve -input=false -no-color >/dev/null
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null

cat > "$LAB_DIR/decisions.md" <<'ZZDEC'
# Decisions for the Brewbase estate

| Difference | Class | Decision | Why |
|---|---|---|---|
| Restart policy of the web container was set to always by hand | drift (real world changed) | revert: the code states restart = "no" and apply restores it | the code is the source of truth and nobody asked for the change; if it had been needed, we would have adopted it in code instead |
| Resource renamed from app to web in code | refactor | moved block from docker_container.app to docker_container.web | same object, new address; a rename without moved would destroy and recreate the container |
| Legacy network block deleted from code | ownership change | removed block with destroy = false | another team owns the network now; we stop managing it without destroying it |
| Cache volume created by hand | unmanaged object | adopt with an import block and a matching resource block | it holds data we need and must be in code and state |
| Stale lock | process | not applicable with the local backend; with a shared backend follow the C13-L07 runbook | locks are removed only after confirming the holder is gone |

Verification: plan exits 0, no resource was destroyed, the web container and legacy network keep their IDs.
ZZDEC
echo "Fixed. Now run: bash check.sh"

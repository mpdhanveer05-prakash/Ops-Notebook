#!/usr/bin/env bash
# C13-LAB01 cleanup: destroys the declared resources, removes both Docker networks and the lab folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab01}"
. "$HERE/files/lib.sh"
find_tools || true
if [ -d "$LAB_DIR/decl" ] && [ -n "${TF:-}" ]; then
  (cd "$LAB_DIR/decl" && "$TF" destroy -auto-approve -input=false >/dev/null 2>&1) || true
fi
docker network rm c13-lab01-decl c13-lab01-script >/dev/null 2>&1 || true
rm -rf "$LAB_DIR"
if docker network ls --format '{{.Name}}' 2>/dev/null | grep -q '^c13-lab01-'; then echo "FAIL networks left behind"; exit 1; fi
echo "Cleaned up."

#!/usr/bin/env bash
# C12-LAB14 setup: copies the LAB13 stack (the starting point) and generates a throwaway database password file.
# Needs Docker Engine with Compose v2 on Linux. Not run on the authoring machine (no Docker there).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c12-lab14}"
docker compose version >/dev/null 2>&1 || { echo "Compose v2 not found"; exit 1; }
mkdir -p "$LAB_DIR/secrets"
cp -r "$HERE/files/sim" "$HERE/files/web" "$LAB_DIR/"
cp "$HERE/files/compose_lint.py" "$LAB_DIR/"
[ -f "$LAB_DIR/compose.yaml" ] || cp "$HERE/files/start_compose.yaml" "$LAB_DIR/compose.yaml"
if [ ! -f "$LAB_DIR/secrets/db_password.txt" ]; then
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 16 > "$LAB_DIR/secrets/db_password.txt"
  else
    head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$LAB_DIR/secrets/db_password.txt"
  fi
fi
printf 'secrets/\n.env\n' > "$LAB_DIR/.gitignore"
echo "Working folder ready: $LAB_DIR (the stack is not running)."

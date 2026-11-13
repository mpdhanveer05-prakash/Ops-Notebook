#!/usr/bin/env bash
# C16-LAB14 cleanup: stops and removes the Compose containers and volumes (if any) and deletes the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab14}"
if [ -f "$LAB_DIR/files/docker-compose.yml" ] && command -v docker >/dev/null 2>&1; then
  (cd "$LAB_DIR/files" && docker compose down -v --remove-orphans) || true
fi
case "$LAB_DIR" in
  */c16-lab14|*/c16-lab14/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c16-lab14 folder)"; exit 1 ;;
esac
echo "Verify: docker ps -a shows no c16-lab14 containers (or Docker is not installed)."

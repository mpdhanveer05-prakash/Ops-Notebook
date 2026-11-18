#!/usr/bin/env bash
# C11-LAB11 cleanup: remove containers, volumes, images built by the lab, and the lab folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab11}"
if [ -d "$LAB_DIR" ]; then
  cd "$LAB_DIR"
  if [ -f .env ]; then set -a; . ./.env; set +a; fi
  export JENKINS_ADMIN_PASSWORD="${JENKINS_ADMIN_PASSWORD:-x}" GITEA_PASSWORD="${GITEA_PASSWORD:-x}"
  docker compose --profile agents down -v --rmi local --remove-orphans || true
  cd "$HOME"
  rm -rf "$LAB_DIR"
fi
echo "cleaned"

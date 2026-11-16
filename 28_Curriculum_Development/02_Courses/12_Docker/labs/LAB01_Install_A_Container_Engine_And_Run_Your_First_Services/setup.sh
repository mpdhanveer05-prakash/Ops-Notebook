#!/usr/bin/env bash
# C12-LAB01 setup: checks for docker and creates the working folder with an evidence template. Installs nothing.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab01}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$LAB_DIR"
if [ ! -f "$LAB_DIR/evidence.txt" ]; then
  cat > "$LAB_DIR/evidence.txt" <<'TPL'
# Fill in every value after "=". One line each, no quotes.
docker_version=
compose_version=
buildx_version=
http_status=
container_pid=
container_comm=
parent_comm=
group_answer=
TPL
fi
if command -v docker >/dev/null 2>&1; then
  echo "docker found: $(docker --version)"
else
  echo "docker is NOT installed. Install it with: bash $HERE/files/install_docker_ubuntu.sh"
fi
echo "Working folder: $LAB_DIR"

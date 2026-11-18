#!/usr/bin/env bash
# C13-LAB07 setup: starts PostgreSQL (the state backend) on 127.0.0.1:5433 and copies the two stacks to ~/c13-lab07.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab07}"
. "$HERE/files/lib.sh"
install_tools
find_tools
need_docker
mkdir -p "$LAB_DIR/network" "$LAB_DIR/consumer"
cp "$HERE/files/network/main.tf" "$LAB_DIR/network/main.tf"
cp "$HERE/files/consumer/main.tf" "$LAB_DIR/consumer/main.tf"
if ! docker ps -a --format '{{.Names}}' | grep -qx c13-lab07-pg; then
  docker run -d --name c13-lab07-pg -e POSTGRES_PASSWORD=lab-only-password -e POSTGRES_DB=terraform_state \
    -p 127.0.0.1:5433:5432 postgres:17-alpine >/dev/null
fi
for _ in $(seq 1 30); do
  docker exec c13-lab07-pg pg_isready -U postgres -d terraform_state >/dev/null 2>&1 && break
  sleep 1
done
docker exec c13-lab07-pg pg_isready -U postgres -d terraform_state >/dev/null
echo "PostgreSQL state backend is ready on 127.0.0.1:5433. Lab folder: $LAB_DIR (tool: $TF)"

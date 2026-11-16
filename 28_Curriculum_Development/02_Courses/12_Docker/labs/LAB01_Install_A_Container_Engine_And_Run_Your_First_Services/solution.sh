#!/usr/bin/env bash
# C12-LAB01 reference solution: runs the container and writes evidence.txt. Needs a working docker (uses sudo docker if not in the group).
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab01}"
LAB_PORT="${LAB_PORT:-8080}"
NAME=c12-lab01-web
if docker info >/dev/null 2>&1; then D=docker; else D="sudo docker"; fi
mkdir -p "$LAB_DIR"
$D rm -f "$NAME" >/dev/null 2>&1 || true
$D run -d --name "$NAME" -p "${LAB_PORT}:80" nginx >/dev/null
code=""
for _ in 1 2 3 4 5 6 7 8 9 10; do
  code="$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:${LAB_PORT}" || true)"
  [ "$code" = "200" ] && break
  sleep 1
done
PID="$($D inspect --format '{{.State.Pid}}' "$NAME")"
PARENT="$(ps -o ppid= -p "$PID" | tr -d ' ')"
{
  echo "docker_version=$($D --version)"
  echo "compose_version=$($D compose version)"
  echo "buildx_version=$($D buildx version)"
  echo "http_status=$code"
  echo "container_pid=$PID"
  echo "container_comm=$(ps -o comm= -p "$PID")"
  echo "parent_comm=$(ps -o comm= -p "$PARENT")"
  echo "group_answer=Members of the docker group can ask the root-owned daemon to start a container that mounts the host root filesystem, so they can read or change any file as root and the group is root-equivalent."
} > "$LAB_DIR/evidence.txt"
cat > "$LAB_DIR/recommendation.md" <<'REC'
# Containers or VMs for Brewbase staging

Use containers to run the Brewbase services themselves. The orders-api (Node.js) and inventory-api (.NET) each need their own runtime, and a container ships that runtime with the code, so two releases can live on one staging host without conflicts and a new developer starts the same package in minutes. Containers also start quickly, so test dependencies such as PostgreSQL can be thrown away after use.

Use virtual machines where the boundary matters more than the overhead. The staging host itself should be a VM, which gives us a strong boundary from the rest of the network and an easy snapshot. If we ever run code written by customers, or a Windows-only reporting tool, that workload belongs in its own VM, because containers share the host kernel and cannot run Windows programs.

The main risk of the container approach is the shared kernel together with powerful tooling: anyone in the docker group is effectively root on the host, so we must limit who has that access and harden the containers in later lessons.
REC
echo "Wrote $LAB_DIR/evidence.txt and recommendation.md"

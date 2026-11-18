#!/usr/bin/env bash
# C11-LAB21 setup: copy the starter files to ~/c11-lab21, build three image versions, start v1 on three replicas.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab21}"
mkdir -p "$LAB_DIR"
cp -r "$LAB_SRC/files/." "$LAB_DIR/"
rm -rf "$LAB_DIR/solution"          # the learner writes rollout.sh; solution.sh installs the reference copy
chmod +x "$LAB_DIR"/*.sh
cd "$LAB_DIR"
./build-image.sh v1
./build-image.sh v2
./build-image.sh v3-bad DROP_READINESS=true      # a release whose readiness check never passes
mkdir -p .state
for r in api1 api2 api3; do echo v1 > ".state/$r"; echo "${r^^}_TAG=v1" ; done > .env
docker compose up -d
for _ in $(seq 1 30); do curl -fs -o /dev/null http://127.0.0.1:8080/version && break; sleep 1; done
echo "lab ready in $LAB_DIR: v1 is serving on http://127.0.0.1:8080"

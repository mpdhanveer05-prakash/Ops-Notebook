#!/usr/bin/env bash
# C11-LAB23 setup: ~/c11-lab23 with stable v1 behind NGINX and a Prometheus that scrapes it. The learner writes canary.sh.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab23}"
mkdir -p "$LAB_DIR"
cp -r "$LAB_SRC/files/." "$LAB_DIR/"
rm -rf "$LAB_DIR/solution"
chmod +x "$LAB_DIR"/*.sh
cd "$LAB_DIR"
./build-image.sh v1
./build-image.sh v2                                      # a good release
./build-image.sh v3-slow INVENTORY_LATENCY_MS=800        # inventory is slow: every /orders call takes 0.8 s longer
echo "STABLE_TAG=v1" > .env
docker compose up -d stable nginx prometheus
for _ in $(seq 1 40); do curl -fs -o /dev/null http://127.0.0.1:8080/version && curl -fs -o /dev/null http://127.0.0.1:9090/-/ready && break; sleep 1; done
echo "lab ready in $LAB_DIR: stable v1 on http://127.0.0.1:8080, Prometheus on http://127.0.0.1:9090"

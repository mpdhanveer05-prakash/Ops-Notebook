#!/usr/bin/env bash
# C11-LAB24 setup: build the environment from LAB22 and LAB23 in ~/c11-lab24, with the four faults in the pipeline.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab24}"
if [ -d "$LAB_DIR" ]; then (cd "$LAB_DIR" && docker compose down -v --remove-orphans >/dev/null 2>&1) || true; fi
rm -rf "$LAB_DIR"; mkdir -p "$LAB_DIR"
cp -r "$LAB_SRC/files/." "$LAB_DIR/"
rm -rf "$LAB_DIR/solution"          # the reference fixes are installed by solution.sh
chmod +x "$LAB_DIR"/*.sh "$LAB_DIR"/pipeline/*.sh
cd "$LAB_DIR"
./build-image.sh v1
./build-image.sh v2
./build-image.sh v3
./build-image.sh v3-bad BAD_CONFIG_KEY=true
docker compose up -d registry
for _ in $(seq 1 30); do curl -fs -o /dev/null http://localhost:5000/v2/ && break; sleep 1; done
mkdir -p state
./pipeline/publish.sh v1
ACCEPT='application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.docker.distribution.manifest.list.v2+json'
D1="$(curl -sI -H "Accept: $ACCEPT" http://localhost:5000/v2/orders-api/manifests/v1 | tr -d '\r' | awk -F': ' 'tolower($1)=="docker-content-digest"{print $2}')"
echo blue > state/active
echo "localhost:5000/orders-api:v1" > state/blue
echo "localhost:5000/orders-api:v1" > state/green
printf 'BLUE_IMAGE=localhost:5000/orders-api:v1\nGREEN_IMAGE=localhost:5000/orders-api:v1\n' > .env
echo "v1 $D1 blue" > state/releases.log
docker compose up -d
./pipeline/publish.sh v3-bad             # CI also published the broken build: the floating stable tag now points at it
for _ in $(seq 1 40); do curl -fs -o /dev/null http://127.0.0.1:8080/version && curl -fs -o /dev/null http://127.0.0.1:9090/-/ready && break; sleep 1; done
echo "lab ready in $LAB_DIR: v1 is live on http://127.0.0.1:8080. The pipeline scripts are in pipeline/."

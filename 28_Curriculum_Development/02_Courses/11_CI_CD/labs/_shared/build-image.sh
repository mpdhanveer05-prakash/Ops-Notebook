#!/usr/bin/env bash
# Build an orders-api image: build-image.sh TAG [KEY=VALUE ...]
# KEY is one of VERSION, DROP_READINESS, BAD_CONFIG_KEY, INVENTORY_LATENCY_MS, READY_DELAY_S.
# VERSION defaults to TAG, so the image reports the tag it was built as.
set -euo pipefail
TAG="${1:?usage: build-image.sh TAG [KEY=VALUE ...]}"; shift
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
args=(--build-arg "VERSION=$TAG")
for kv in "$@"; do args+=(--build-arg "$kv"); done
docker build -q "${args[@]}" -t "${IMAGE_NAME:-orders-api}:$TAG" "$HERE" >/dev/null
echo "built ${IMAGE_NAME:-orders-api}:$TAG ($(docker image inspect --format '{{.Id}}' "${IMAGE_NAME:-orders-api}:$TAG"))"

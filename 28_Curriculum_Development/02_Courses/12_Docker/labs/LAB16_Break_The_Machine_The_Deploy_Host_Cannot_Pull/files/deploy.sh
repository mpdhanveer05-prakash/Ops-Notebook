#!/usr/bin/env bash
# The Brewbase "deploy host": pulls one image with skopeo in a container on the lab network
# and stores it under ./pulled. Settings come from deploy.env (edit that file, not this one).
set -euo pipefail

ENGINE="${ENGINE:-docker}"
WORK="$(cd "$(dirname "$0")" && pwd)"
SKOPEO_IMAGE="${SKOPEO_IMAGE:-quay.io/skopeo/stable:latest}"

# shellcheck disable=SC1091
. "$WORK/deploy.env"

args=(copy)
[ -n "${DEPLOY_CERT_DIR:-}" ] && args+=(--src-cert-dir "/work/$DEPLOY_CERT_DIR")
[ -n "${DEPLOY_AUTHFILE:-}" ] && args+=(--authfile "/work/$DEPLOY_AUTHFILE")

ref="docker://${DEPLOY_REGISTRY}/${DEPLOY_REPO}${DEPLOY_REF}"
rm -rf "$WORK/pulled"
mkdir -p "$WORK/pulled"
echo "deploy: pulling $ref"
"$ENGINE" run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --network c12lab16 -v "$WORK:/work" "$SKOPEO_IMAGE" "${args[@]}" "$ref" dir:/work/pulled
echo "deploy: pulled manifest digest sha256:$(sha256sum "$WORK/pulled/manifest.json" | cut -d' ' -f1)"

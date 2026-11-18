#!/usr/bin/env bash
# release-bluegreen.sh TAG: deploy TAG from the registry to the idle colour, smoke-test it, switch.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TAG="${1:?usage: release-bluegreen.sh TAG}"
idle="$(other "$(active)")"
deploy_to "$idle" "$REG/orders-api:$TAG"
smoke "$idle" "$TAG" || { echo "REFUSING to switch: smoke test failed on $idle"; exit 1; }
"$PIPE/switch.sh" "$idle"
echo "$TAG" >> state/releases.log
echo "release $TAG complete"

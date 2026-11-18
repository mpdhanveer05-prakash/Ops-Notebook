#!/usr/bin/env bash
# release-bluegreen.sh TAG: deploy the DIGEST of TAG to the idle colour, smoke-test it, switch, verify from outside.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TAG="${1:?usage: release-bluegreen.sh TAG}"
digest="$(registry_digest "$TAG")"
[ -n "$digest" ] || { echo "no such tag in the registry: $TAG"; exit 1; }
idle="$(other "$(active)")"
deploy_to "$idle" "$REG/orders-api@$digest"
smoke "$idle" "$TAG" || { echo "REFUSING to switch: smoke test failed on $idle"; exit 1; }
"$PIPE/switch.sh" "$idle"
verify_outside "$TAG" || { echo "release of $TAG did not take effect"; exit 1; }
echo "$TAG $digest $idle" >> state/releases.log        # the known-good record: tag, digest, colour
echo "release $TAG complete"

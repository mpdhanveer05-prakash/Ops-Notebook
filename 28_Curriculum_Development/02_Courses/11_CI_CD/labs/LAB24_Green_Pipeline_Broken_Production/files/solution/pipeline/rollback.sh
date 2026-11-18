#!/usr/bin/env bash
# rollback.sh: redeploy the previous release BY DIGEST (from state/releases.log) to the idle colour and switch to it.
set -euo pipefail
. "$(dirname "$0")/common.sh"
[ "$(wc -l < state/releases.log)" -ge 2 ] || { echo "no previous release recorded"; exit 1; }
read -r tag digest _ < <(tail -n 2 state/releases.log | head -n 1)
idle="$(other "$(active)")"
echo "rolling back to $tag ($digest)"
deploy_to "$idle" "$REG/orders-api@$digest"
smoke "$idle" "$tag" || { echo "ROLLBACK FAIL: the recorded digest does not report $tag"; exit 1; }
"$PIPE/switch.sh" "$idle"
verify_outside "$tag"
echo "$tag $digest $idle" >> state/releases.log
echo "rolled back to $tag"

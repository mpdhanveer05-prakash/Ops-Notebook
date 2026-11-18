#!/usr/bin/env bash
# rollback.sh: redeploy the stable image to the idle colour and switch to it.
set -euo pipefail
. "$(dirname "$0")/common.sh"
idle="$(other "$(active)")"
deploy_to "$idle" "$REG/orders-api:stable"
sleep 3
"$PIPE/switch.sh" "$idle"
echo "rolled back to the stable image"

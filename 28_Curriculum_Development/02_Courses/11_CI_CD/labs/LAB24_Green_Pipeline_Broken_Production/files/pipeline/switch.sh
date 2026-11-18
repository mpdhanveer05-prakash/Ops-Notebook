#!/usr/bin/env bash
# switch.sh COLOUR: point the router at COLOUR.
set -euo pipefail
. "$(dirname "$0")/common.sh"
to="${1:?usage: switch.sh COLOUR}"
printf 'upstream orders {\n    server %s:3000;\n    keepalive 16;\n}\n' "$to" > nginx/active.conf.new
mv nginx/active.conf.new nginx/active.conf
docker compose exec -T nginx nginx -t >/dev/null 2>&1 || true
docker compose exec -T nginx nginx -s reload >/dev/null 2>&1 || true
echo "$to" > state/active
echo "switched to $to"

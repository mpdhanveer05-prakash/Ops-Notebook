#!/usr/bin/env bash
# switch.sh COLOUR: point the router at COLOUR. The new file goes into the mounted DIRECTORY, the configuration is
# tested before the reload, a failed test restores the old file and fails the step, and the result is verified by the caller.
set -euo pipefail
. "$(dirname "$0")/common.sh"
to="${1:?usage: switch.sh COLOUR}"
cp nginx/conf.d/active.conf nginx/conf.d/active.conf.bak 2>/dev/null || true
printf 'upstream orders {\n    server %s:3000;\n    keepalive 16;\n}\n' "$to" > nginx/conf.d/active.conf.tmp
mv nginx/conf.d/active.conf.tmp nginx/conf.d/active.conf
if ! docker compose exec -T nginx nginx -t >/dev/null 2>&1; then
  echo "SWITCH FAIL: nginx -t rejected the new configuration; restoring the old one"
  mv nginx/conf.d/active.conf.bak nginx/conf.d/active.conf
  exit 1
fi
rm -f nginx/conf.d/active.conf.bak
docker compose exec -T nginx nginx -s reload >/dev/null
echo "$to" > state/active
echo "switched to $to"

#!/usr/bin/env bash
# Rolling update of orders-api, one replica at a time, gated on readiness:  rollout.sh NEW_TAG
# For each replica: take it out of the proxy, wait for in-flight requests, replace it, wait for /readyz
# and the expected /version, put it back. If a replica never becomes ready, restore the old tag and stop.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
NEW="${1:?usage: rollout.sh NEW_TAG}"
REPLICAS=(api1 api2 api3)
READY_TIMEOUT="${READY_TIMEOUT:-20}"     # seconds to wait for a new replica
DRAIN_WAIT="${DRAIN_WAIT:-4}"            # seconds between leaving rotation and being replaced
mkdir -p .state

tag_of()  { cat ".state/$1"; }
port_of() { echo $((3100 + ${1#api})); }
write_env() { for r in "${REPLICAS[@]}"; do echo "${r^^}_TAG=$(tag_of "$r")"; done > .env; }

render() {  # render r1 r2 ...: the replicas that should receive traffic
  { echo "upstream orders {"; for r in "$@"; do echo "    server $r:3000;"; done; echo "    keepalive 16;"; echo "}"; } \
    > nginx/conf.d/upstream.conf.tmp
  mv nginx/conf.d/upstream.conf.tmp nginx/conf.d/upstream.conf
  docker compose exec -T nginx sh -c 'nginx -t 2>/dev/null && nginx -s reload'
}

wait_ready() {  # wait_ready replica expected_tag
  local port; port="$(port_of "$1")"
  for _ in $(seq 1 "$READY_TIMEOUT"); do
    if curl -fs -o /dev/null "http://127.0.0.1:$port/readyz" \
       && curl -fs "http://127.0.0.1:$port/version" | grep -q "\"$2\""; then return 0; fi
    sleep 1
  done
  return 1
}

for r in "${REPLICAS[@]}"; do
  old="$(tag_of "$r")"
  others=(); for x in "${REPLICAS[@]}"; do [ "$x" = "$r" ] || others+=("$x"); done
  echo "== $r: $old -> $NEW"
  render "${others[@]}"                 # 1. stop sending it new requests
  sleep "$DRAIN_WAIT"                   # 2. let requests already sent finish
  echo "$NEW" > ".state/$r"; write_env
  docker compose up -d --no-deps --force-recreate "$r" >/dev/null     # 3. replace (old one gets SIGTERM, drains)
  if wait_ready "$r" "$NEW"; then       # 4. gate on readiness
    render "${REPLICAS[@]}"             # 5. back into rotation
    echo "   $r is ready on $NEW"
  else
    echo "   FAIL: $r not ready on $NEW within ${READY_TIMEOUT}s; restoring $old and stopping the rollout"
    echo "$old" > ".state/$r"; write_env
    docker compose up -d --no-deps --force-recreate "$r" >/dev/null
    wait_ready "$r" "$old" || echo "   WARNING: $r did not come back on $old"
    render "${REPLICAS[@]}"
    exit 1
  fi
done
echo "rollout of $NEW complete"

#!/usr/bin/env bash
# Blue-green release helper for orders-api.
#   bluegreen.sh status | deploy TAG | smoke COLOUR TAG | switch COLOUR | rollback | release TAG
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p state
port_of() { if [ "$1" = blue ]; then echo 3201; else echo 3202; fi; }
other()   { if [ "$1" = blue ]; then echo green; else echo blue; fi; }
active()  { cat state/active; }
tag_of()  { cat "state/$1"; }
write_env() { { echo "BLUE_TAG=$(tag_of blue)"; echo "GREEN_TAG=$(tag_of green)"; } > .env; }
reload_proxy() { docker compose exec -T nginx sh -c 'nginx -t 2>/dev/null && nginx -s reload'; }

cmd_status() { echo "active=$(active) blue=$(tag_of blue) green=$(tag_of green)"; }

cmd_deploy() {          # start TAG on the idle colour; never touches the active one
  local tag="$1" idle; idle="$(other "$(active)")"
  echo "$tag" > "state/$idle"; write_env
  docker compose up -d --no-deps --force-recreate "$idle" >/dev/null
  echo "deployed $tag to idle colour $idle"
}

smoke() {               # smoke COLOUR TAG: ready, right version, one synthetic order, listing works
  local colour="$1" tag="$2" port; port="$(port_of "$1")"
  for _ in $(seq 1 20); do curl -fs -o /dev/null "http://127.0.0.1:$port/readyz" && break; sleep 1; done
  curl -fs -o /dev/null "http://127.0.0.1:$port/readyz" || { echo "SMOKE FAIL: $colour is not ready"; return 1; }
  curl -fs "http://127.0.0.1:$port/version" | grep -q "\"$tag\"" || { echo "SMOKE FAIL: $colour does not run $tag"; return 1; }
  curl -fs -o /dev/null -X POST -d '{"item":"smoke test"}' "http://127.0.0.1:$port/orders" || { echo "SMOKE FAIL: cannot create an order on $colour"; return 1; }
  curl -fs -o /dev/null "http://127.0.0.1:$port/orders" || { echo "SMOKE FAIL: cannot list orders on $colour"; return 1; }
  echo "smoke ok on $colour ($tag)"
}

# --- BEGIN LEARNER: switch, verify and rollback ---
verify_outside() {      # 20 fresh connections through the public port must all report the expected version
  local want="$1" bad=0 got
  for _ in $(seq 1 20); do
    got="$(curl -fs http://127.0.0.1:8080/version | sed -n 's/.*"version": "\([^"]*\)".*/\1/p')" || got="error"
    [ "$got" = "$want" ] || bad=$((bad + 1))
  done
  if [ "$bad" -gt 0 ]; then echo "VERIFY FAIL: $bad of 20 requests did not report $want"; return 1; fi
  echo "verified from outside: 20 of 20 requests report $want"
}

cmd_switch() {          # point the router at COLOUR in one atomic step
  local to="$1" from; from="$(active)"
  if [ "$to" = "$from" ]; then echo "already on $to"; return 0; fi
  printf 'upstream orders {\n    server %s:3000;\n    keepalive 16;\n}\n' "$to" > nginx/conf.d/active.conf.tmp
  mv nginx/conf.d/active.conf.tmp nginx/conf.d/active.conf     # rename inside the mounted directory is atomic
  reload_proxy
  echo "$to" > state/active
  echo "$(date -u +%FT%TZ) switch $from -> $to ($(tag_of "$to"))" >> state/history.log
  verify_outside "$(tag_of "$to")"
}

cmd_rollback() {        # switch back to the previous colour, if it is still healthy
  local prev; prev="$(other "$(active)")"
  smoke "$prev" "$(tag_of "$prev")" || { echo "cannot roll back: $prev is not healthy"; exit 1; }
  cmd_switch "$prev"
}
# --- END LEARNER ---

cmd_release() {         # deploy to idle, smoke it, refuse to switch if the smoke test fails
  local tag="$1" idle; idle="$(other "$(active)")"
  cmd_deploy "$tag"
  smoke "$idle" "$tag" || { echo "REFUSING to switch: the smoke test failed on $idle"; exit 1; }
  cmd_switch "$idle"
}

case "${1:-}" in
  status) cmd_status ;;
  deploy) cmd_deploy "${2:?TAG}" ;;
  smoke) smoke "${2:?COLOUR}" "${3:?TAG}" ;;
  switch) cmd_switch "${2:?COLOUR}" ;;
  rollback) cmd_rollback ;;
  release) cmd_release "${2:?TAG}" ;;
  *) echo "usage: bluegreen.sh status|deploy TAG|smoke COLOUR TAG|switch COLOUR|rollback|release TAG"; exit 2 ;;
esac

#!/usr/bin/env bash
# Canary release helper for orders-api.
#   canary.sh start TAG | weight PERCENT | abort | promote TAG | release TAG
# release: start the canary, then for each step set the weight, bake, ask analyze.py; abort on FAIL.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
STEPS="${STEPS:-5 25 50 100}"
BAKE_S="${BAKE_S:-40}"
MAX_EXTENSIONS="${MAX_EXTENSIONS:-2}"       # extra bakes allowed when the analysis is inconclusive
PROM="${PROM:-http://127.0.0.1:9090}"
ts() { date -u +%H:%M:%S; }
log() { echo "[$(ts)] $*"; }
reload_proxy() { docker compose exec -T nginx sh -c 'nginx -t 2>/dev/null && nginx -s reload'; }
wait_ready() { for _ in $(seq 1 30); do curl -fs -o /dev/null "http://127.0.0.1:$1/readyz" && return 0; sleep 1; done; return 1; }

set_weight() {      # set_weight PERCENT: 0 = stable only, 100 = canary only, otherwise a weighted split
  local pct="$1"
  {
    echo "upstream orders {"
    if [ "$pct" -le 0 ]; then echo "    server stable:3000;"
    elif [ "$pct" -ge 100 ]; then echo "    server canary:3000;"
    else echo "    server stable:3000 weight=$((100 - pct));"; echo "    server canary:3000 weight=$pct;"; fi
    echo "    keepalive 16;"; echo "}"
  } > nginx/conf.d/upstream.conf.tmp
  mv nginx/conf.d/upstream.conf.tmp nginx/conf.d/upstream.conf
  reload_proxy
}

cmd_start() {
  CANARY_TAG="$1" docker compose --profile canary up -d --no-deps --force-recreate canary >/dev/null
  wait_ready 3302 || { log "canary did not become ready"; return 1; }
  log "canary $1 is running and ready (no traffic yet)"
}

cmd_abort() {
  set_weight 0
  docker compose --profile canary stop canary >/dev/null 2>&1 || true
  log "traffic is 100% stable again; canary stopped"
}

cmd_promote() {     # make the canary version the new stable one without dropping traffic
  set_weight 100
  echo "STABLE_TAG=$1" > .env
  docker compose up -d --no-deps --force-recreate stable >/dev/null
  wait_ready 3301 || { log "new stable did not become ready"; return 1; }
  set_weight 0
  docker compose --profile canary stop canary >/dev/null 2>&1 || true
  log "promoted $1 to stable"
}

cmd_release() {
  local tag="$1" step ext rc
  cmd_start "$tag" || { cmd_abort; exit 1; }
  for step in $STEPS; do
    set_weight "$step"
    log "step ${step}%: weight set, baking ${BAKE_S}s"
    ext=0
    while :; do
      sleep "$BAKE_S"
      rc=0; out="$(python3 analyze.py --prom "$PROM" --window "$BAKE_S")" || rc=$?
      log "step ${step}%: $out"
      [ "$rc" -eq 0 ] && break
      if [ "$rc" -eq 2 ] && [ "$ext" -lt "$MAX_EXTENSIONS" ]; then ext=$((ext + 1)); log "step ${step}%: inconclusive, extending the bake ($ext of $MAX_EXTENSIONS)"; continue; fi
      log "ABORT at step ${step}%: rolling back to stable"
      cmd_abort
      exit 1
    done
  done
  cmd_promote "$tag"
  log "release of $tag complete"
}

case "${1:-}" in
  start) cmd_start "${2:?TAG}" ;;
  weight) set_weight "${2:?PERCENT}" ;;
  abort) cmd_abort ;;
  promote) cmd_promote "${2:?TAG}" ;;
  release) cmd_release "${2:?TAG}" ;;
  *) echo "usage: canary.sh start TAG|weight PERCENT|abort|promote TAG|release TAG"; exit 2 ;;
esac

#!/usr/bin/env bash
# Production-style release of orders-api, locally:
#   release.sh TAG [--auto-approve]      publish by digest, gate, dev, staging blue-green, approval, production canary,
#                                        post-deployment watch, automatic rollback to the last known-good digest
#   release.sh --rollback                run the idempotent rollback job by hand
# Environment: BAKE_S (seconds per canary step, 25), STEPS ("5 25 50 100"), WATCH_S (post-deploy watch, 30),
#              COMMIT_TS (epoch seconds of the commit, default now), APPROVED=yes (instead of --auto-approve).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p state
REG=localhost:5000
BAKE_S="${BAKE_S:-25}"; STEPS="${STEPS:-5 25 50 100}"; WATCH_S="${WATCH_S:-30}"
PROM=http://127.0.0.1:9090
ACCEPT='application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.docker.distribution.manifest.list.v2+json'
now() { date +%s; }
log() { echo "[$(date -u +%H:%M:%S)] $*"; }
digest_of() { curl -sI -H "Accept: $ACCEPT" "http://localhost:5000/v2/orders-api/manifests/$1" | tr -d '\r' | awk -F': ' 'tolower($1)=="docker-content-digest"{print $2}'; }
set_env() {
  { echo "DEV_IMAGE=$(cat state/dev)"; echo "S_BLUE_IMAGE=$(cat state/s_blue)"; echo "S_GREEN_IMAGE=$(cat state/s_green)"
    echo "P_STABLE_IMAGE=$(cat state/p_stable)"; echo "P_CANARY_IMAGE=$(cat state/p_canary)"; } > .env
}
reload() { docker compose exec -T "$1" sh -c 'nginx -t 2>/dev/null && nginx -s reload'; }
wait_ready() { for _ in $(seq 1 40); do curl -fs -o /dev/null "http://127.0.0.1:$1/readyz" && return 0; sleep 1; done; return 1; }
smoke() {   # smoke PORT TAG
  wait_ready "$1" || { log "SMOKE FAIL: port $1 not ready"; return 1; }
  curl -fs "http://127.0.0.1:$1/version" | grep -q "\"$2\"" || { log "SMOKE FAIL: port $1 does not report $2"; return 1; }
  curl -fs -o /dev/null -X POST -d '{"item":"smoke test"}' "http://127.0.0.1:$1/orders" || { log "SMOKE FAIL: cannot create an order on port $1"; return 1; }
}
verify() {  # verify PORT TAG: 20 fresh requests must all report TAG
  local bad=0 got
  for _ in $(seq 1 20); do
    got="$(curl -fs --max-time 5 "http://127.0.0.1:$1/version" | sed -n 's/.*"version": "\([^"]*\)".*/\1/p')" || got=error
    [ "$got" = "$2" ] || bad=$((bad + 1))
  done
  [ "$bad" -eq 0 ] || { log "VERIFY FAIL: $bad of 20 requests on port $1 did not report $2"; return 1; }
}
set_weights() {   # set_weights PERCENT_CANARY
  { echo "upstream orders {"
    if [ "$1" -le 0 ]; then echo "    server p-stable:3000;"
    elif [ "$1" -ge 100 ]; then echo "    server p-canary:3000;"
    else echo "    server p-stable:3000 weight=$((100 - $1));"; echo "    server p-canary:3000 weight=$1;"; fi
    echo "    keepalive 16;"; echo "}"; } > nginx/prod/upstream.conf.tmp
  mv nginx/prod/upstream.conf.tmp nginx/prod/upstream.conf
  reload p-nginx
}
tag_version() { docker compose exec -T "$1" true >/dev/null 2>&1 || true; }

rollback_prod() {   # rollback_prod DIGEST: idempotent; stable-only traffic on DIGEST, canary stopped
  local good="$1"
  set_weights 0
  docker compose --profile canary stop p-canary >/dev/null 2>&1 || true
  if [ "$(cat state/p_stable)" != "$REG/orders-api@$good" ]; then
    echo "$REG/orders-api@$good" > state/p_stable; set_env
    docker compose up -d --no-deps --force-recreate p-stable >/dev/null
    wait_ready 3421 || log "WARNING: stable did not become ready after rollback"
    set_weights 0
  fi
  log "rollback complete: production serves $good"
}

analyse() {   # analyse TRACK WINDOW: exit 0 pass, 1 fail, 2 inconclusive
  python3 analyze.py --prom "$PROM" --window "$2" --job orders-api --track "$1" --baseline stable
}

if [ "${1:-}" = "--rollback" ]; then rollback_prod "$(cat state/last-known-good)"; exit 0; fi
TAG="${1:?usage: release.sh TAG [--auto-approve]}"; AUTO=0; [ "${2:-}" = "--auto-approve" ] && AUTO=1
START="$(now)"; COMMIT_TS="${COMMIT_TS:-$START}"

# 1. publish by digest (tags are immutable) and gate on security findings
[ -z "$(digest_of "$TAG")" ] || { log "REFUSING: tag $TAG already exists"; exit 1; }
docker tag "orders-api:$TAG" "$REG/orders-api:$TAG"; docker push -q "$REG/orders-api:$TAG" >/dev/null
DIGEST="$(digest_of "$TAG")"; IMG="$REG/orders-api@$DIGEST"
log "published $TAG as $DIGEST"
if [ -f "reports/$TAG.json" ]; then
  python3 policy_gate.py "reports/$TAG.json" --fixed-only || { log "SECURITY GATE FAILED: release stopped before any deployment"; exit 1; }
fi

# 2. dev, automatic
echo "$IMG" > state/dev; set_env; docker compose up -d --no-deps --force-recreate dev >/dev/null
smoke 3401 "$TAG" || exit 1; log "dev ok"

# 3. staging: blue-green
active="$(cat state/s_active)"; idle=$([ "$active" = blue ] && echo green || echo blue)
echo "$IMG" > "state/s_$idle"; set_env; docker compose up -d --no-deps --force-recreate "s-$idle" >/dev/null
smoke "$([ "$idle" = blue ] && echo 3411 || echo 3412)" "$TAG" || { log "staging smoke failed: not switching"; exit 1; }
printf 'upstream orders {\n    server s-%s:3000;\n    keepalive 16;\n}\n' "$idle" > nginx/staging/active.conf.tmp
mv nginx/staging/active.conf.tmp nginx/staging/active.conf
reload s-nginx; echo "$idle" > state/s_active
verify 8081 "$TAG" || exit 1; log "staging switched to $idle and verified"

# 4. approval gate (in GitHub this is an environment with required reviewers)
if [ "$AUTO" -ne 1 ] && [ "${APPROVED:-}" != yes ]; then log "WAITING for approval: rerun with --auto-approve or APPROVED=yes"; exit 3; fi
log "approved"

# 5. production: canary with analysis; automatic rollback on failure
LKG="$(cat state/last-known-good)"
echo "$IMG" > state/p_canary; set_env
docker compose --profile canary up -d --no-deps --force-recreate p-canary >/dev/null
fail_release() {   # fail_release FAILED_TS RESTORE_DIGEST
  local failed="$1"; rollback_prod "$2"; local restored; restored="$(now)"
  echo "{\"ts\":$restored,\"event\":\"production_deploy\",\"env\":\"production\",\"tag\":\"$TAG\",\"digest\":\"$DIGEST\",\"start_ts\":$START,\"commit_ts\":$COMMIT_TS,\"result\":\"failed\",\"failed_ts\":$failed,\"restored_ts\":$restored}" >> state/events.jsonl
  log "RELEASE FAILED and rolled back automatically in $((restored - START)) s"; exit 1
}
wait_ready 3422 || fail_release "$(now)" "$LKG"
sleep 7     # one Prometheus scrape of the fresh canary
for step in $STEPS; do
  set_weights "$step"; log "canary ${step}%: baking ${BAKE_S}s"
  ext=0
  while :; do
    sleep "$BAKE_S"; rc=0; out="$(analyse canary "$BAKE_S")" || rc=$?
    log "canary ${step}%: $out"
    [ "$rc" -eq 0 ] && break
    if [ "$rc" -eq 2 ] && [ "$ext" -lt 2 ]; then ext=$((ext + 1)); continue; fi
    fail_release "$(now)" "$LKG"
  done
done

# 6. promote without a gap, then watch the new stable for WATCH_S seconds
set_weights 100
echo "$IMG" > state/p_stable; set_env
docker compose up -d --no-deps --force-recreate p-stable >/dev/null
wait_ready 3421 || fail_release "$(now)" "$LKG"
set_weights 0; docker compose --profile canary stop p-canary >/dev/null 2>&1 || true
echo "$LKG" > state/previous-good; echo "$DIGEST" > state/last-known-good
log "promoted $TAG; watching production for ${WATCH_S}s"
sleep "$WATCH_S"
rc=0; out="$(python3 analyze.py --prom "$PROM" --window "$WATCH_S" --job orders-api --track stable --baseline none)" || rc=$?
log "post-deploy watch: $out"
if [ "$rc" -eq 1 ]; then
  echo "$LKG" > state/last-known-good
  fail_release "$(now)" "$LKG"
fi
END="$(now)"
echo "{\"ts\":$END,\"event\":\"production_deploy\",\"env\":\"production\",\"tag\":\"$TAG\",\"digest\":\"$DIGEST\",\"start_ts\":$START,\"commit_ts\":$COMMIT_TS,\"result\":\"success\"}" >> state/events.jsonl
log "release of $TAG complete in $((END - START)) s"

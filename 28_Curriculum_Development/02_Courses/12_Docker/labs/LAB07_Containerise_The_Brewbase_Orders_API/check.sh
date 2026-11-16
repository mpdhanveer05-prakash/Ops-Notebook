#!/usr/bin/env bash
# C12-LAB07 check. Static checks always run; build/run checks run only when docker is available.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab07}"
APP="$LAB_DIR/orders-api"
FAILS=0; SKIPS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
skip() { echo "SKIP $*"; SKIPS=$((SKIPS + 1)); }
[ -d "$APP" ] || { fail "run setup.sh first"; exit 1; }
DF="$APP/Dockerfile"; DI="$APP/.dockerignore"
if [ -f "$DF" ]; then pass "Dockerfile exists"; else fail "Dockerfile missing in $APP"; exit 1; fi
if [ -f "$DI" ]; then pass ".dockerignore exists"; else fail ".dockerignore missing in $APP"; fi

# ---- static checks (no docker needed) ----
if grep -Eqi '^FROM +node:' "$DF"; then pass "base image is a node image"; else fail "FROM must use a node image"; fi
if grep -Eqi '^FROM +[^ ]+:latest' "$DF"; then fail "do not use the :latest tag"; else pass "no :latest tag"; fi
if grep -Eq '^USER +[^ ]+' "$DF" && ! grep -Eqi '^USER +(root|0)( |$)' "$DF"; then pass "USER switches to a non-root user"; else fail "add a USER instruction for a non-root user"; fi
if grep -Eq '^(CMD|ENTRYPOINT) +\[' "$DF"; then pass "exec-form CMD/ENTRYPOINT"; else fail "use exec form (JSON array) for CMD or ENTRYPOINT so node is PID 1"; fi
if grep -Eq 'npm ci' "$DF"; then pass "npm ci used"; else fail "use npm ci with package-lock.json"; fi
if grep -Eq -- '--omit=dev|--only=production' "$DF"; then pass "dev dependencies omitted"; else fail "use npm ci --omit=dev"; fi
if grep -Eq '^ENV +NODE_ENV[= ]production' "$DF"; then pass "NODE_ENV=production"; else fail "set NODE_ENV=production"; fi
if grep -Eq '^HEALTHCHECK' "$DF"; then pass "HEALTHCHECK present"; else fail "add a HEALTHCHECK for /healthz"; fi
if grep -Eq '^ADD ' "$DF"; then fail "use COPY instead of ADD"; else pass "no ADD"; fi
# the manifests must be copied before the source so the dependency layer caches
first_manifest=$(grep -n -E '^COPY .*package.*json' "$DF" | head -1 | cut -d: -f1)
first_install=$(grep -n 'npm ci' "$DF" | head -1 | cut -d: -f1)
first_src=$(grep -n -E '^COPY ' "$DF" | grep -v 'package' | head -1 | cut -d: -f1)
if [ -n "$first_manifest" ] && [ -n "$first_install" ] && [ "$first_manifest" -lt "$first_install" ] \
   && { [ -z "$first_src" ] || [ "$first_install" -lt "$first_src" ]; }; then
  pass "manifests copied, then npm ci, then source"
else
  fail "order must be: COPY package*.json, RUN npm ci, COPY source"
fi
if [ -f "$DI" ]; then
  for pat in node_modules .git .env; do
    if grep -Fxq "$pat" "$DI"; then pass ".dockerignore lists $pat"; else fail ".dockerignore must list $pat"; fi
  done
fi

# ---- build and run checks (docker needed) ----
if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  skip "docker not available: build, non-root UID, /healthz, stop time and image contents NOT verified"
else
  IMG=c12-lab07/orders-api:lab; NAME=c12-lab07-orders
  if docker build -q -t "$IMG" "$APP" >/dev/null; then pass "image builds"; else fail "docker build failed (run it without -q to see why)"; fi
  docker rm -f "$NAME" >/dev/null 2>&1 || true
  docker run -d --name "$NAME" -p 127.0.0.1:3000:3000 -e SHOP_NAME=lab "$IMG" >/dev/null 2>&1 || fail "container did not start"
  ok=0
  for _ in $(seq 1 20); do
    if curl -fsS http://127.0.0.1:3000/healthz >/dev/null 2>&1; then ok=1; break; fi
    sleep 0.5
  done
  if [ "$ok" = 1 ]; then pass "/healthz responds"; else fail "/healthz did not respond within 10 s (docker logs $NAME)"; fi
  who=$(curl -fsS http://127.0.0.1:3000/whoami 2>/dev/null || true)
  uid=$(printf '%s' "$who" | sed -n 's/.*"uid":\([0-9-]*\).*/\1/p')
  if [ -n "$uid" ] && [ "$uid" != "0" ]; then pass "process runs as non-root UID $uid"; else fail "process UID is '${uid:-unknown}', expected non-root"; fi
  if printf '%s' "$who" | grep -q '"shop":"lab"'; then pass "environment configuration reached the process"; else fail "SHOP_NAME did not reach the process"; fi
  if docker run --rm --entrypoint sh "$IMG" -c 'test ! -e /app/.env'; then pass "no .env file inside the image"; else fail ".env is inside the image: fix .dockerignore"; fi
  t0=$(date +%s%N); docker stop "$NAME" >/dev/null 2>&1; t1=$(date +%s%N)
  ms=$(( (t1 - t0) / 1000000 ))
  if [ "$ms" -lt 2000 ]; then pass "docker stop took ${ms} ms (under 2000 ms)"; else fail "docker stop took ${ms} ms: PID 1 is probably not handling SIGTERM"; fi
  docker rm -f "$NAME" >/dev/null 2>&1 || true
fi
echo "---"
if [ "$FAILS" -eq 0 ]; then echo "RESULT: all executed checks passed ($SKIPS skipped)"; else echo "RESULT: $FAILS check(s) failed ($SKIPS skipped)"; fi
exit $((FAILS > 0))

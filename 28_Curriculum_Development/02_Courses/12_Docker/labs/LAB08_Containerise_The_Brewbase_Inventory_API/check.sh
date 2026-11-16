#!/usr/bin/env bash
# C12-LAB08 check. Static checks always run; build, history and run checks need docker.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab08}"
APP="$LAB_DIR/inventory-api"
RES="$LAB_DIR/results.csv"
FAILS=0; SKIPS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
skip() { echo "SKIP $*"; SKIPS=$((SKIPS + 1)); }
[ -d "$APP" ] || { fail "run setup.sh first"; exit 1; }
DF="$APP/Dockerfile"; DS="$APP/Dockerfile.single"; DI="$APP/.dockerignore"
for f in "$DF" "$DS" "$DI"; do
  if [ -f "$f" ]; then pass "$(basename "$f") exists"; else fail "$(basename "$f") missing in $APP"; fi
done
[ -f "$DF" ] || { echo "RESULT: cannot continue without Dockerfile"; exit 1; }

# ---- static checks on the multi-stage Dockerfile ----
froms=$(grep -Ec '^FROM ' "$DF")
if [ "$froms" -ge 2 ]; then pass "multi-stage: $froms FROM lines"; else fail "Dockerfile needs at least two stages (FROM ... AS build, FROM runtime)"; fi
if grep -Eqi '^FROM .* AS build' "$DF"; then pass "a stage is named build"; else fail "name the SDK stage: FROM ... AS build"; fi
if grep -Eq '^COPY --from=build' "$DF"; then pass "COPY --from=build used"; else fail "copy the published output with COPY --from=build"; fi
last_from=$(grep -E '^FROM ' "$DF" | tail -1)
if printf '%s' "$last_from" | grep -Eq 'dotnet/(aspnet|runtime)'; then pass "final stage uses a runtime image (not the SDK)"; else fail "final stage must be dotnet/aspnet or dotnet/runtime, got: $last_from"; fi
if printf '%s' "$last_from" | grep -q 'chiseled'; then pass "final stage is a chiseled variant"; else fail "use a chiseled tag (for example 10.0-noble-chiseled) for the final stage"; fi
if grep -Eq '^USER +(\$APP_UID|app|1654|[1-9][0-9]*)' "$DF"; then pass "final image sets a non-root USER"; else fail "add USER \$APP_UID (the non-root user built into .NET images)"; fi
if grep -Eq -- '--mount=type=cache,target=/root/.nuget/packages' "$DF"; then pass "NuGet cache mount present"; else fail "use RUN --mount=type=cache,target=/root/.nuget/packages"; fi
if grep -Eq -- '--mount=type=secret,id=feed_token' "$DF"; then pass "secret mount present"; else fail "use RUN --mount=type=secret,id=feed_token"; fi
if grep -Eqi '^(ARG|ENV) +[A-Za-z_]*(TOKEN|PASSWORD|SECRET)' "$DF"; then fail "a secret is passed through ARG or ENV (it would leak into docker history)"; else pass "no secret in ARG or ENV"; fi
csproj_line=$(grep -n -E '^COPY .*\.csproj' "$DF" | head -1 | cut -d: -f1)
restore_line=$(grep -n 'dotnet restore' "$DF" | head -1 | cut -d: -f1)
copyall_line=$(grep -n -E '^COPY \. ' "$DF" | head -1 | cut -d: -f1)
if [ -n "$csproj_line" ] && [ -n "$restore_line" ] && [ -n "$copyall_line" ] \
   && [ "$csproj_line" -lt "$restore_line" ] && [ "$restore_line" -lt "$copyall_line" ]; then
  pass "dependency-first order: COPY csproj, restore, COPY source"
else
  fail "order must be COPY *.csproj, RUN dotnet restore, COPY . ."
fi
if grep -Fxq 'feed_token.txt' "$DI" 2>/dev/null; then pass ".dockerignore keeps feed_token.txt out of the context"; else fail ".dockerignore must list feed_token.txt"; fi

# ---- results.csv ----
val() { awk -F, -v k="$1" '$1==k {print $2}' "$RES" 2>/dev/null | tr -d ' \r'; }
isnum() { printf '%s' "$1" | grep -Eq '^[0-9]+([.][0-9]+)?$'; }
if [ -f "$RES" ]; then
  allnum=1
  for k in single_size_bytes multi_size_bytes single_cold_seconds single_warm_seconds multi_cold_seconds multi_warm_seconds; do
    isnum "$(val $k)" || { allnum=0; fail "results.csv: $k is empty or not a number"; }
  done
  if [ "$allnum" = 1 ]; then
    pass "results.csv has all six numbers"
    ss=$(val single_size_bytes); ms=$(val multi_size_bytes)
    if awk -v a="$ms" -v b="$ss" 'BEGIN{exit !(a < 0.30 * b)}'; then pass "multi-stage size is under 30% of single-stage (from your numbers)"; else fail "multi-stage image is not under 30% of the single-stage size"; fi
    if awk -v w="$(val multi_warm_seconds)" -v c="$(val multi_cold_seconds)" 'BEGIN{exit !(w <= c)}'; then pass "warm build is not slower than cold build"; else fail "warm multi-stage build is slower than cold: re-measure"; fi
  fi
else
  fail "results.csv missing"
fi

# ---- build, history and run checks (docker needed) ----
if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  skip "docker not available: real image sizes, docker history secret scan and run test NOT verified"
else
  SEC="$APP/feed_token.txt"
  if docker build -q -t c12-lab08/inventory:multi -f "$DF" --secret id=feed_token,src="$SEC" "$APP" >/dev/null; then pass "multi-stage image builds"; else fail "docker build failed"; fi
  if docker build -q -t c12-lab08/inventory:single -f "$DS" "$APP" >/dev/null; then pass "single-stage image builds"; else fail "single-stage build failed"; fi
  tok=$(tr -d '\n' < "$SEC")
  if docker history --no-trunc c12-lab08/inventory:multi | grep -Fq "$tok"; then fail "the token value appears in docker history"; else pass "token not in docker history"; fi
  s1=$(docker image inspect -f '{{.Size}}' c12-lab08/inventory:single 2>/dev/null || echo 0)
  s2=$(docker image inspect -f '{{.Size}}' c12-lab08/inventory:multi 2>/dev/null || echo 1)
  if awk -v a="$s2" -v b="$s1" 'BEGIN{exit !(a < 0.30 * b)}'; then pass "measured: multi $s2 bytes is under 30% of single $s1 bytes"; else fail "measured: multi $s2 bytes is NOT under 30% of single $s1 bytes"; fi
  docker rm -f c12-lab08-inventory >/dev/null 2>&1 || true
  docker run -d --name c12-lab08-inventory -p 127.0.0.1:5000:5000 c12-lab08/inventory:multi >/dev/null 2>&1 || fail "container did not start"
  ok=0
  for _ in $(seq 1 30); do
    if curl -fsS http://127.0.0.1:5000/healthz >/dev/null 2>&1; then ok=1; break; fi
    sleep 0.5
  done
  if [ "$ok" = 1 ]; then pass "/healthz responds from the chiseled image"; else fail "/healthz did not respond (docker logs c12-lab08-inventory)"; fi
  if docker run --rm --entrypoint /bin/sh c12-lab08/inventory:multi -c true >/dev/null 2>&1; then fail "the final image contains a shell"; else pass "final image has no shell"; fi
  docker rm -f c12-lab08-inventory >/dev/null 2>&1 || true
fi
echo "---"
if [ "$FAILS" -eq 0 ]; then echo "RESULT: all executed checks passed ($SKIPS skipped)"; else echo "RESULT: $FAILS check(s) failed ($SKIPS skipped)"; fi
exit $((FAILS > 0))

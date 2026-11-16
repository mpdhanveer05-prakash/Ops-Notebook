#!/usr/bin/env bash
# C12-LAB08 reference solution: writes both Dockerfiles and .dockerignore. If docker is available it
# also measures sizes and times and writes results.csv; otherwise results.csv is left for you.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab08}"
APP="$LAB_DIR/inventory-api"
[ -d "$APP" ] || { echo "run setup.sh first"; exit 1; }
cat > "$APP/.dockerignore" <<'IGN'
.git
bin
obj
feed_token.txt
Dockerfile*
.dockerignore
IGN
cat > "$APP/Dockerfile.single" <<'DKR'
# The "before" image: SDK, source and build output all ship together, and the app runs as root.
FROM mcr.microsoft.com/dotnet/sdk:10.0
WORKDIR /src
COPY . .
RUN dotnet publish -c Release -o /app
ENV ASPNETCORE_HTTP_PORTS=5000
EXPOSE 5000
ENTRYPOINT ["dotnet", "/app/InventoryApi.dll"]
DKR
cat > "$APP/Dockerfile" <<'DKR'
# syntax=docker/dockerfile:1
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
# Project file first: the restore layer is rebuilt only when dependencies change.
COPY InventoryApi.csproj ./
RUN --mount=type=cache,target=/root/.nuget/packages \
    dotnet restore
COPY . .
# The secret is visible only during this RUN and is never written to a layer.
RUN --mount=type=cache,target=/root/.nuget/packages \
    --mount=type=secret,id=feed_token \
    if [ -s /run/secrets/feed_token ]; then echo "feed token available ($(wc -c < /run/secrets/feed_token) bytes)"; fi && \
    dotnet publish -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled AS final
WORKDIR /app
COPY --from=build /out ./
ENV ASPNETCORE_HTTP_PORTS=5000
EXPOSE 5000
USER $APP_UID
ENTRYPOINT ["dotnet", "InventoryApi.dll"]
DKR
echo "Wrote Dockerfile.single, Dockerfile and .dockerignore in $APP"

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  now() { date +%s.%N; }
  build() { # name file extra-args...  -> prints elapsed seconds
    local t0 t1; t0=$(now); docker build -q -t "$1" -f "$APP/$2" "${@:3}" "$APP" >/dev/null; t1=$(now)
    awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.1f", b-a}'
  }
  docker builder prune -af >/dev/null 2>&1 || true
  sc=$(build c12-lab08/inventory:single Dockerfile.single --no-cache)
  sw=$(build c12-lab08/inventory:single Dockerfile.single)
  mc=$(build c12-lab08/inventory:multi Dockerfile --no-cache --secret id=feed_token,src="$APP/feed_token.txt")
  mw=$(build c12-lab08/inventory:multi Dockerfile --secret id=feed_token,src="$APP/feed_token.txt")
  ss=$(docker image inspect -f '{{.Size}}' c12-lab08/inventory:single)
  ms=$(docker image inspect -f '{{.Size}}' c12-lab08/inventory:multi)
  printf 'key,value\nsingle_size_bytes,%s\nmulti_size_bytes,%s\nsingle_cold_seconds,%s\nsingle_warm_seconds,%s\nmulti_cold_seconds,%s\nmulti_warm_seconds,%s\n' \
    "$ss" "$ms" "$sc" "$sw" "$mc" "$mw" > "$LAB_DIR/results.csv"
  echo "Measured on this machine and written to $LAB_DIR/results.csv"
else
  # No docker: write ILLUSTRATIVE placeholder numbers so the structural checks can run.
  # They are not measurements. Replace them with your own when you can build.
  printf '# ILLUSTRATIVE VALUES, NOT MEASURED (no docker was available when solution.sh ran)\nkey,value\nsingle_size_bytes,1000\nmulti_size_bytes,200\nsingle_cold_seconds,60\nsingle_warm_seconds,5\nmulti_cold_seconds,60\nmulti_warm_seconds,5\n' > "$LAB_DIR/results.csv"
  echo "docker not available: wrote illustrative placeholder numbers to results.csv (not measurements)"
fi

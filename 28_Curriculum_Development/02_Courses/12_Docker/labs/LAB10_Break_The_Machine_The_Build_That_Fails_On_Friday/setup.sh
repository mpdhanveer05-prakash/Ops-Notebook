#!/usr/bin/env bash
# C12-LAB10 setup: create a small repository with six seeded build faults and a ci.sh that builds and
# smoke-tests it. Work only from the CI messages; do not read the seeding code in this file.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab10}"
case "$LAB_DIR" in */c12-lab10|*/c12-lab10/) ;; *) echo "LAB_DIR must end in c12-lab10"; exit 1 ;; esac
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if command -v docker >/dev/null 2>&1; then docker rm -f c12-lab10-orders >/dev/null 2>&1 || true; fi
rm -rf "$LAB_DIR"
R="$LAB_DIR/repo"
mkdir -p "$R/shared" "$R/services/orders/config" "$R/services/orders/tools"
cd "$R"

printf '{"text": "Welcome to Brewbase"}\n' > shared/greeting.json
printf '{"shop": "lab-shop"}\n' > services/orders/config/app.json
cp "$HERE/files/server.js" services/orders/server.js
cat > services/orders/package.json <<'JSON'
{
  "name": "orders",
  "version": "0.1.0",
  "private": true,
  "main": "server.js",
  "license": "UNLICENSED"
}
JSON
cat > services/orders/package-lock.json <<'JSON'
{
  "name": "orders",
  "version": "0.1.0",
  "lockfileVersion": 3,
  "requires": true,
  "packages": { "": { "name": "orders", "version": "0.1.0", "license": "UNLICENSED" } }
}
JSON

# fault 4: Windows line endings in the entrypoint script
printf '#!/bin/sh\r\nexec node server.js\r\n' > services/orders/docker-entrypoint.sh
chmod +x services/orders/docker-entrypoint.sh

# fault 6: a "probe" that is an ELF header for the architecture this host is NOT (plus the script that should be used)
if [ "$(uname -m)" = "x86_64" ]; then machine='\267'; else machine='\076'; fi
# shellcheck disable=SC2059
printf "\\177ELF\\002\\001\\001\\000\\000\\000\\000\\000\\000\\000\\000\\000\\002\\000${machine}\\000\\001\\000\\000\\000" > services/orders/tools/probe
head -c 40 /dev/zero >> services/orders/tools/probe
chmod +x services/orders/tools/probe
cat > services/orders/tools/probe.sh <<'SH'
#!/bin/sh
wget -q -O /dev/null http://127.0.0.1:3000/healthz
SH
chmod +x services/orders/tools/probe.sh

# fault 2: an over-eager .dockerignore at the repository root
cat > .dockerignore <<'IGN'
.git
**/node_modules
services/orders/config
IGN

# faults 1, 3, 5 live in the Dockerfile
cat > services/orders/Dockerfile <<'DKR'
FROM node:26-alpine
WORKDIR /app
COPY shared/greeting.json ./shared/greeting.json
COPY . .
RUN npm ci --omit=dev
COPY config/ ./config/
USER node
HEALTHCHECK --interval=2s --timeout=2s --start-period=2s --retries=3 CMD ["/app/tools/probe"]
ENTRYPOINT ["./docker-entrypoint.sh"]
DKR

# the "CI pipeline": fault 1 is its build line (wrong context); build-info.txt changes on every run
cat > ci.sh <<'CI'
#!/usr/bin/env bash
# Simulated CI job: stamp, build, run, smoke-test.
set -euo pipefail
cd "$(dirname "$0")"
date +%s%N > services/orders/build-info.txt
docker build --progress=plain -t c12-lab10/orders:ci -f services/orders/Dockerfile services/orders
docker rm -f c12-lab10-orders >/dev/null 2>&1 || true
docker run -d --name c12-lab10-orders -p 127.0.0.1:3010:3000 c12-lab10/orders:ci >/dev/null
for _ in $(seq 1 20); do
  health=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' c12-lab10-orders 2>/dev/null || echo gone)
  running=$(docker inspect -f '{{.State.Running}}' c12-lab10-orders 2>/dev/null || echo false)
  if [ "$running" = "true" ] && [ "$health" = "healthy" ] && curl -fsS http://127.0.0.1:3010/healthz >/dev/null 2>&1; then
    echo "SMOKE OK: container healthy"; exit 0
  fi
  sleep 1
done
echo "SMOKE FAILED: running=$running health=$health" >&2
docker logs --tail 20 c12-lab10-orders >&2 || true
exit 1
CI
chmod +x ci.sh

# fault 4 companion: no .gitattributes exists, so a Windows checkout writes CRLF
echo "Repository ready: $R"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  echo "Run the CI job and read the first error:  bash $R/ci.sh"
else
  echo "docker NOT found: files written. check.sh will run static checks only."
fi

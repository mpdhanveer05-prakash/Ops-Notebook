#!/usr/bin/env bash
# C12-LAB10 reference solution: applies the six fixes.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab10}"
R="$LAB_DIR/repo"
[ -f "$R/ci.sh" ] || { echo "run setup.sh first"; exit 1; }
cd "$R"
# 1 wrong context: build from the repository root so shared/ is inside the context
sed -i 's#-f services/orders/Dockerfile services/orders$#-f services/orders/Dockerfile .#' ci.sh
# 2 over-eager .dockerignore: stop excluding config
printf '.git\n**/node_modules\nservices/orders/build-info.txt\n' > .dockerignore
# 3, 5, 6 Dockerfile: root context paths, dependency-first order, ownership, a script probe
cat > services/orders/Dockerfile <<'DKR'
FROM node:26-alpine
WORKDIR /app
COPY --chown=node:node services/orders/package.json services/orders/package-lock.json ./
RUN npm ci --omit=dev
COPY --chown=node:node shared/greeting.json ./shared/greeting.json
COPY --chown=node:node services/orders/config/ ./config/
COPY --chown=node:node services/orders/server.js ./server.js
COPY --chown=node:node --chmod=755 services/orders/docker-entrypoint.sh ./docker-entrypoint.sh
COPY --chown=node:node --chmod=755 services/orders/tools/probe.sh ./tools/probe.sh
RUN mkdir -p /app/data && chown node:node /app/data
USER node
HEALTHCHECK --interval=2s --timeout=2s --start-period=2s --retries=3 CMD ["/app/tools/probe.sh"]
ENTRYPOINT ["./docker-entrypoint.sh"]
DKR
rm -f services/orders/tools/probe
# 4 CRLF: strip carriage returns and pin line endings for shell scripts
sed -i 's/\r$//' services/orders/docker-entrypoint.sh services/orders/tools/probe.sh
printf '*.sh text eol=lf\n' > .gitattributes
echo "Fixes applied in $R"

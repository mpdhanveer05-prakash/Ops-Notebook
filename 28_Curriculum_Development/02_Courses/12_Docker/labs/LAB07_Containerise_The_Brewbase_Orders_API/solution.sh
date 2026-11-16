#!/usr/bin/env bash
# C12-LAB07 reference solution: writes Dockerfile and .dockerignore into the working folder.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab07}"
APP="$LAB_DIR/orders-api"
[ -d "$APP" ] || { echo "run setup.sh first"; exit 1; }
cat > "$APP/.dockerignore" <<'IGN'
.git
.gitignore
node_modules
npm-debug.log
.env
.env.*
Dockerfile
.dockerignore
IGN
cat > "$APP/Dockerfile" <<'DKR'
FROM node:26-alpine

LABEL org.opencontainers.image.title="orders-api" \
      org.opencontainers.image.source="https://example.invalid/brewbase/orders-api"

ENV NODE_ENV=production
WORKDIR /app

# Dependencies first: this layer is rebuilt only when the manifests change.
COPY --chown=node:node package.json package-lock.json ./
RUN npm ci --omit=dev

COPY --chown=node:node server.js ./

USER node
EXPOSE 3000

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:3000/healthz || exit 1

# Exec form: node is PID 1 and receives SIGTERM directly.
CMD ["node", "server.js"]
DKR
echo "Wrote $APP/Dockerfile and $APP/.dockerignore"

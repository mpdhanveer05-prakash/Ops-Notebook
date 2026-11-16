# C12-L07 Containerise the Brewbase orders API: reference solution and marking notes

`labs/LAB07_Containerise_The_Brewbase_Orders_API/solution.sh` writes this solution into the working folder.

## Dockerfile

```dockerfile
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
```

## .dockerignore

```text
.git
.gitignore
node_modules
npm-debug.log
.env
.env.*
Dockerfile
.dockerignore
```

## Why each requirement is met

| Requirement | How the solution meets it |
|---|---|
| 1 Builds | Only three files are copied; no step needs network access other than the base image pull (the service has no dependencies, so `npm ci` completes from the lock file) |
| 2 Pinned LTS, `NODE_ENV` | `FROM node:26-alpine` (a pinned major version; check the LTS status when you reuse this) and `ENV NODE_ENV=production` |
| 3 Install before source | `COPY package.json package-lock.json`, `RUN npm ci --omit=dev`, then `COPY server.js` |
| 4 Non-root | `USER node`; `/whoami` reports a non-zero UID |
| 5 Exec form, quick stop | `CMD ["node", "server.js"]` and the service's `SIGTERM` handler closes the server and exits 0 |
| 6 Health | `HEALTHCHECK` with `wget`; `/healthz` returns 200 |
| 7 No `.env` | Only named files are copied, and `.env` is also ignored |
| 8 `.dockerignore` | Lists `.git`, `node_modules`, `.env` and more |

## Marking notes

- Accept other valid choices: `node:26-slim` with a `node -e` health check, `COPY --chown` replaced by a final `RUN chown -R`, `ENTRYPOINT` in exec form, or `docker init` output that was reviewed and corrected. Do not accept `latest`, shell-form `CMD`, `COPY . .` before `npm ci`, a missing `USER`, or secrets in `ENV`/`ARG`.
- A learner who writes `COPY . .` but has a correct `.dockerignore` passes requirement 7 but loses the point for requirement 3 unless the manifests are copied and installed first.
- The review comments (assignment text) must give reasons, not restate the instruction: "non-root so a compromised process cannot write to the image" is a reason; "sets the user" is not.
- Verification status: the static checks of `check.sh` were run offline against this solution. The build, run, non-root, stop-time and image-content checks were not run because Docker was not installed on the authoring machine. The stand-in service was run directly with Node.js to confirm `/healthz` and `/whoami`.

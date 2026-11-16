# C12-L10 Break the machine: the build that fails on Friday: reference solution and marking notes

`labs/LAB10_Break_The_Machine_The_Build_That_Fails_On_Friday/solution.sh` applies these fixes. Faults appear in this order when `ci.sh` is run repeatedly; the exact message wording depends on the Docker and BuildKit versions and was not captured from a run on the authoring machine (Docker was not installed there), so mark the reasoning and evidence, not a verbatim message.

| # | Fault | First message (shape) | Proof | Fix | Preventive CI check |
|---|---|---|---|---|---|
| 1 | Wrong context: `ci.sh` builds with `services/orders` as the context, but the Dockerfile copies `shared/greeting.json` from the repository root | `failed to compute cache key ... "/shared/greeting.json": not found` | The last argument of `docker build` in `ci.sh`; `ls services/orders/shared` does not exist | Build with the repository root as the context (`-f services/orders/Dockerfile .`) and rewrite the `COPY` paths relative to the root | Offline `COPY` pre-flight against the context; `docker build` in CI from a clean checkout |
| 2 | Over-eager `.dockerignore` at the repository root excludes `services/orders/config` | `"/services/orders/config": not found` (appears after fix 1, because the root ignore file now applies) | `cat .dockerignore`; the file exists on disk | Remove the exclusion (and keep only what must be hidden: `.git`, `**/node_modules`, the stamp file) | The same pre-flight, which also checks each `COPY` source against `.dockerignore` |
| 3 | Cache busting: `COPY . .` before `npm ci`, and `ci.sh` writes `build-info.txt` into the tree on every run | No error: second run is slow and `npm ci` is not `CACHED` | `--progress=plain` on two runs shows the first non-`CACHED` step is the `COPY . .` or what follows | Copy manifests, run `npm ci`, then copy named source files only; ignore the stamp file | Record warm-build time; fail if the dependency step is not `CACHED` on a repeat build |
| 4 | CRLF in `docker-entrypoint.sh` | Container exits at once with `no such file or directory` for the entrypoint (the exit code may be 127 or another; read the message) | `tr -cd '\r' < docker-entrypoint.sh \| wc -c` is above 0; `file` reports CRLF | Strip carriage returns; add `.gitattributes` with `*.sh text eol=lf`; `git add --renormalize .` | CI step that fails when any `*.sh` contains a carriage return |
| 5 | Root-owned files with `USER node`; the service writes to `/app/data` | Container exits with `EACCES` (permission denied) creating the data marker file | `docker run --rm --entrypoint sh IMAGE -c 'ls -ld /app /app/data; id'` shows root ownership and `uid=1000(node)` | `COPY --chown=node:node`, and `RUN mkdir -p /app/data && chown node:node /app/data` before `USER` | Smoke test that starts the container as the production user and exercises a write |
| 6 | Foreign-architecture file used by the health check (`/app/tools/probe`) | Container runs but stays `unhealthy`; health log says `exec format error` | `file tools/probe` or `od -c` shows an ELF header for the other architecture; `uname -m` | Use the shell script probe (`probe.sh`) with `COPY --chmod=755` | Check the architecture of any vendored binary in CI, or forbid binaries in the repository; wait for `healthy` in the smoke test |

## Final state

The reference Dockerfile (root context):

```dockerfile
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
```

with `ci.sh` building `-f services/orders/Dockerfile .`, a root `.dockerignore` that does not hide `services/orders/config`, and a `.gitattributes` containing `*.sh text eol=lf`.

## Marking notes

- Fault 3 is only visible by comparing two runs. A learner who fixes the build but never runs `ci.sh` twice has not met requirement 3. The warm time must be the learner's own measurement; there is no reference time (the 20 s limit is the success criterion).
- Accept equivalent fixes: an allow-list `.dockerignore`, `COPY` of the whole `services/orders` directory after the install if the stamp file is ignored, `chown -R` instead of `--chown` (with a note on the extra layer), a probe written with `node -e`.
- Do not accept: leaving `COPY . .` before `npm ci`, `--network=host` or other workarounds that hide a cause, stripping CRLF only inside the Dockerfile without fixing the repository, running as root to avoid the ownership fault, or removing the health check.
- The report must name a preventive machine check for each fault; "be careful" is not a check.
- Verification status: the scripts were syntax-checked, and the static checks were run offline: all six checks fail after `setup.sh` (the exclusion check only becomes visible once the context is moved, as in the lesson) and pass after `solution.sh`. `ci.sh`, the build, the health status and the warm-build timing were **not** run; Docker was not installed on the authoring machine.

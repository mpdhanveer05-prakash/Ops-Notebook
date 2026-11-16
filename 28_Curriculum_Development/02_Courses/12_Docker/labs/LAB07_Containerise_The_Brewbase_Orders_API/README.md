# C12-LAB07 Containerise the Brewbase orders API

> Lesson: C12-L07 Writing Dockerfiles and containerising a Node.js service · Tier: `local-containers` · Cost: free · About 60 to 90 minutes · Status: draft

## Objective

Write a `Dockerfile` and a `.dockerignore` for the Brewbase `orders-api` (a dependency-free stand-in service), build the image, run it with environment configuration and confirm that `/healthz` responds, the process runs as a non-root UID, `docker stop` completes in under 2 seconds and no `.env` file is inside the image.

## Environment and cost

Ubuntu 24.04 with Docker Engine (or Podman with the `docker` alias). Public base image `node:26-alpine` only. No accounts, no secrets (the `.env` file is a fake planted on purpose), no cost. Node.js is not needed on the host.

## Prerequisites

C12-L07 read; C12-L05 (running containers, ports, environment variables).

## Tools and versions

Docker Engine with BuildKit, Bash, `curl`. Record `docker version`. **Status of this lab:** the scripts were syntax-checked and the static checks were run offline (check fails before your files exist, passes against `solution.sh`) using Git Bash on Windows; the stand-in service was run with Node.js there. The build, run, UID, stop-time and image-content checks have **not** been run against a real Docker daemon, on Ubuntu 24.04 or in CI.

## What you will build

```text
~/c12-lab07/orders-api/
  server.js  package.json  package-lock.json     given
  .env                                           given, fake secret, must NOT be in the image
  node_modules/.cache/x                          given, stale local folder, must NOT be in the image
  Dockerfile  .dockerignore                      YOU write these
```

## Steps

1. **Prepare the folder.**

   ```bash
   bash setup.sh
   ```

   Expected: `Lab folder ready: /home/you/c12-lab07/orders-api` and a line saying whether Docker was found.

2. **Write `.dockerignore`** in `~/c12-lab07/orders-api` so that `.git`, `node_modules` and `.env` are excluded (lesson section 4.2).

3. **Write the `Dockerfile`** following the lesson: pinned base, `NODE_ENV`, manifests then `npm ci --omit=dev`, then the source, `USER node`, `HEALTHCHECK`, exec-form `CMD`.

4. **Build and run.**

   ```bash
   cd ~/c12-lab07/orders-api
   docker build -t c12-lab07/orders-api:lab .
   docker run -d --name c12-lab07-orders -p 127.0.0.1:3000:3000 -e SHOP_NAME=lab c12-lab07/orders-api:lab
   curl -s http://127.0.0.1:3000/healthz
   curl -s http://127.0.0.1:3000/whoami
   ```

   Expected (illustrative): `{"status":"ok"}` and a JSON object with a non-zero `uid` and `"shop":"lab"`.

5. **Test the stop and the image contents.**

   ```bash
   time docker stop c12-lab07-orders
   docker run --rm --entrypoint sh c12-lab07/orders-api:lab -c 'ls -a /app'
   ```

   The stop should be prompt and the listing must not contain `.env`.

6. **Check your work.**

   ```bash
   bash check.sh
   ```

## Validation

`check.sh` runs the static checks on your Dockerfile and `.dockerignore` (base image, no `latest`, non-root `USER`, exec form, `npm ci`, `--omit=dev`, `NODE_ENV`, `HEALTHCHECK`, no `ADD`, instruction order, ignore entries). When Docker is available it also builds the image, starts a container, checks `/healthz`, the UID, the environment variable, the absence of `/app/.env` and that `docker stop` takes under 2000 ms. `SKIP` lines mean a check could not run and was not verified.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... must list .env` | `.dockerignore` missing the line or has trailing spaces | One entry per line, no spaces |
| `docker stop took ... ms` | Shell form `CMD`, or PID 1 is not `node` | Use exec form; `docker exec NAME ps` |
| `/healthz did not respond` | Container exited; port already used | `docker logs c12-lab07-orders`; free port 3000 |
| `npm ci` fails | `package-lock.json` not copied | Copy it with `package.json` |
| `permission denied` on `docker` | User not in the `docker` group | Use `sudo`, or add yourself to the group knowing it is root-equivalent |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Add `--build-arg GIT_SHA=...` and an `org.opencontainers.image.revision` label set from it, declared late in the file.
- Run the container with `--read-only --tmpfs /tmp` and see what breaks.
- Generate a Dockerfile with `docker init` in a copy of the folder and list three things in its output you would change.

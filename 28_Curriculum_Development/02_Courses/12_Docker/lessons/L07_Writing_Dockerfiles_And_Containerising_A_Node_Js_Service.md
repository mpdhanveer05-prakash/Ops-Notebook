---
id: C12-L07
course: C12
module: C12-M3
title: Writing Dockerfiles and containerising a Node.js service
level: beginner
type: hands-on
estimated_minutes: 135
prerequisites: [C12-L05]
environment: local-containers
cost: "Free. Public images only; no accounts and no paid services."
tools: ["Docker Engine with BuildKit on Ubuntu 24.04", "Node.js is NOT needed on the host (the build runs in the container)", "Bash", "curl"]
diagrams: []
labs: [C12-LAB07]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Writing Dockerfiles and containerising a Node.js service

## 1. Lesson introduction

Until now you have run containers that other people built. Today Brewbase gets its first container of its own. The `orders-api` is a Node.js service that takes orders and answers `GET /healthz`. A developer has already tried to containerise it with a three-line file copied from a blog post: `FROM node`, `COPY . .`, `CMD npm start`. It works on the laptop. In staging three things go wrong. The image contains the developer's `.env` file with a database password. `docker stop` takes ten seconds and ends with a kill, so in-flight orders are cut off. And the process runs as root, which makes a small bug in the service into a bigger problem than it needs to be.

A **Dockerfile** is the text recipe that turns a source directory into an image. It looks simple, and the simplicity is the trap: each line has behaviour that matters, such as where the build context ends, which form of `CMD` makes your program PID 1, and which user the process runs as. In this lesson you learn the instructions one by one, why each exists, and how to combine them into a Dockerfile that is correct on the first try. You then containerise the Brewbase `orders-api` and prove with checks that it runs as a non-root user, answers its health endpoint, stops quickly and contains no `.env` file.

**The problem this lesson solves:** a Dockerfile that merely "works" can leak secrets, run as root, ignore the stop signal and rebuild slowly. Knowing what each instruction does lets you write one that is safe, small in effect and fast to stop.

## 2. Prerequisites

- C12-L05: you can run containers with environment variables, ports and mounts, and you know that an image is made of layers.
- Basic Node.js vocabulary: `package.json`, `package-lock.json`, `npm ci`. You do not need to write Node.js code; the lab provides a small service.
- Docker Engine on Ubuntu 24.04 (or Podman with the `docker` command alias). Without Docker you can read the lesson and run the lab's static checks.

**Self-check:**

1. What is an image layer? (A read-only filesystem change set; an image is a stack of layers and a container adds a writable layer on top.)
2. What does `-p 127.0.0.1:3000:3000` do? (Publishes container port 3000 on the host's loopback interface only.)
3. What signal does `docker stop` send first? (`SIGTERM`, then `SIGKILL` after the grace period.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write a Dockerfile using `FROM`, `WORKDIR`, `COPY`, `RUN`, `ENV`, `ARG`, `EXPOSE`, `USER`, `ENTRYPOINT` and `CMD` correctly.
2. Explain the build context and use `.dockerignore` to keep secrets and noise out of it.
3. Containerise the Brewbase `orders-api` (Node.js LTS) so that it runs as a non-root user and shuts down gracefully.
4. Compare exec and shell forms and `ENTRYPOINT` plus `CMD` combinations and choose one for a given service.

## 4. Conceptual explanation

### 4.1 A Dockerfile is a list of steps that produce layers

A Dockerfile is a plain text file, normally named `Dockerfile`, read from top to bottom by the **builder** (BuildKit in current Docker Engine). Most instructions add a **layer** to the image: a stored set of file changes. Other instructions only record **metadata** (the default command, the user, environment variables) that is saved in the image configuration and applied when a container starts. The distinction matters later when we talk about caching, but you can already use it to read a Dockerfile: `RUN`, `COPY` and `ADD` change files; `ENV`, `USER`, `EXPOSE`, `LABEL`, `WORKDIR` (mostly), `CMD` and `ENTRYPOINT` describe how the image should run.

A build starts from a **base image** and applies the instructions in order. Here is the reference for the instructions this lesson uses.

| Instruction | What it does | Notes you need |
|---|---|---|
| `FROM image:tag` | Sets the base image for this stage | Pin a tag (`node:26-alpine`), never rely on the implicit `latest`. Every Dockerfile starts with it (only `ARG` may come before) |
| `WORKDIR /app` | Sets the working directory for the following instructions and for the running container; creates it if missing | Use absolute paths. Prefer it to `RUN cd` |
| `COPY src dest` | Copies files from the build context into the image | Prefer it to `ADD`. Add `--chown=user:group` to set ownership at copy time |
| `ADD src dest` | Like `COPY`, but also unpacks local tar archives and can fetch URLs | The extra behaviour surprises people. Use `COPY` unless you specifically need those features |
| `RUN command` | Runs a command at build time and saves the result as a layer | Used to install dependencies. Combine related commands to keep layers meaningful |
| `ENV KEY=value` | Sets an environment variable in the image **and** in the running container | Visible to anyone who inspects the image. Never put secrets here |
| `ARG NAME[=default]` | Declares a **build-time** variable passed with `--build-arg` | Not available at run time, but its value is still recorded in the image history. Never put secrets here either |
| `EXPOSE 3000` | Documents the port the service listens on | Metadata only. It does **not** publish the port; `-p` or Compose does |
| `USER name` | Sets the user (and optionally group) for later `RUN` instructions and for the container's main process | The single most important hardening line |
| `LABEL key=value` | Adds metadata to the image | Use the standard OCI keys in section 4.7 |
| `HEALTHCHECK` | Defines a command Docker runs inside the container to decide `healthy` or `unhealthy` | Section 4.8 |
| `ENTRYPOINT` / `CMD` | Define what runs when the container starts | Section 4.5; the most commonly misunderstood pair |

**ENV or ARG?** Use `ARG` for something that only matters while building (a version number, a build date). Use `ENV` for something the running program reads (`NODE_ENV=production`, a default port). For values that must be different per environment, such as a database password, use neither: pass them when the container starts (`docker run -e`, an env file, Compose, or a secret mechanism, as the Compose and security lessons show) and keep them out of the image.

### 4.2 The build context and `.dockerignore`

When you run `docker build .`, the final `.` is the **build context**: the directory whose contents are made available to the builder. `COPY` can only see files inside the context, and a path that points outside it (such as `../shared`) is refused. With BuildKit only the files a `COPY` or `ADD` actually needs are transferred, but anything in the context *can* be copied by a broad instruction such as `COPY . .`. That includes things you never meant to ship: `.git`, `node_modules` built for your laptop, local test data, editor files and, crucially, `.env` files with passwords.

A file named `.dockerignore`, placed at the **root of the context**, lists paths the builder pretends do not exist. A reasonable starting point for a Node.js service:

```text
.git
node_modules
npm-debug.log
.env
.env.*
Dockerfile
.dockerignore
```

Three consequences are worth stating plainly. First, ignoring `node_modules` is not only about size: modules compiled on your laptop can be for the wrong operating system or CPU. The image should install its own with `npm ci`. Second, `.dockerignore` is a safety net for secrets, but the best protection is not having secrets in the repository at all. Third, an ignored file that a `COPY` names explicitly causes a "not found" error, which is how an over-broad ignore file breaks builds (a case the build-debugging lesson works through).

### 4.3 Why `npm ci` and a lock file

`npm install` may update versions within the ranges in `package.json`. `npm ci` ("clean install") installs exactly what `package-lock.json` records, fails if the lock file and `package.json` disagree, and deletes any existing `node_modules` first. That makes the image reproducible: the same source gives the same dependency tree. `--omit=dev` leaves out development dependencies such as test runners, which a production image does not need. Setting `NODE_ENV=production` tells many libraries to use their production behaviour; it is a convention that Express-style frameworks and several libraries follow, so set it explicitly rather than relying on the platform.

Commit `package-lock.json`. Without it `npm ci` refuses to run, and without `npm ci` two builds of the "same" commit can contain different dependency versions.

### 4.4 Choosing a Node.js base image

The official `node` images come in several variants. The Node.js project designates even-numbered major versions as **LTS** (long-term support) lines. When this lesson was written the current LTS line was Node.js 26; confirm the current status on the Node.js release schedule before you pin, because the answer changes each year. The lab uses `node:26-alpine`.

- `node:26` (Debian-based, full): largest, includes build tools; easiest when native modules must compile.
- `node:26-slim` (Debian-based, trimmed): a smaller Debian-based image.
- `node:26-alpine` (Alpine Linux, musl libc): the smallest of the three; uses `busybox` tools such as `wget` and `ash`. Some prebuilt native modules assume glibc and fail on Alpine, so test your dependencies.

Pin the **major** version at least; pinning the exact version or the image digest (`node:26-alpine@sha256:...`) gives stronger reproducibility at the price of manual updates. Do not use a bare `node` or `node:latest`: the next build might change the major version without any change in your repository. This course does not quote image sizes because they change with every release; measure them yourself with `docker image ls`.

### 4.5 `ENTRYPOINT`, `CMD`, exec form and shell form

Every container runs one main process. The Dockerfile chooses it with `ENTRYPOINT` and `CMD`, and each can be written in two forms.

**Exec form** is a JSON array: `CMD ["node", "server.js"]`. Docker starts exactly that program, with no shell in between. **Shell form** is plain text: `CMD node server.js`. Docker runs it as `/bin/sh -c "node server.js"`, so a **shell is PID 1** and your program is, at best, its child.

That difference decides whether the service stops cleanly. `docker stop` sends `SIGTERM` to PID 1 and waits (10 seconds by default) before sending `SIGKILL`. A shell used as PID 1 does not reliably forward the signal to its child (some shells replace themselves with a simple final command, others do not). The result is the classic symptom: the service ignores the stop request, and Docker kills it after the timeout, so graceful shutdown code never runs. Exec form makes your program PID 1, so the signal reaches it directly.

There is a second half to the story. In Linux, PID 1 of a PID namespace is special: a signal for which the process has installed **no handler** is ignored, instead of applying its default action (which for `SIGTERM` would be to terminate). Node.js does not install a `SIGTERM` handler by default, so a Node.js program as PID 1 will not exit on `docker stop` unless the code handles the signal. The Brewbase service therefore listens for `SIGTERM`, stops accepting connections, finishes the requests in flight and exits with status 0. If you cannot change the code, `docker run --init` (or `init: true` in Compose) inserts a tiny init process that forwards signals and reaps zombies.

**How `ENTRYPOINT` and `CMD` combine.** `ENTRYPOINT` is the fixed program; `CMD` provides default arguments (or the default command when there is no `ENTRYPOINT`). Arguments after the image name in `docker run` replace `CMD`; `--entrypoint` replaces `ENTRYPOINT`.

| Dockerfile | `docker run IMAGE` runs | `docker run IMAGE --port 80` runs |
|---|---|---|
| `CMD ["node","server.js"]` | `node server.js` | Error: `--port` is treated as the command |
| `ENTRYPOINT ["node","server.js"]` | `node server.js` | `node server.js --port 80` |
| `ENTRYPOINT ["node"]` and `CMD ["server.js"]` | `node server.js` | `node --port 80` (CMD replaced) |
| `CMD node server.js` (shell form) | `/bin/sh -c "node server.js"` | Error, as the first row |

**Choosing.** For a service that always runs one program, plain `CMD ["node", "server.js"]` is simplest and lets an operator run `docker run IMAGE sh` to get a shell for debugging. Use `ENTRYPOINT` when the image is a *tool* whose arguments change (a CLI image), or when you need a wrapper script that does set-up and then `exec`s the real program: end such a script with `exec "$@"` so the real program replaces the shell and becomes PID 1.

### 4.6 Running as a non-root user

By default a container's process runs as root (UID 0) inside the container. That root is limited by namespaces and a reduced set of capabilities, but it is still the owner of everything in the image and has more power than a web service needs. If an attacker takes over the process, running as an unprivileged user limits what they can read, write and install. The official `node` images include an unprivileged user named `node`, so the Dockerfile only has to select it with `USER node`.

The catch is **file ownership**. Files copied with a plain `COPY` are owned by root, so an unprivileged process can read them (if the mode allows) but cannot write to them. If the service writes to a directory such as `/app/data`, create the directory and give it to the user. The shortcut is `COPY --chown=node:node` for copied files, and `RUN mkdir -p /app/data && chown node:node /app/data` for new directories, placed before `USER node`. A non-root user also cannot bind ports below 1024, so listen on 3000 or higher and publish to a lower host port if required.

### 4.7 OCI labels

The Open Container Initiative defines standard label keys under `org.opencontainers.image.`. The most useful are `.source` (the repository URL), `.revision` (the Git commit), `.version`, `.created` and `.title`. They make an image traceable: from a running container you can find the commit that built it. Values such as the revision change on every build, so pass them as build arguments from CI (`--build-arg GIT_SHA=...`) and set the label from the argument. Putting a changing `ARG` early in the file can invalidate the cache, so declare it near the end (the build-debugging lesson explains why).

### 4.8 `HEALTHCHECK`

`HEALTHCHECK` defines a command that Docker runs periodically inside the container. An exit code of 0 means healthy and 1 means unhealthy. Options control the schedule: `--interval`, `--timeout`, `--start-period` (a grace period while the service starts) and `--retries`. For the Node.js Alpine image the lab uses BusyBox `wget -q -O /dev/null http://127.0.0.1:3000/healthz`. Slim and full Debian images may have no `curl` or `wget`; in that case use `node -e` with the built-in `http` module. The check must be something the image really contains, or the container will be reported unhealthy for the wrong reason (lesson L06). In plain Docker a health state is information; it does not restart the container, although Compose and orchestrators can act on it.

### 4.9 Building: flags and BuildKit

`docker build -t c12-lab07/orders-api:lab .` builds the Dockerfile in the current directory and tags the result. Useful flags: `-f path/Dockerfile` (choose the file), `--progress=plain` (full, unabridged step output, which is what you read when something fails), `--no-cache` (ignore the build cache and rebuild everything) and `--build-arg NAME=value`. Current Docker Engine builds with **BuildKit** by default, and `docker build` is an alias for `docker buildx build`; the older builder is deprecated. If you meet instructions online that say to set `DOCKER_BUILDKIT=1`, you can ignore them on a current installation.

### 4.10 `docker init` and why you still read the output

`docker init` asks a few questions and generates a `Dockerfile`, `compose.yaml`, `.dockerignore` and a `README.Docker.md` for common stacks, including Node.js. It is a good way to see current conventions and a quick start for a new project. It cannot know your service. Review everything it writes: the base image tag, the user, the health check, which files are copied, the port. Treat it as a first draft from a colleague who has not read your code.

## 5. Architecture and working principles

### 5.1 What happens during `docker build`

1. The client packages the **build context** (the directory you named), applying `.dockerignore`, and sends what the builder asks for.
2. The builder pulls the base image named in `FROM` (if it is not already stored) and starts a build container from it.
3. For each instruction in order, the builder checks its **cache**. If the instruction and its inputs are unchanged since an earlier build, it reuses the stored layer and prints `CACHED`. Otherwise it executes the instruction and stores the result as a new layer. Once one instruction misses the cache, every later instruction misses too, because each layer depends on the one before it.
4. Metadata instructions (`ENV`, `USER`, `CMD`, `LABEL`, ...) update the image configuration.
5. The layers and the configuration are assembled into an image and tagged.

The order of the instructions is therefore a design decision. Put what changes **rarely** (the base image, the dependency installation) first and what changes **often** (your source code) last. For Node.js that means copying only `package.json` and `package-lock.json`, running `npm ci`, and only then copying the source. A change to `server.js` then reuses the cached dependency layer. Lesson L08 explores the cache in detail; here it shapes the file.

### 5.2 The orders-api Dockerfile, line by line

This is the reference Dockerfile that the lab's `solution.sh` writes. It builds the stand-in `orders-api` (a small dependency-free Node.js service with `/healthz`, `/whoami` and a graceful `SIGTERM` handler).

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

- `FROM node:26-alpine`: a pinned major version on Alpine. `LABEL`: two OCI keys; the source URL uses the reserved `example.invalid` domain because the real repository does not exist yet.
- `ENV NODE_ENV=production` and `WORKDIR /app`: set the mode, then make `/app` the place everything happens.
- `COPY --chown=node:node package.json package-lock.json ./` then `RUN npm ci --omit=dev`: the dependency layer. `--chown` is needed so that the unprivileged user owns the files; `npm ci` itself runs as root here, which is fine for an install, and the resulting `node_modules` belongs to root and is readable by the `node` user.
- `COPY --chown=node:node server.js ./`: the source, copied after the dependencies. Copying named files, not `.`, means the `.env` file cannot slip in even if `.dockerignore` is wrong.
- `USER node`: every later instruction and the main process run as the unprivileged user. `EXPOSE 3000`: documentation of the port.
- `HEALTHCHECK`: polls `/healthz` every 10 seconds, allows a 5-second start period and marks the container unhealthy after three consecutive failures. `|| exit 1` makes the exit code explicit.
- `CMD ["node", "server.js"]`: exec form, so `node` is PID 1 and the service's `SIGTERM` handler runs on `docker stop`.

### 5.3 What the check script proves, and how

The lab's `check.sh` turns the lesson's claims into tests. It reads the Dockerfile to confirm the structure (non-root `USER`, exec form, `npm ci --omit=dev`, `NODE_ENV`, health check, the order manifests, install, source, and the `.dockerignore` entries). With Docker available it then builds the image, starts a container, calls `/healthz`, calls `/whoami` (which reports the process's UID), checks that `/app/.env` does not exist in the image, and times `docker stop`. The time check uses a threshold of 2000 ms, the success criterion from the course syllabus. It is a pragmatic bound, not a guarantee: on a very slow machine you may need to measure the stop time yourself.

## 6. Real-world engineering examples

All of these are illustrative scenarios, not measurements of real companies.

**Example 1: the leaked `.env` (scenario).** A team pushes an image to a registry that the whole company can read. The image was built with `COPY . .` and contained `.env`. Anyone who could pull the image could read `docker run --rm IMAGE cat /app/.env`. The fix has three layers: copy named files only, list `.env` in `.dockerignore`, and rotate the exposed secret because deleting the image does not un-leak it. Prevention is to keep secrets out of the repository and out of build arguments.

**Example 2: the ten-second deploy (scenario).** A Node.js service takes about ten seconds to stop on every deployment, and some deployments drop requests. The Dockerfile used `CMD npm start`. The shell was PID 1, `npm` was its child and the program a grandchild; `SIGTERM` reached none of the programs that could act on it. Switching to `CMD ["node", "server.js"]` and adding a `SIGTERM` handler made the stop prompt and the shutdown orderly. Prevention: a deploy test that asserts the stop time.

**Example 3: the write that fails only in the container (scenario).** A service writes an upload to `/app/uploads`. It works on the laptop and in a root-owned image, but after `USER node` was added it fails with `EACCES`. The directory belongs to root. The fix is to create it and `chown` it before the `USER` line. Prevention: test the image as the user it will run as, with a write path exercised.

**Example 4: `docker init` as a starting point (scenario).** A junior engineer generates files with `docker init` and commits them unchanged. The generated health check points at a port the service does not use, so the container is permanently `unhealthy`. A review caught it, and the team added a reviewer checklist item: "every generated file was read and the port, user and health check match the service."

## 7. Technical demonstration

Commands are for **Ubuntu 24.04 with Docker Engine**, run in a directory that contains the lab's `orders-api` source (the lab's `setup.sh` creates `~/c12-lab07/orders-api`). Output blocks are **illustrative** (shape, not captured values). The Docker commands were not run on the authoring machine, which had no Docker; the service code itself was run there with Node.js to confirm that `/healthz` and `/whoami` answer.

### 7.1 Build and run

```bash
cd ~/c12-lab07/orders-api
# write the Dockerfile and .dockerignore from section 5.2 and 4.2 (or run the lab solution.sh)
docker build -t c12-lab07/orders-api:lab .
```

```text
[+] Building ...s (9/9) FINISHED
 => [1/5] FROM docker.io/library/node:26-alpine
 => [2/5] WORKDIR /app
 => [3/5] COPY --chown=node:node package.json package-lock.json ./
 => [4/5] RUN npm ci --omit=dev
 => [5/5] COPY --chown=node:node server.js ./
 => exporting to image
```

The exact line count and timings vary. Notice that `COPY server.js` is the last step, after the install.

```bash
docker run -d --name orders -p 127.0.0.1:3000:3000 -e SHOP_NAME=downtown c12-lab07/orders-api:lab
curl -s http://127.0.0.1:3000/healthz
curl -s http://127.0.0.1:3000/whoami
```

```text
{"status":"ok"}
{"uid":1000,"gid":1000,"shop":"downtown","node":"v26.x.y"}
```

`-e SHOP_NAME=downtown` reached the process, and the UID is not 0. In the official `node` image the `node` user normally has UID 1000; the exact number is not important, only that it is not 0.

### 7.2 Check the stop behaviour and the image contents

```bash
time docker stop orders
docker logs orders
docker rm orders
docker run --rm --entrypoint sh c12-lab07/orders-api:lab -c 'ls -a /app'
```

```text
orders
real    0m0.5s        (illustrative: a prompt stop, well under the 10 s grace period)

{"level":"info","msg":"orders-api listening","port":3000,"shop":"downtown"}
{"level":"info","msg":"shutting down","signal":"SIGTERM"}

.  ..  node_modules  package-lock.json  package.json  server.js
```

The log shows the shutdown message, which proves that `SIGTERM` reached the service. The listing shows no `.env`. The numbers in the `time` output are illustrative; the lab measures your own.

### 7.3 What goes wrong with shell form

Replace the last line of the Dockerfile with the shell form `CMD node server.js`, rebuild, run and look at PID 1:

```bash
docker exec orders ps -o pid,args
```

```text
PID   COMMAND
    1 node server.js         (if the shell replaced itself)
or
    1 /bin/sh -c node server.js
    7 node server.js         (if it did not)
```

Whether you see the first or second shape depends on the shell in the image and the command; that unpredictability is the reason to prefer exec form. When PID 1 is a shell, `docker stop` may take the full grace period and end with exit code 137. Restore the exec form afterwards.

### 7.4 A throwaway experiment with `ENTRYPOINT` and `CMD`

```dockerfile
FROM alpine:3.20
ENTRYPOINT ["echo", "hello"]
CMD ["world"]
```

```bash
docker build -q -t c12-l07-echo - < Dockerfile
docker run --rm c12-l07-echo
docker run --rm c12-l07-echo brewbase
docker run --rm --entrypoint echo c12-l07-echo overridden
```

```text
hello world
hello brewbase
overridden
```

The first run uses both parts. The second replaces `CMD` only. The third replaces `ENTRYPOINT`, and Docker also discards the image's `CMD` when `--entrypoint` is given, so only the arguments you typed are used. This is the model to keep in mind when you read other people's Dockerfiles. Remove the image with `docker rmi c12-l07-echo`.

## 8. Hands-on lab

**C12-LAB07: Containerise the Brewbase orders API** (tier: local-containers, free, about 60 to 90 minutes). Full instructions: `labs/LAB07_Containerise_The_Brewbase_Orders_API/README.md`.

Summary: you receive a small Node.js service that stands in for the Brewbase `orders-api`, plus a fake `.env` and a local `node_modules` folder that must **not** end up in the image. You write a `Dockerfile` and a `.dockerignore`, build the image, run it with environment configuration and confirm that `/healthz` responds, the process runs as a non-root UID, `docker stop` completes in under 2 seconds and no `.env` file exists inside the image.

Quick start (Bash on Linux with Docker Engine):

```bash
cd labs/LAB07_Containerise_The_Brewbase_Orders_API
bash setup.sh        # creates ~/c12-lab07/orders-api with the service, a fake .env and a stale node_modules
# write ~/c12-lab07/orders-api/Dockerfile and .dockerignore
bash check.sh        # PASS/FAIL lines; exits non-zero if anything fails
```

`solution.sh` writes a reference Dockerfile and `.dockerignore`; use it after your own attempt. `cleanup.sh` removes the container, the image and the folder. Without Docker, `check.sh` runs the static checks on your two files and prints `SKIP` for the build and run checks.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `COPY failed: file not found in build context` | The path is outside the context, or `.dockerignore` excludes it | Check the path relative to the context root; read `.dockerignore` |
| `.env` is inside the image | `COPY . .` with no ignore rule | Copy named files and add `.env` to `.dockerignore` |
| `npm ci` fails: "can only install with an existing package-lock.json" | The lock file was not copied or not committed | Copy `package-lock.json` before the install and commit it |
| `docker stop` takes about 10 seconds, exit code 137 | Shell form `CMD`, or no `SIGTERM` handler in the program | Use exec form; handle `SIGTERM`; or `docker run --init` |
| `EACCES: permission denied` when the service writes a file | Files and directories are owned by root, process runs as `node` | `COPY --chown`, or `mkdir` and `chown` before `USER` |
| The container is `unhealthy` but `curl` from the host works | The health check uses a tool the image lacks, or the wrong port or interface | Run the check by hand with `docker exec`; use `wget` on Alpine or `node -e` |
| Rebuilds reinstall dependencies on every code change | `COPY . .` comes before `npm ci` | Copy the manifests, install, then copy the source |
| `Error: Cannot find module` at start | `node_modules` from the laptop was copied over the image's, or `--omit=dev` removed a needed package | Ignore `node_modules`; move runtime packages out of `devDependencies` |
| `bind: address already in use` on `docker run -p` | Another process uses host port 3000 | Stop it, or publish another port with `-p 127.0.0.1:3100:3000` |
| Build works locally and fails in CI with a different base image | Unpinned tag changed | Pin the major version (or digest) in `FROM` |

**Debugging the lab check.** `FAIL manifests copied, then npm ci, then source` means the order is wrong; look at the line numbers of your `COPY package...`, `RUN npm ci` and the later `COPY`. `FAIL docker stop took ... ms` means PID 1 did not exit promptly: confirm with `docker exec NAME ps` which process is PID 1 and check that you used exec form.

## 10. Best practices

- **Pin the base image** to at least a major version, and update it deliberately.
- **Copy only what the image needs**, by name, and keep a `.dockerignore` as a second guard.
- **Order instructions from least to most frequently changed** so the cache helps.
- **Use `npm ci --omit=dev`** with a committed lock file and set `NODE_ENV=production`.
- **Run as a non-root user** and give that user only the files and directories it must write.
- **Use exec form** for `CMD` and `ENTRYPOINT`, and make sure the program handles `SIGTERM`.
- **Never place secrets in `ENV`, `ARG`, `COPY` or a layer.** Provide them at run time.
- **Add OCI labels** (`source`, `revision`, `version`) so every image traces back to a commit.
- **Define a `HEALTHCHECK`** with a command that exists in the image, and a start period.
- **Treat generated Dockerfiles as drafts** and read every line.
- **Keep the image single-purpose:** one main process per container.

## 11. Knowledge check

Answers are in `exercises/L07_answers.md`.

1. **(Multiple choice)** What does `EXPOSE 3000` do?
   a) Publishes port 3000 on the host  b) Opens the firewall for port 3000  c) Documents that the service listens on 3000 and does nothing else  d) Makes the container reachable from other hosts

2. **(Multiple choice)** Which `COPY` line makes the unprivileged `node` user the owner of the copied file?
   a) `COPY server.js ./`  b) `COPY --chown=node:node server.js ./`  c) `COPY --user=node server.js ./`  d) `USER node` placed after the `COPY`

3. **(Conceptual)** Explain the difference between `ARG` and `ENV`, and why neither is suitable for a database password.

4. **(Predict the output)** The image has `ENTRYPOINT ["echo", "order:"]` and `CMD ["none"]`. What do `docker run IMAGE` and `docker run IMAGE 42` print?

5. **(Scenario)** A Node.js container takes ten seconds to stop and the log shows no shutdown message. The Dockerfile ends with `CMD npm start`. Give two causes that may both apply and the fix for each.

6. **(Conceptual)** What is the build context, and what happens if a `COPY` names a file listed in `.dockerignore`?

7. **(Scenario)** After adding `USER node`, the service fails with `EACCES: permission denied, mkdir '/app/data'`. Explain why and give the minimal Dockerfile change.

8. **(Command reading)** What does the following line do, and which of its options controls the grace period at start-up?
   `HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 CMD wget -q -O /dev/null http://127.0.0.1:3000/healthz || exit 1`

9. **(Practical)** Reorder these lines so that a change to `server.js` does not reinstall dependencies: `COPY server.js ./`, `RUN npm ci --omit=dev`, `COPY package.json package-lock.json ./`, `WORKDIR /app`, `FROM node:26-alpine`.

## 12. Practical assignment

**Scenario.** The Brewbase team needs a first container image for `orders-api` that is safe to run in staging. Complete **C12-LAB07**, then add a short review comment to your Dockerfile for each of the eight decisions in the requirements.

**Requirements.**

1. `Dockerfile` and `.dockerignore` exist in `~/c12-lab07/orders-api`, and the image builds.
2. The base image is a pinned Node.js LTS image (not `latest`), and `NODE_ENV=production` is set.
3. Dependencies are installed with `npm ci --omit=dev` **before** the source is copied.
4. The process runs as a non-root UID (verified with `/whoami`).
5. `CMD` or `ENTRYPOINT` uses exec form, and `docker stop` completes in under 2 seconds.
6. `/healthz` responds when the container runs with `-e SHOP_NAME=lab`, and the image has a `HEALTHCHECK`.
7. No `.env` file exists in the image (`docker run --rm --entrypoint sh IMAGE -c 'ls -a /app'`).
8. `.dockerignore` lists at least `.git`, `node_modules` and `.env`.

Acceptance: `bash check.sh` prints PASS for every check (SKIP lines are acceptable only where Docker is unavailable, and you must then run those checks by hand). Hints: `exercises/L07_hints.md`. Reference solution: `exercises/L07_solution.md`.

## 13. Lesson summary

- A Dockerfile is read top to bottom; instructions either add a layer or record metadata. `FROM` first, pinned.
- The build context is the directory sent to the builder; `COPY` cannot reach outside it; `.dockerignore` at its root hides paths, including secrets.
- `COPY` over `ADD`; `ENV` is for run-time settings, `ARG` for build-time; neither is for secrets; `EXPOSE` only documents.
- `npm ci --omit=dev` with a committed lock file gives reproducible, smaller installs; copy manifests before source.
- Exec form makes your program PID 1; PID 1 ignores signals it has no handler for, so Node.js must handle `SIGTERM` (or use `--init`). `docker stop` sends `SIGTERM`, then `SIGKILL` after 10 seconds by default.
- `ENTRYPOINT` is the fixed program; `CMD` supplies default arguments; `docker run` arguments replace `CMD`.
- `USER` selects an unprivileged user; use `COPY --chown` and `chown` so it can write where it must.
- OCI labels trace an image to its commit; `HEALTHCHECK` must use a command that exists in the image.
- `docker init` is a draft generator; review everything.

**Next:** C12-L08 makes builds fast and images small with layer caching, multi-stage builds and BuildKit mounts, using the .NET `inventory-api`.

## 14. Further learning

All optional.

- **Docker: Building best practices** (Docker Inc.): official guidance on base images, caching, `.dockerignore`, non-root users and health checks. https://docs.docker.com/build/building/best-practices/
- **Docker documentation** (Docker Inc.): the Dockerfile reference and `docker build` reference. https://docs.docker.com/
- **Docker: Get started guides and workshop** (Docker Inc.): a hands-on path that containerises a Node.js application. https://docs.docker.com/get-started/
- **OWASP Docker Security Cheat Sheet** (OWASP Foundation): the least-privilege rules behind `USER` and secrets handling. https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html

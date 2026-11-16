# C12-L07 Writing Dockerfiles and containerising a Node.js service: knowledge check answers

1. **c.** `EXPOSE` is documentation (image metadata). It does not publish the port (that is `-p` or Compose `ports`), does not touch a firewall and does not change reachability.

2. **b.** `COPY --chown=node:node` sets ownership at copy time. (a) copies as root; (c) is not a valid flag; (d) `USER` affects later `RUN` instructions and the running process, not the owner of files that were already copied.

3. `ARG` is a build-time variable set with `--build-arg`; it is not present in the running container's environment, but its value is stored in the image history. `ENV` is stored in the image configuration and set in every container started from it, so anyone who can pull or inspect the image can read it. A password in either one is therefore readable from the image. Passwords should be provided at run time (environment from the orchestrator, an env file kept out of the image, a mounted secret) or, at build time, through a secret mount.

4. `docker run IMAGE` prints `order: none` (the entrypoint with the default `CMD` argument). `docker run IMAGE 42` replaces `CMD`, so it prints `order: 42`.

5. Cause 1: shell form means a shell (or `npm`, which in turn starts `node`) is PID 1 and does not forward `SIGTERM` to the program; fix: exec form `CMD ["node", "server.js"]`, which starts `node` directly instead of through `npm start`. Cause 2: even as PID 1, Node.js ignores `SIGTERM` unless the code installs a handler (PID 1 gets no default signal action); fix: add a `SIGTERM` handler that closes the server and exits, or run the container with `--init` (or `init: true`). Both apply: the missing log line shows no handler ran.

6. The build context is the directory (or URL) given as the last argument of `docker build`; it is what the builder can see, and `COPY` cannot reach outside it. A path matched by `.dockerignore` is treated as nonexistent, so a `COPY` that names it fails with a "not found" error (and a wildcard copy silently skips it).

7. The directory `/app/data` does not exist or is owned by root, and the process now runs as the unprivileged `node` user, which cannot create or write there. Minimal change, before the `USER` line: `RUN mkdir -p /app/data && chown node:node /app/data`. Alternatively create the directory with a `COPY --chown` of a prepared folder.

8. It tells Docker to run `wget` quietly against the local `/healthz` endpoint every 10 seconds (`--interval`), allow 3 seconds per attempt (`--timeout`), and report `unhealthy` after 3 consecutive failures (`--retries`). `--start-period=5s` is the start-up grace period: failures in the first 5 seconds do not count towards the retry limit. `|| exit 1` makes any wget failure exit with 1.

9. `FROM node:26-alpine`, `WORKDIR /app`, `COPY package.json package-lock.json ./`, `RUN npm ci --omit=dev`, `COPY server.js ./`. The manifests and install come first, so a change in `server.js` only invalidates the last layer.

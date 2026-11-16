# C12-L07 Containerise the Brewbase orders API: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the skeleton</summary>

Start with `FROM node:26-alpine`, `WORKDIR /app`, then decide what has to be copied. The service needs three files: `package.json`, `package-lock.json` and `server.js`. Everything else in the folder (`.env`, `node_modules`) must stay out of the image.
</details>

<details>
<summary>Hint 2: dependencies before source</summary>

Copy the two manifest files, run `npm ci --omit=dev`, and only then copy `server.js`. If you write `COPY . .` first, you lose the cache benefit and risk copying `.env`.
</details>

<details>
<summary>Hint 3: running as the node user</summary>

The base image already has a user called `node`. Put `USER node` after the install. Use `COPY --chown=node:node` for the copied files. You do not need to create a user or write to a directory in this lab.
</details>

<details>
<summary>Hint 4: stopping quickly</summary>

Use exec form: `CMD ["node", "server.js"]`. The service already handles `SIGTERM`. If `check.sh` reports a slow stop, run `docker exec orders ps` and look at which process is PID 1.
</details>

<details>
<summary>Hint 5: the health check</summary>

The Alpine image has BusyBox `wget`. A working line is `HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 CMD wget -q -O /dev/null http://127.0.0.1:3000/healthz || exit 1`. Use `127.0.0.1`, not `localhost`, so the check does not depend on name resolution.
</details>

<details>
<summary>Hint 6: .dockerignore and the .env test</summary>

List `.git`, `node_modules`, `.env` and `.env.*`, one per line, at the root of the folder that contains the Dockerfile. To test, run `docker run --rm --entrypoint sh c12-lab07/orders-api:lab -c 'ls -a /app'` and make sure `.env` is not in the listing.
</details>

<details>
<summary>Hint 7: the review comments</summary>

Add one comment line above each of the eight decisions (base image, `NODE_ENV`, dependency order, non-root user, exec form, health check, no `.env`, `.dockerignore`) saying in one sentence why the line is there.
</details>

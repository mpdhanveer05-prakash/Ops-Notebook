# C12-L18 Harden and scan the Brewbase images: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start from the static check</summary>

Run `bash check.sh --static` first. It names each missing control. You do not need Docker for it. Fix one `FAIL` at a time.
</details>

<details>
<summary>Hint 2: the Dockerfile</summary>

Two changes. Replace the `ENV DB_PASSWORD=...` line (delete it: the password will arrive at run time), and end the file with `USER 10001:10001`. Use `COPY --chown=10001:10001` for the files so that the application's own code is owned by the user it runs as. The check wants a number, not a name.
</details>

<details>
<summary>Hint 3: the compose keys</summary>

All these are keys on the `orders-api` service: `user`, `read_only`, `tmpfs` (a list, with `/tmp`), `cap_drop` (a list containing `ALL`), `security_opt` (a list with `no-new-privileges:true`), `mem_limit`, `cpus`, `pids_limit`. Check the result with `docker compose config`, which prints the file as Compose understands it.
</details>

<details>
<summary>Hint 4: the secret</summary>

A top-level `secrets:` block defines `db_password` from `./secrets/db_password.txt`, and the service lists `db_password` under its own `secrets:`. Compose then mounts the file at `/run/secrets/db_password`, which the application reads. Do not put the value in `environment`.
</details>

<details>
<summary>Hint 5: it crashes after read_only</summary>

Run `docker compose logs orders-api` and read the error. The stand-in only writes to `/tmp`, so `EROFS` for another path means the `tmpfs` entry is missing or misspelt. If you see `EACCES` for the secret, the file's mode on the host is the cause.
</details>

<details>
<summary>Hint 6: the evidence</summary>

`before.txt` and `after.txt` are plain saved outputs of the scan commands in the README. `EVIDENCE.md` is short: the `docker inspect` line and one paragraph that maps each control to a step in the diagram (non-root removes the root start, `cap_drop` narrows what a taken-over process can do, read-only root stops tools being dropped, limits protect the host, the secret file keeps the password out of the image).
</details>

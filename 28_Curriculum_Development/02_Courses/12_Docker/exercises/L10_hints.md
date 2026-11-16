# C12-L10 Break the machine: the build that fails on Friday: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: how to work</summary>

Run `bash ~/c12-lab10/repo/ci.sh` and read the first error only. Use `--progress=plain` (the script already does) and answer the five questions from the lesson: which step, what message, what did the builder see, what differs from a machine where it works, what is the smallest test. Fix one thing, run `ci.sh` again, and keep a log of each message and fix; it becomes your report.
</details>

<details>
<summary>Hint 2: the first error is about a missing file</summary>

Find the `COPY` that fails, and the directory that `ci.sh` passes as the **last argument** of `docker build`. That directory is the context. The file the `COPY` names is in a different directory. Either move the file or change the context; the second is the right one when several services share files. Remember that changing the context changes every `COPY` path in the Dockerfile.
</details>

<details>
<summary>Hint 3: the file exists but is "not found" after you moved the context</summary>

Look for a `.dockerignore` at the root of the new context. Compare each of its lines with the path in the failing `COPY`. A line that excludes a directory also excludes everything inside it.
</details>

<details>
<summary>Hint 4: the build is slow on the second run</summary>

Run `ci.sh` twice and list the steps that are not `CACHED` the second time. The first one has a changed input above it. Look at what `ci.sh` writes into the source tree before the build, and at where the Dockerfile copies the whole tree relative to `npm ci`. Two fixes together are the most robust: copy only the manifests before the install, and stop the stamp file from being copied.
</details>

<details>
<summary>Hint 5: the container exits immediately after a green build</summary>

Read `docker logs c12-lab10-orders` and the exit code. If a script that exists "is not found", check its line endings (`tr -cd '\r' < file | wc -c`). Fix the file and add `.gitattributes`. If the log shows `EACCES` for a path under `/app`, compare the owner of that path in the image with the user the container runs as.
</details>

<details>
<summary>Hint 6: the container is running but never becomes healthy</summary>

Read the health log: `docker inspect -f '{{json .State.Health}}' c12-lab10-orders`. The check runs a file that is not a script. Find out what kind of file it is with `file`, and which architecture it is for with `uname -m`. Replace it with the script that the repository already contains.
</details>

<details>
<summary>Hint 7: the report</summary>

For each fault write four short lines (message, proof, fix, preventive CI check). A preventive check is something a machine runs, for example `docker build --check`, a script that lists missing `COPY` sources, a step that fails when `*.sh` files contain `\r`, a smoke test that starts the container, or a rule that records warm-build time.
</details>

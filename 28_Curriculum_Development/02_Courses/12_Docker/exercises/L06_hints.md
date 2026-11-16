# C12-L06 Break the machine: five containers that will not stay up: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where to start</summary>

Run `docker compose -f ~/c12-lab06/compose.yaml ps -a`. Write down, for each service, the status and the exit code. Do not open the project files yet. The exit codes already split the five services into groups: not found or not executable at start, killed by a signal, and application errors.
</details>

<details>
<summary>Hint 2: one service has no log output at all</summary>

If a service exited with 137 and `docker compose logs SERVICE` is empty, the process was killed before it could print. Run `docker inspect -f '{{.State.OOMKilled}}' $(docker compose -f ~/c12-lab06/compose.yaml ps -aq oom)`. Then compare the memory limit in `compose.yaml` with what the service allocates (the program is short; read `svc/oom/app.py` after you have the evidence).
</details>

<details>
<summary>Hint 3: two services fail when the file "exists"</summary>

For a service that says "no such file or directory" for a script that is clearly in the image, look at the first line of the script with `od -c` and look for `\r`. For a service that cannot run its entrypoint with "exec format error", compare `docker image inspect -f '{{.Architecture}}' IMAGE` with `uname -m`, and run `file` on the file that was copied in.
</details>

<details>
<summary>Hint 4: the config service</summary>

On the host, run `ls -ld ~/c12-lab06/conf/app.conf`. A directory where a file is expected means the bind-mount source was missing at start. Remove the directory (it is empty), create a real file whose first line is `mode=production`, and recreate the container.
</details>

<details>
<summary>Hint 5: rebuilding</summary>

After you change a Dockerfile or a script that is copied into an image, run `docker compose -f ~/c12-lab06/compose.yaml up -d --build`. A change to `compose.yaml` alone (such as `mem_limit`) needs `up -d` to recreate the container. Check health with `docker compose ps`; a service must say `healthy`, not only `running`.
</details>

<details>
<summary>Hint 6: the incident note</summary>

For each service write four lines: what you saw first (status and exit code), which command proved the cause and what it printed, the fix, and one prevention that is a concrete action (for example a `.gitattributes` rule, a build step that checks the architecture, a memory measurement). Phrase the cause as something you verified.
</details>

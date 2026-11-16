# C12-L01 Install a container engine and run your first services: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the install</summary>

Follow lesson section 5.3 in order: remove conflicting packages, add Docker's signing key to `/etc/apt/keyrings`, add the repository line, run `apt-get update`, then install the five packages. If `apt-get update` complains about a missing signature, the key file is missing or unreadable (`chmod a+r`). If `docker-ce` cannot be found, check that the repository line contains `noble` and your architecture.
</details>

<details>
<summary>Hint 2: getting the container PID</summary>

`docker inspect` can print any field of the container's JSON. The field you need is `.State.Pid`. Use `--format '{{.State.Pid}}'` (single quotes so the shell leaves the braces alone). That number is a PID on the host, not inside the container.
</details>

<details>
<summary>Hint 3: the parent process</summary>

`ps -o ppid= -p <PID>` prints the parent's PID (the trailing `=` removes the header). Feed that to `ps -o comm= -p <parentPID>`. The name is cut to 15 characters, so expect `containerd-shim`.
</details>

<details>
<summary>Hint 4: the evidence file</summary>

Every line is `key=value` with no quotes and no spaces around `=`. The versions are the whole output line of each command; for `docker compose version` and `docker buildx version` that is one line. If a value spans several lines, keep only the first.
</details>

<details>
<summary>Hint 5: the group answer</summary>

Think about what the daemon is allowed to do (it runs as root) and what a container can mount (`-v /:/host`). Then say who is really in control of a host if they can do that. Two or three sentences on one line are enough.
</details>

<details>
<summary>Hint 6: the recommendation</summary>

Structure it as three short paragraphs: where containers fit (name `orders-api` or `inventory-api` and why), where a VM fits (name a case such as untrusted code or a Windows-only tool), and one risk with a mitigation. Count the words with `wc -w`.
</details>

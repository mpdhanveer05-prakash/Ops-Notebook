# C12-L06 Break the machine: five containers that will not stay up: reference solution and marking notes

`labs/LAB06_Break_The_Machine_Five_Containers_That_Will_Not_Stay_Up/solution.sh` applies these fixes automatically. The diagnosis column shows what the learner should have seen; exact message wording depends on the Docker and runtime versions and was not captured from a run on the authoring machine (Docker was not installed there), so mark the reasoning and the evidence rather than a verbatim message.

| Service | First symptom | Evidence | Cause | Fix | Prevention |
|---|---|---|---|---|---|
| `missing-bin` | Exited at once; exit code in the 126 to 127 range (127 expected) | `docker logs` or `State.Error` says the executable file was not found | `CMD` names `/usr/local/bin/ping.sh`; the script was copied to `/app/ping.sh` | `CMD ["/app/ping.sh"]`, rebuild | Run the image once in CI (smoke test); build from a Dockerfile that uses one variable for the path |
| `crlf` | Exited at once; "no such file or directory" for `/entrypoint.sh` | `head -1 entrypoint.sh \| od -c` shows `\r`; `file` reports CRLF | Windows line endings: the shebang interpreter is `/bin/sh` plus a carriage return | Strip the carriage returns (`dos2unix`, `sed -i 's/\r$//'`), rebuild | `.gitattributes` with `*.sh text eol=lf`; editor config |
| `oom` | Exited 137, empty log | `OOMKilled=true`; `memory.events` `oom_kill` above 0; kernel log line; `oom` event | `mem_limit: 32m` but the program touches about 80 MiB | Raise `mem_limit` (the reference uses `256m`, a measured need plus headroom); recreate | Measure the working set, set limits from the measurement, alert on OOM events |
| `wrong-arch` | Exited at once with "exec format error" | `file svc/wrong-arch/server` or `od -c` shows an ELF header for the other architecture; `docker image inspect` architecture vs `uname -m` | A binary for the wrong CPU was copied in | Build the service from source (here `server.sh`) inside the image, rebuild | Build in the Dockerfile; check `file` output or image architecture in CI |
| `conf-mount` | Exited 1; "config missing or invalid" | `ls -ld conf/app.conf` shows a directory; `grep` reports "Is a directory" | The bind-mount source was missing, so a directory stands where a file is expected | `rmdir conf/app.conf`, create the file with `mode=production`, recreate the container | Use `--mount` or Compose long syntax with `create_host_path: false` so a missing source is an error; commit a template config |

**Order of work.** A good run starts with one `docker compose ps -a`, groups the services by exit code, reads logs next, and uses `inspect` and the kernel log only where logs are empty. Marks should not be given for restarting everything or for reading the Dockerfiles before collecting evidence.

**Debugging a shell-less image (requirement 4).** Model answer: "If the image had no shell I would join its namespaces from a tools container: `docker run --rm -it --pid container:NAME --network container:NAME nicolaka/netshoot`, or from the host: `PID=$(docker inspect -f '{{.State.Pid}}' NAME); sudo nsenter -t $PID -n ss -tlnp`." Accept either, plus `docker debug` if the learner states it depends on the Docker edition.

## Model `incident.md` entry (the `oom` service)

- **Symptom:** the `oom` service exited with code 137 a few seconds after start; `docker compose logs oom` was empty.
- **Evidence:** `docker inspect -f '{{.State.OOMKilled}}' ...` printed `true`; the kernel log had a "Memory cgroup out of memory" line naming `python`.
- **Cause:** the container's limit was 32 MiB while the program touches about 80 MiB, so the kernel killed it.
- **Fix:** `mem_limit` raised to 256m in `compose.yaml` and the service recreated; it reached `healthy`.
- **Prevention:** measure the service's working set under load, set the limit from that number plus headroom, and alert on `oom` events and restarts.

## Marking checklist

- All five services running and healthy; `check.sh` all PASS (2 marks).
- Each of the five entries has symptom, evidence, cause, fix, prevention, and the evidence is a command and a result, not an opinion (5 marks).
- At least one fault proved with `inspect` and one with `events` or the kernel log (1 mark).
- Shell-less debugging described correctly (1 mark).
- Readable by a colleague, blameless in tone (1 mark).

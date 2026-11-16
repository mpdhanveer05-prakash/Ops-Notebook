# C12-LAB18: Harden and scan the Brewbase images

## Objective

Take a working but unsafe container and harden it at build time and run time, then **prove** each control with `docker inspect`, behaviour tests and a Trivy scan: numeric non-root user, no secret in the image, dropped capabilities, `no-new-privileges`, read-only root filesystem with a tmpfs, and memory, CPU and PID limits, with the full order flow still working.

## Environment and cost

- Tier: local-containers. Cost: free. Public image `node:22-slim` only; no accounts.
- Linux with Docker Engine 26 or newer and Compose v2 (`docker compose`), `curl`, Python 3 with PyYAML (`sudo apt-get install python3-yaml`). Trivy is recommended (without it the scan check prints `SKIP`). Design target: Ubuntu 24.04. Time: 90 to 120 minutes.
- The stand-in `orders-api` is dependency-free, so this lab does not need the lab 07 or lab 08 images.

## Status

The **static checker** (`files/static_check.py`) was run on a machine without Docker: it fails 10 checks on the baseline files and passes all 15 on the reference solution. The build, runtime and Trivy checks have **not been run against a container engine**.

## Prerequisites

C12-L17 and the L18 lesson text.

## What you will build

A folder `~/c12-lab18` containing `Dockerfile`, `compose.yaml`, the stand-in `server.js`, a random local file `secrets/db_password.txt`, and your evidence in `scans/` and `EVIDENCE.md`. The service answers `GET /healthz` (status, the process UID and whether the secret file was found), `POST /orders` (appends to `/tmp/orders.log`) and `GET /orders`.

## Steps

1. Create the baseline.

   ```bash
   bash setup.sh
   bash check.sh --static
   ```

   Expected: a list of `FAIL` lines (user, secret, `cap_drop`, `read_only`, `tmpfs`, `no-new-privileges`, three limits, secret file) and `10 check(s) failed`.

2. Build and scan the baseline; save the output as evidence.

   ```bash
   cd ~/c12-lab18
   docker compose build
   trivy image --severity HIGH,CRITICAL --ignore-unfixed c12lab18/orders-api:local | tee scans/before.txt
   docker history --no-trunc c12lab18/orders-api:local | grep -i password
   ```

   Expected: the `docker history` line shows the `ENV DB_PASSWORD=...` instruction. (Without Trivy, write `trivy not installed` in `scans/before.txt` and keep the `docker history` output.)

3. Harden the `Dockerfile`: a numeric non-root `USER`, files owned by that UID, and **no** `ENV` or `ARG` with a secret. Rebuild with `docker compose build --pull`.

4. Harden `compose.yaml`, one control at a time, running `docker compose up -d --build --wait` and a request after each: `user`, `read_only` plus `tmpfs: [/tmp]`, `cap_drop: [ALL]`, `security_opt: [no-new-privileges:true]`, `mem_limit`, `cpus`, `pids_limit`, and the secret as a file: a top-level `secrets:` entry with `file: ./secrets/db_password.txt` and `secrets: [db_password]` on the service. Read the first error each time; do not apply all controls at once.

5. Prove it.

   ```bash
   docker compose up -d --build --wait
   curl -s http://127.0.0.1:18082/healthz
   curl -s -X POST -d 'flat white x2' http://127.0.0.1:18082/orders
   curl -s http://127.0.0.1:18082/orders
   docker inspect -f 'user={{.Config.User}} ro={{.HostConfig.ReadonlyRootfs}} cap_drop={{.HostConfig.CapDrop}} sec={{.HostConfig.SecurityOpt}} mem={{.HostConfig.Memory}} pids={{.HostConfig.PidsLimit}}' $(docker compose ps -q orders-api)
   trivy image --severity HIGH,CRITICAL --ignore-unfixed c12lab18/orders-api:local | tee scans/after.txt
   ```

   Expected: `/healthz` returns `{"status":"ok","uid":10001,"secret_loaded":true}`; the POST returns `{"stored":true}`; the GET returns the order; the inspect line shows `user=10001:10001 ro=true cap_drop=[ALL] sec=[no-new-privileges:true]` with non-zero `mem` and `pids`.

6. Write `EVIDENCE.md` (at most 250 words): paste the inspect output and say which control stops which step of the attack path in lesson section 5.1.

7. Check.

   ```bash
   cd - && bash check.sh
   ```

   Expected: all `PASS` lines (and `SKIP` for the scan if Trivy is absent), then `ALL CHECKS PASSED`.

## Validation

Static: numeric non-root `USER`; no secret-looking `ENV`/`ARG`; no obsolete `version:` key; `cap_drop` has `ALL`; `read_only: true`; tmpfs at `/tmp`; `no-new-privileges`; memory, CPU and PID limits; no `docker.sock`; not privileged; secret delivered as a file; no secret in `environment`. Runtime: the stack becomes healthy; `docker inspect` shows non-root, read-only, all capabilities dropped, the security option and positive limits; the image history has no `DB_PASSWORD`; `/healthz` is ok with `secret_loaded: true`; an order can be stored and read; writing to the image filesystem fails; Trivy finds no fixable critical vulnerability (if installed); evidence files exist.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Container restarts with `EROFS` | The app writes outside `/tmp` | The stand-in writes only `/tmp`; check you did not change the app |
| `EACCES` reading `/run/secrets/db_password` | The host file is not world-readable | `chmod 644 secrets/db_password.txt` (lab file only) |
| `healthz` shows `"uid":0` | `user:` or `USER` not applied, or the old image is running | `docker compose up -d --build --force-recreate` |
| `docker compose` complains about `version` | Old-style file | Remove the top-level `version:` key |
| Port 18082 already in use | Another process | Stop it, or change the published port in `compose.yaml` **and** `PORT` in `check.sh` |
| `static_check.py` cannot import yaml | PyYAML missing | `sudo apt-get install python3-yaml` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Add `--security-opt seccomp=<profile>` with a custom profile that allows only the system calls the service needs (use `strace -c` to list them).
- Run the image with `--userns-remap` or on a rootless engine and compare `ps` output from the host.
- Add a `.trivyignore` with one justified, expiring entry and show the gate still fails for an unlisted finding.
- Run `trivy config .` on the Dockerfile and Compose file and read the misconfiguration findings.

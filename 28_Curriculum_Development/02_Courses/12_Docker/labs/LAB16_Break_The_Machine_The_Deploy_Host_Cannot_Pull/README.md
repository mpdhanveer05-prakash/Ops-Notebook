# C12-LAB16: Break the machine: the deploy host cannot pull

## Objective

Diagnose and fix a deploy host that cannot pull an image, using the error messages alone, and finish by pulling **by digest through a pull-through cache** without any insecure setting. You will meet the four classic failures: missing login, a typo in the repository, an untrusted private CA, and a tag whose index has no entry for your CPU architecture.

## Environment and cost

- Tier: local-containers. Cost: free. No account is needed; the registry password is random and local.
- Linux with Docker Engine 26 or newer (or Podman 5 with `ENGINE=podman`), `openssl`, `curl`, `python3`. Tested design target: Ubuntu 24.04. Internet access is needed once to pull public images (`registry:2`, `httpd:2.4`, `quay.io/skopeo/stable`, `busybox:1.36`).
- Your user must be able to run `docker` (member of the `docker` group, which is root-equivalent: use a disposable VM).
- Time: about 75 to 90 minutes.

## Status

The scripts were syntax-checked (`bash -n`) and the helper `files/make_index.py` was unit-tested. They have **not been run against a container engine**. Expected outputs below are the documented behaviour of the tools; wording can differ slightly between versions. Please report differences.

## Prerequisites

C12-L09 (multi-platform images), C12-L11 (container networks) and the L16 lesson text.

## What you will build

```text
 deploy host (skopeo container)  --TLS-->  cache:5000 (registry:2, proxy mode)  --TLS + login-->  registry:5000 (registry:2, htpasswd)
        all three on the Docker network c12lab16; host ports 127.0.0.1:5443 (registry) and 5444 (cache)
```

The "deploy host" is a script, `deploy.sh`, that runs `skopeo` in a container on the lab network and stores the pulled image under `~/c12-lab16/pulled/`. It is a container rather than your Docker daemon on purpose: Docker treats registries on the loopback range as insecure by default, which would hide the certificate error. A container on a network sees the registry by a real name, `registry`, and has to trust it properly.

## Steps

1. Create the broken environment.

   ```bash
   bash setup.sh
   ```

   Expected last lines: `setup: done. Working folder: /home/<you>/c12-lab16` and `setup: the deploy host is broken`.

2. Run the deploy host and read the error.

   ```bash
   bash ~/c12-lab16/deploy.sh
   ```

   Expected: a `deploy: pulling docker://registry:5000/brewbase/order-api:1.4.1` line, then a fatal error. Work out which step of the flow in lesson section 5.1 failed. Do **not** guess; the message names the step.

3. Fix the faults one at a time. After each fix run `deploy.sh` again; the next fault appears. Edit `~/c12-lab16/deploy.env`. Useful facts: the CA certificate is `~/c12-lab16/pki/ca.crt` (the private key `ca.key` beside it must **never** be given to the deploy host); the credentials are in `~/c12-lab16/lab-credentials` (`user:password`); a credential can be saved with `skopeo login --authfile` (see hints); the repository list is available from `https://localhost:5443/v2/_catalog` with `curl --cacert` and `-u`.

4. When the pull works from the origin, switch the route to `cache:5000`, and pull **by digest**. The digest recorded when the image was pushed is in `~/c12-lab16/expected.digest`.

5. Write `~/c12-lab16/runbook.md` (the assignment's requirements 4 and 5).

6. Check your work.

   ```bash
   bash check.sh
   ```

   Expected when all is fixed: `PASS` lines for every check and `ALL CHECKS PASSED`.

## Validation

`check.sh` runs `deploy.sh` and verifies: it exits 0; the pulled manifest's SHA-256 equals the pushed digest; `DEPLOY_REF` is that digest; the route is `cache:5000`; a CA file (and no CA key) is installed for the deploy host; no `insecure` or `tls-verify` switch appears; the cache stores `brewbase/orders-api` on its own disk; and the runbook has at least 120 words. Directly after `setup.sh` the check **fails** (the fault is real).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.sh` stops at "registry did not become ready" | Port 5443 in use, or the registry exited | `docker logs c12lab16-registry`; free the port or edit the published port in `setup.sh` |
| `skopeo` error mentions `--cert-dir` or `--authfile` is unknown | An old skopeo image | Pull a current `quay.io/skopeo/stable` image |
| Everything fails with `lookup registry: no such host` | The deploy host is not on the lab network | Do not change the `--network c12lab16` option in `deploy.sh` |
| `check.sh` reports `cache stores brewbase/orders-api` failed | You still pull from `registry:5000`, or the cache could not reach the origin | Set `DEPLOY_REGISTRY=cache:5000`; read `docker logs c12lab16-cache` |
| `permission denied` removing the lab folder | Files created by a container as root | `sudo rm -rf ~/c12-lab16` (the scripts run containers as your user to avoid this) |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Removes the two containers, the network and the folder. Pulled public images stay in your local image store; remove them with `docker image prune -a` only if you do not need them.

## Stretch goals

- Push the same image to GitHub Container Registry with a personal access token and compare the login and the error messages.
- Add `registry-mirrors` to a test daemon and verify that a Docker Hub pull appears in the cache.
- Make the origin reject overwriting `1.4.0` by switching to a registry with tag immutability (for example Harbor) and try to overwrite the tag.

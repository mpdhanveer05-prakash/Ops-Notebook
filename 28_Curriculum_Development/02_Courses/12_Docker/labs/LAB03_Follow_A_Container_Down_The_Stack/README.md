# C12-LAB03 Follow a container down the stack

> Lesson: [C12-L03 Docker architecture, containerd, runc and the OCI standards](../../lessons/L03_Docker_Architecture_Containerd_Runc_And_The_OCI_Standards.md) · Tier: `local-vm` · Cost: free · About 60 to 75 minutes · Status: draft

## Objective

Find one container at every layer of the Docker stack (API, containerd, shim, runc, OCI bundle) and show that the IDs and PIDs match; read an image as an OCI layout and verify that every blob's name is the SHA-256 of its content.

## Environment and cost

**Part A** needs only Python 3.8 or newer and Bash (Linux, macOS, WSL2 or Git Bash). **Part B** needs the Ubuntu 24.04 VM from C12-L01 with Docker Engine, `sudo`, and internet access to Docker Hub (it pulls `nginx` and `alpine`; mind the pull limits, C12-L05). Free.

**Honest status:** Part A (`make_oci_layout.py`, `oci_inspect.py`, the Part A checks and a tamper test) was run and verified by the author. Part B (Docker, `ctr`, `runc`, `docker save`) was only syntax-checked: the author had no Docker host. If a command or path differs on your machine, treat that as a finding and tell the maintainers.

## Prerequisites

C12-L03 read; C12-L01 (Docker installed) and C12-L02.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Docker Engine | current stable (record `docker version`) | includes containerd and runc, plus `ctr` |
| Python 3 | 3.8+ | `oci_inspect.py`, `make_oci_layout.py` |
| curl, jq | any | optional; the scripts use Python for JSON |

## What you will build (sketch)

```text
trace.txt:  one container ID  ->  docker PID == ctr PID == runc PID == shim child PID
            one OCI layout    ->  index -> manifest -> config + layers, every digest re-hashed
```

## Steps

**Part A: read an OCI image layout (no Docker needed)**

1. `bash setup.sh` creates `~/c12-lab03/sample` (an OCI layout with two layers) and `trace.txt`.
2. `python3 files/oci_inspect.py ~/c12-lab03/sample`. Expected: an index, one manifest, one config and two layers, each `verified`, and `verified=4 failed=0 missing=0`.
3. Open the files yourself: `cat ~/c12-lab03/sample/index.json`, then the manifest under `blobs/sha256/` named by the digest in the index. Confirm `sha256sum` of a blob equals its file name.
4. Record in `trace.txt`: `a_index_sha256` (the SHA-256 of `index.json`, with a `sha256:` prefix; the tool prints it), `a_manifest_digest`, `a_config_digest`, `a_layer_count`.
5. Tamper test (optional): append a byte to one blob, run the tool again, observe `DIGEST OR SIZE MISMATCH`, then regenerate with `bash setup.sh`.

**Part B: follow a container (Docker host, sudo)**

6. Start the container: `docker run -d --name c12-lab03-web -p 8082:80 nginx`. Save `ID=$(docker inspect --format '{{.Id}}' c12-lab03-web)`.
7. Docker: `docker inspect --format '{{.State.Pid}}' c12-lab03-web`. API: `sudo curl -s --unix-socket /var/run/docker.sock http://localhost/containers/json` and find your ID.
8. containerd: `sudo ctr -n moby tasks list` (the PID for your ID).
9. runc: `sudo runc --root /run/docker/runtime-runc/moby state "$ID"` (pid and bundle).
10. Shim: `ps -ef | grep "[c]ontainerd-shim" | grep "$ID"`, then its child: `ps -o pid,ppid,comm --ppid <shim pid>`.
11. Bundle: `sudo cat <bundle>/config.json` and count the entries in `linux.namespaces`.
12. Export: `docker pull alpine && docker save alpine -o alpine.tar`, extract it, run `oci_inspect.py` on the extracted directory and note the manifest media type. Decide whether your Docker uses the classic or the containerd image store (`docker info`).
13. Fill in the `b_*` lines of `trace.txt`: `b_container_id` (full 64 hex), `b_docker_pid`, `b_ctr_pid`, `b_runc_pid`, `b_shim_child_pid`, `b_bundle`, `b_namespace_count`, `b_save_manifest_mediatype`, `b_image_store` (`classic` or `containerd`).
14. Write `~/c12-lab03/note.md` (120 to 200 words) as in the lesson assignment.
15. `bash check.sh`, then `bash cleanup.sh` and `bash check.sh --cleaned`.

`bash solution.sh` fills `trace.txt` and `note.md` automatically (Part B only if Docker, `ctr` and `runc` work); use it after your own attempt.

## Validation

`check.sh` re-runs `oci_inspect.py --kv` on the sample and compares your Part A values; checks `note.md` has 120 to 220 words; and for Part B checks the 64-hex container ID, that the four PIDs are equal, the bundle path shape, at least five namespaces, valid image-store and media-type values, and (if the container is still running) that the ID and PID match the live system. If Docker is unavailable and Part B is empty it prints `SKIP`; set `REQUIRE_DOCKER=1` to turn that into a failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ctr containers list` is empty | wrong containerd namespace | `-n moby` |
| `runc list` is empty | runc's default state dir is not Docker's | `--root /run/docker/runtime-runc/moby` |
| PIDs differ | different containers or a restart in between | take all values in one go, compare by full ID |
| `index.json not found` for the saved image | old Docker writes only `manifest.json` | note `none` for the media type, or update Docker |
| `blob not present` lines | containerd image store exports only local platforms | expected; the tool does not count them as failures |
| `a_index_sha256` mismatch | you hashed a different file or forgot the `sha256:` prefix | use the value the tool prints for `index.json` |

## Cleanup

`bash cleanup.sh` removes only containers named `c12-lab03-*` and `~/c12-lab03` (including the exported tar). Images stay; remove them with `docker image rm nginx alpine` if you wish.

## Stretch goals

- Compare the namespace list in `config.json` with `ls -l /proc/<pid>/ns` and match each link to a type.
- Use `nsenter --target <pid> --net ip -br addr` to see the container's interfaces from the host.
- Add a third layer to the sample generator and predict the new `layer_count` and manifest digest before running.
- Use `curl` against `registry-1.docker.io` as in lesson 7.8 to fetch the manifest list of `alpine` and count its platforms.

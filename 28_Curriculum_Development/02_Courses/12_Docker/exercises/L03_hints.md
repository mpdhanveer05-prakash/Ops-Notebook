# C12-L03 Follow a container down the stack: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the Part A values</summary>

Run `python3 files/oci_inspect.py ~/c12-lab03/sample --kv`. The keys `index_sha256`, `manifest_digest`, `config_digest` and `layer_count` map to the `a_*` lines of `trace.txt`. Keep the `sha256:` prefix on the digests. `index_sha256` is the hash of the `index.json` file itself (the index is the entry point and has no digest in the layout).
</details>

<details>
<summary>Hint 2: understanding the walk</summary>

`index.json` lists descriptors (media type, digest, size). The digest tells you the file name under `blobs/sha256/`. The manifest it points to names a config blob and the layer blobs. The tool checks the SHA-256 and the size of each. Try `sha256sum` on a blob by hand and compare it with its name.
</details>

<details>
<summary>Hint 3: Part B, where is my container?</summary>

Always search by the full 64-hex ID, not the name. `ctr` needs `-n moby`, `runc` needs `--root /run/docker/runtime-runc/moby`, and both need `sudo`. The `pid` is a field in `runc ... state`; in `ctr tasks list` it is the second column.
</details>

<details>
<summary>Hint 4: the shim's child</summary>

Find the shim with `pgrep -f "containerd-shim.*$ID"`. List its children with `ps -o pid,comm --ppid <shim pid>`. The one child is the container's main process (NGINX's master), whose PID should equal the other three.
</details>

<details>
<summary>Hint 5: counting namespaces</summary>

Read `config.json` in the bundle directory with `sudo`. The list is under `linux.namespaces`; each entry has a `type`. With `jq`: `sudo jq '.linux.namespaces | length' config.json`. Note that the OCI names are `mount` and `network`.
</details>

<details>
<summary>Hint 6: the image store and media type</summary>

`docker info` prints `Storage Driver:`. `overlay2` means the classic store; `overlayfs` together with `driver-type: io.containerd.snapshotter.v1` means the containerd store. For the media type, run `oci_inspect.py <extracted dir> --kv` and read `manifest_mediatype`; if there is no `index.json` at all, the answer is `none` (very old Docker).
</details>

<details>
<summary>Hint 7: the note</summary>

Three moves: (1) yes, the images run, because they are OCI images; (2) what the OCI specs guarantee (layers and manifests by digest, a runtime bundle, a registry API) so that any engine can use them; (3) the pipeline that mounts `/var/run/docker.sock` has no daemon to talk to on containerd nodes, so name an alternative. Keep it between 120 and 200 words.
</details>

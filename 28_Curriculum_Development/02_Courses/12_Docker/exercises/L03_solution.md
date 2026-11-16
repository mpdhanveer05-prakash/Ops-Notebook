# C12-L03 Follow a container down the stack: reference solution and marking notes

`labs/LAB03_Follow_A_Container_Down_The_Stack/solution.sh` fills `trace.txt` and `note.md`. Part A values are computed by `oci_inspect.py --kv` from the generated sample, so the digests differ per run only if the generator output differs; the checker always recomputes them from your sample directory.

## Expected shape of `trace.txt`

| Key | Expected |
|---|---|
| `a_index_sha256` | `sha256:` plus 64 hex, the hash of `index.json` |
| `a_manifest_digest` | the digest listed in `index.json` |
| `a_config_digest` | the config digest listed in the manifest |
| `a_layer_count` | `2` for the generated sample |
| `b_container_id` | the full 64-hex ID of `c12-lab03-web` |
| `b_docker_pid`, `b_ctr_pid`, `b_runc_pid`, `b_shim_child_pid` | one and the same host PID |
| `b_bundle` | `/run/containerd/io.containerd.runtime.v2.task/moby/<id>` (path may differ by release) |
| `b_namespace_count` | 5 or 6 (`mount`, `network`, `pid`, `ipc`, `uts`, and `cgroup` on many cgroup v2 hosts) |
| `b_save_manifest_mediatype` | an OCI or Docker manifest media type for the saved image, for example `application/vnd.oci.image.manifest.v1+json` |
| `b_image_store` | `classic` (overlay2) or `containerd` (overlayfs with a snapshotter driver-type line) |

## Marking the note (120 to 200 words)

| Point | A good answer says |
|---|---|
| Compatibility | The images run on containerd and CRI-O unchanged because they are OCI images |
| Guarantee | Image spec (layers, config, manifest, index by digest), runtime spec (bundle with config.json), distribution spec (registry API): any compliant tool can use any compliant image |
| What changed | The node runs containerd or CRI-O instead of Docker (dockershim removed in Kubernetes 1.24); no Docker daemon on nodes |
| Socket pipelines | Jobs mounting `/var/run/docker.sock` need an alternative such as building in CI or a rootless BuildKit service; mounting the socket is root-equivalent anyway |
| Tone | Precise; does not claim "Docker is dead" or that the images need rebuilding |

## Common deductions

- Equating "Docker removed from Kubernetes" with "Docker images no longer work".
- Reporting PIDs from different moments or different containers.
- Using the container name instead of the full ID as the key across layers.
- Editing blobs in the sample layout and not regenerating it.
- Claiming Part B was verified when Docker was not available (the checker prints SKIP; say so).

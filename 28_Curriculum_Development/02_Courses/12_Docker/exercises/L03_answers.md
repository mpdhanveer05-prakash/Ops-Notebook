# C12-L03 Docker architecture, containerd, runc and the OCI standards: knowledge check answers

1. **c) runc.** runc reads the OCI bundle, creates the namespaces and cgroup, sets up the root and starts the process, then exits. dockerd and containerd stay running; the shim stays as the container's parent.

2. **b.** The distribution specification defines the registry HTTP API (manifests, blobs, uploads, tag lists). (a) and (c) belong to the runtime specification and (d) is Kubernetes.

3. Order and jobs: **docker CLI** (turns the command into an API request); **dockerd** (images, network, volumes, container configuration, the Engine API); **containerd** (pulls and stores images, prepares the overlay snapshot, creates and supervises the container); **containerd-shim-runc-v2** (parent of the container process, holds stdio, reports the exit code, survives daemon restarts); **runc** (creates namespaces and cgroups, sets up the root, drops capabilities, executes the entrypoint, then exits); finally the **application process**. Credit mentioning that an image pull via the distribution API happens first if the image is missing.

4. Image spec: defines layers, config, manifest, index and the on-disk layout, all addressed by SHA-256 digests. Runtime spec: defines a bundle (root filesystem plus `config.json`) that a runtime turns into a running container. Distribution spec: defines the registry HTTP API used to push and pull manifests and blobs. Because any engine implements the same three, a Docker-built image can be stored in any registry and run by any compliant runtime (containerd with runc, CRI-O, Podman); nothing in the image is specific to Docker.

5. Kubernetes nodes use a CRI runtime (containerd or CRI-O), and Docker Engine is not installed there (dockershim was removed in 1.24), so there is no Docker daemon to list the pods' containers. Use `crictl ps` (a CRI client), or `ctr -n k8s.io containers list` and `ctr -n k8s.io tasks list` for containerd. `kubectl` shows the pods from the cluster side.

6. They survive if **live restore** is enabled in the Docker daemon configuration. It works because the containers' parent is the containerd shim (and containerd manages them), not dockerd; the shim keeps the process, stdio and exit status while the daemon is down, and dockerd reconnects when it returns. Without live restore, stopping dockerd also stops its containers.

7. (a) `docker inspect --format '{{.State.Pid}}' web`. (b) `sudo ctr -n moby tasks list` and read the PID next to the container's full ID (get the ID with `docker inspect --format '{{.Id}}' web`). (c) `sudo runc --root /run/docker/runtime-runc/moby state <id>` and read `pid` (or `list`). All three numbers should be the same host PID.

8. Changing one byte changes the SHA-256, so the blob's digest is different. The manifest lists the layer by its old digest, so the content no longer matches and verification fails; to use the changed layer a *new manifest* must list the new digest, which changes the manifest's own digest. A tag is a mutable pointer, so it would have to be moved to the new manifest, whereas a reference by the old digest would keep pointing at the old, unchanged content. This is content addressing.

9. Example: "No. Docker builds standard OCI images and containerd and CRI-O run OCI images unchanged, so Dockerfiles and existing images keep working. What Kubernetes removed was the dockershim adapter, which affects the nodes, not the images." One genuine change: anything that depends on the node's Docker daemon, for example pipeline jobs that mount `/var/run/docker.sock` to build images, or tools that run `docker` commands on nodes, which need an alternative (builds in CI or a rootless BuildKit service; `crictl` on nodes).

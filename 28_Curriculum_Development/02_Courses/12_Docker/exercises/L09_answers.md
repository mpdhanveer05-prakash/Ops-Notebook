# C12-L09 BuildKit and Buildx: multi-platform builds, bake and build checks: knowledge check answers

1. **b) `docker-container`.** It runs BuildKit in its own container and supports multi-platform builds, all cache backends and more output types. The default `docker` driver is more limited. `host` and `bridge` are container network modes, not builder drivers.

2. **b.** `TARGETARCH` is the architecture the image is built **for** (`arm64`); `BUILDARCH` is the architecture of the machine running the build (`amd64`). So the image is for `arm64` and the build runs on `amd64`.

3. Under QEMU, the SDK stage runs as a foreign-architecture container, so the compiler and every tool in it are emulated instruction by instruction, which is slow. With cross-compilation, the SDK stage is pinned to the builder's own platform (`--platform=$BUILDPLATFORM`) and runs natively; it only **produces** output for the target architecture. The final stage only copies files and executes nothing foreign. Credit also noting that this works because .NET's compiler can target other architectures; it is not available for every language.

4. An image index (manifest list) is a manifest that maps platforms (`linux/amd64`, `linux/arm64`, ...) to the digests of per-platform images. When `docker pull orders-api:1.0` is run, the client downloads the index, selects the entry that matches the machine's OS and architecture, and pulls only that image. One tag therefore serves several architectures.

5. With the classic image store, a local Docker image store can hold only one platform per tag, so `--load` with two platforms fails (and the default `docker` driver also cannot build several platforms). Ways forward: (a) push to a registry with `--push` (a local `registry:2` is enough) and pull the platform you need; (b) build one platform at a time with `--load`; (c) export an OCI archive with `--output type=oci,dest=...`. On installations that use the containerd image store a multi-platform result can be stored locally, so check `docker info`.

6. Line 1 creates a builder named `lab` that uses the `docker-container` driver (BuildKit in a container), puts its container on the host's network so it can reach `localhost` services such as a local registry, and selects it as the current builder. Line 2 prints the fully resolved bake configuration (targets, tags, platforms, arguments) without building anything. Line 3 reads the image index for the tag in the registry and lists the platform manifests it contains.

7. `docker buildx bake --set orders-api.platform=linux/amd64 orders-api` (the target name after the options selects only that target; `--set target.attr=value` overrides an attribute for one run).

8. `FromAsCasing`: the keyword `FROM` is upper case and `as` is not; fix with `AS build`. `JSONArgsRecommended`: `CMD ./server` is shell form, so a shell is PID 1; fix with `CMD ["./server"]`. Exact wording and ordering vary with the Buildx version.

9. Export: `--cache-to type=registry,ref=localhost:5001/orders-api:buildcache,mode=max`. Import: `--cache-from type=registry,ref=localhost:5001/orders-api:buildcache`. `mode=max` includes the layers of all stages.

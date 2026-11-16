# C12-L09 One bake file, two services, two architectures: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: set up the environment first</summary>

You need three things before any bake run: a registry (`docker run -d --name c12-lab09-registry -p 127.0.0.1:5001:5000 registry:2`), QEMU emulators for the foreign architecture (`docker run --privileged --rm tonistiigi/binfmt --install arm64,amd64`), and a `docker-container` builder created with `--driver-opt network=host` and selected with `--use`.
</details>

<details>
<summary>Hint 2: the shape of the bake file</summary>

You need two `variable` blocks (registry and tag), one `group "default"`, a template target named `_common` that holds `platforms`, and two real targets that `inherits = ["_common"]` and set `context`, `dockerfile` and `tags`. Tags use interpolation: `"${REGISTRY}/orders-api:${TAG}"`. Check with `docker buildx bake --print` before building.
</details>

<details>
<summary>Hint 3: the build contexts</summary>

The contexts are `./orders-api` and `./inventory-api` relative to the bake file; each already contains its Dockerfile. The inventory folder also has `Dockerfile.emulated`, the non-cross-compiling version.
</details>

<details>
<summary>Hint 4: comparing emulated and cross-compiled</summary>

Pick the foreign architecture for your machine (`arm64` on an `amd64` host, `amd64` on an `arm64` host). Time `docker buildx build --platform linux/ARCH --no-cache -f Dockerfile.emulated inventory-api` and the same with `-f Dockerfile`. Keep both runs on the same builder and the same machine. Put the two numbers in `results.csv` and write one sentence about which stage was emulated.
</details>

<details>
<summary>Hint 5: build checks</summary>

Run `docker build --check ~/c12-lab09/lint` and fix one warning at a time. There are six seeded problems: casing of `AS`, the `MAINTAINER` instruction, the `ENV key value` form, a relative `WORKDIR`, an undefined variable, and a shell-form `CMD`. For the undefined variable, read the spelling of the names carefully.
</details>

<details>
<summary>Hint 6: both platforms are not showing up</summary>

Run `docker buildx ls` and check the builder's `PLATFORMS` column. If `linux/arm64` is missing, the emulator is not registered. If the push fails, check that the registry container runs and that the builder was created with `network=host`. Then run `docker buildx imagetools inspect localhost:5001/orders-api:lab`.
</details>

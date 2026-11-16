# C12-LAB09 One bake file, two services, two architectures

> Lesson: C12-L09 BuildKit and Buildx: multi-platform builds, bake and build checks · Tier: `local-containers` · Cost: free · About 75 to 100 minutes · Status: draft

## Objective

Write a bake file that builds the Brewbase `orders-api` and `inventory-api` stand-ins for `linux/amd64` and `linux/arm64` into a local registry, compare an emulated and a cross-compiled build of the .NET image on your own machine, and fix every warning that `docker build --check` reports for a Dockerfile with six seeded problems.

## Environment and cost

Ubuntu 24.04 with Docker Engine and the Buildx plugin, and network access to Docker Hub and `mcr.microsoft.com`. Public images only: `registry:2`, `tonistiigi/binfmt`, `node:26-alpine`, `mcr.microsoft.com/dotnet/sdk:10.0` and `aspnet:10.0-noble-chiseled`. No accounts, no cost. The binfmt command runs a **privileged** container: run it only on a machine you control. Plan for several GB of disk and a build that is noticeably slower for the emulated architecture.

## Prerequisites

C12-L09 read; C12-L08 (multi-stage builds). This lab reuses the stand-in apps in the `files/` folders of LAB07 and LAB08, so those folders must sit next to this one in the repository.

## Tools and versions

Docker Engine, Buildx, Bash, `awk`. Record `docker version` and `docker buildx version`. **Status of this lab:** the scripts were syntax-checked and the static checks were run offline (Git Bash on Windows; checks fail before your files exist and pass against `solution.sh`). The bake file was **not** parsed by Buildx and no Docker command was run; the QEMU, registry, push and build-check steps are **unverified**.

## What you will build

```text
~/c12-lab09/
  orders-api/      server.js package.json package-lock.json Dockerfile .dockerignore   given
  inventory-api/   Program.cs InventoryApi.csproj Dockerfile (cross-compiling) Dockerfile.emulated   given
  lint/            Dockerfile (six problems) package.json server.js     YOU fix the Dockerfile
  docker-bake.hcl                                                       YOU write
  results.csv      emulated_arm64_seconds, cross_arm64_seconds           YOU measure
```

## Steps

1. **Prepare.** `bash setup.sh`

2. **Start a registry, register emulators and create a builder.**

   ```bash
   docker run -d --name c12-lab09-registry -p 127.0.0.1:5001:5000 registry:2
   docker run --privileged --rm tonistiigi/binfmt --install arm64,amd64
   docker buildx create --name c12-lab09-builder --driver docker-container --driver-opt network=host --use
   docker buildx inspect --bootstrap
   ```

   Expected (illustrative): a `Platforms:` line that includes `linux/amd64` and `linux/arm64`.

3. **Write `~/c12-lab09/docker-bake.hcl`** (lesson section 4.5): two variables, a `default` group, a `_common` template with the two platforms, and the two targets. Review it:

   ```bash
   cd ~/c12-lab09
   docker buildx bake --print
   ```

4. **Time the two .NET builds** for the architecture your host does *not* run (below for an `amd64` host):

   ```bash
   time docker buildx build --platform linux/arm64 --no-cache -f inventory-api/Dockerfile.emulated inventory-api
   time docker buildx build --platform linux/arm64 --no-cache -f inventory-api/Dockerfile inventory-api
   ```

   Write both numbers (seconds) in `results.csv`.

5. **Publish.**

   ```bash
   docker buildx bake --push
   docker buildx imagetools inspect localhost:5001/orders-api:lab
   docker buildx imagetools inspect localhost:5001/inventory-api:lab
   ```

   Both outputs must list `linux/amd64` and `linux/arm64`.

6. **Fix the lint Dockerfile** until `docker build --check lint` prints no warnings.

7. **Check your work.** `bash check.sh`

## Validation

`check.sh` runs static checks (targets, group, variable, platforms, `inherits`, no `latest`, the `BUILDPLATFORM` pattern, absence of the six seeded problems, numeric timings). With Docker it also runs `docker buildx bake --print`, `imagetools inspect` for both images and `docker build --check` for `lint/`. `SKIP` means a check was not run and nothing was verified.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `multiple platforms feature is currently not supported for docker driver` | The current builder uses the `docker` driver | `docker buildx use c12-lab09-builder` |
| Push fails: connection refused | Builder cannot see the host's 5001 | Recreate the builder with `--driver-opt network=host` |
| Only one platform listed | Emulator missing or `--platform` not applied | Re-run the binfmt command; check `docker buildx ls` |
| `exec format error` in a `RUN` | QEMU not registered for that architecture | Register it, or use the cross-compiling Dockerfile |
| `docker build --check` shows nothing | Old Buildx without the checks | Update Buildx |
| Build very slow | Emulated architecture | Compare with the cross-compiled build, which is the point of step 4 |

## Cleanup

```bash
bash cleanup.sh
```

Removes the registry container, the builder and `~/c12-lab09`. Registered emulators remain until reboot or until you uninstall them with the binfmt tool.

## Stretch goals

- Add `cache-to` and `cache-from` entries (type `registry`, `mode=max`) to the targets and measure a second run on a new builder.
- Add `--provenance=mode=max --sbom=true` to a push and find the `unknown/unknown` entry in `imagetools inspect`.
- Add a `test` target to the bake file that uses `--target test` on a Dockerfile of your own.

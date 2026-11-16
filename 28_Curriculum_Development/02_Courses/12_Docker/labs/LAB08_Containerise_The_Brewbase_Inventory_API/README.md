# C12-LAB08 Containerise the Brewbase inventory API with a multi-stage build

> Lesson: C12-L08 Layer caching and multi-stage builds for a .NET API · Tier: `local-containers` · Cost: free · About 75 to 105 minutes · Status: draft

## Objective

Build the Brewbase `inventory-api` (a small .NET minimal API standing in for the real service) first as a single-stage SDK image and then as a multi-stage image on a chiseled runtime base. Use a NuGet cache mount and a secret mount. Record image sizes and cold and warm build times for both, prove with `docker history` that the dummy token is absent, and show the multi-stage image is under 30 percent of the single-stage size.

## Environment and cost

Ubuntu 24.04 with Docker Engine and BuildKit, network access to `mcr.microsoft.com`. Public images `mcr.microsoft.com/dotnet/sdk:10.0` and `aspnet:10.0-noble-chiseled`. No accounts and no cost. The "feed token" is a dummy file and not a credential. Allow a few GB of disk for the SDK image and build cache. Confirm the tag names against the .NET container documentation if a pull fails.

## Prerequisites

C12-L08 read; C12-L07 (Dockerfile basics).

## Tools and versions

Docker Engine with BuildKit, Bash, `curl`, `awk`. Record `docker version`. **Status of this lab:** the scripts were syntax-checked and the static and `results.csv` checks were run offline (Git Bash on Windows) against the reference solution; the stand-in .NET project was built and published with the .NET 10 SDK there. The Dockerfiles, builds, size and history checks have **not** been run against a real Docker daemon, on Ubuntu 24.04 or in CI.

## What you will build

```text
~/c12-lab08/
  inventory-api/
    Program.cs  InventoryApi.csproj      given
    feed_token.txt                       given, dummy token, must NOT reach any layer
    Dockerfile.single  Dockerfile  .dockerignore    YOU write these
  results.csv                            YOU fill: single_size_bytes, multi_size_bytes, single_cold_seconds, single_warm_seconds, multi_cold_seconds, multi_warm_seconds
```

## Steps

1. **Prepare.**

   ```bash
   bash setup.sh
   ```

2. **Write `.dockerignore`** to exclude `bin`, `obj`, `.git` and `feed_token.txt`.

3. **Write `Dockerfile.single`** (SDK image, `COPY . .`, `dotnet publish`) and build it, timing a cold and a warm build:

   ```bash
   cd ~/c12-lab08/inventory-api
   docker builder prune -af
   time docker build --no-cache -t c12-lab08/inventory:single -f Dockerfile.single .
   time docker build -t c12-lab08/inventory:single -f Dockerfile.single .
   ```

4. **Write the multi-stage `Dockerfile`** (lesson section 5.1) and build it cold and warm with the secret:

   ```bash
   docker builder prune -af
   time docker build --no-cache -t c12-lab08/inventory:multi --secret id=feed_token,src=feed_token.txt .
   time docker build -t c12-lab08/inventory:multi --secret id=feed_token,src=feed_token.txt .
   ```

   Use `--progress=plain` once to see the `CACHED` markers on the warm build.

5. **Measure sizes.**

   ```bash
   docker image inspect -f '{{.Size}}' c12-lab08/inventory:single c12-lab08/inventory:multi
   ```

6. **Prove the secret is absent.**

   ```bash
   docker history --no-trunc c12-lab08/inventory:multi | grep -c "$(tr -d '\n' < feed_token.txt)"
   ```

   Expected: `0`.

7. **Run it.**

   ```bash
   docker run -d --name c12-lab08-inventory -p 127.0.0.1:5000:5000 c12-lab08/inventory:multi
   curl -s http://127.0.0.1:5000/healthz
   curl -s http://127.0.0.1:5000/stock
   ```

   Expected (illustrative): `{"status":"ok"}` and `{"espresso-beans":40,"oat-milk":12}`.

8. **Fill `~/c12-lab08/results.csv`** with your own numbers (seconds with one decimal, sizes in bytes), then add the five-sentence note from the assignment.

## Validation

```bash
bash check.sh
```

Static checks: both stages, `AS build`, `COPY --from=build`, a runtime final stage that is chiseled, non-root `USER`, cache mount, secret mount, no secret in `ARG`/`ENV`, order csproj then restore then source, `feed_token.txt` ignored. `results.csv` checks: six numeric values, multi-stage under 30 percent of single, warm not slower than cold. With Docker: both images build, the token is absent from the history, the measured sizes meet the 30 percent rule, `/healthz` answers and the final image has no shell. `SKIP` means not verified.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `manifest unknown` pulling an image | The tag does not exist on your date | Look up the current chiseled tag in the .NET container docs and update `FROM` |
| `unknown flag: --mount` | Builder without BuildKit | Use a current Docker Engine; start with `# syntax=docker/dockerfile:1` |
| `/healthz` unreachable | Port not published or service listens elsewhere | Check `ASPNETCORE_HTTP_PORTS=5000` and `-p 127.0.0.1:5000:5000`; `docker logs` |
| Size check fails | Final stage is the SDK image or copies too much | `docker history c12-lab08/inventory:multi` |
| Warm build slow | A step is not `CACHED` | `--progress=plain`; look for what changed above that step |
| `permission denied` for `docker` | Not in the docker group | Use `sudo` or add yourself, knowing the group is root-equivalent |

## Cleanup

```bash
bash cleanup.sh
```

Also run `docker builder prune -af` if you want to reclaim the build cache.

## Stretch goals

- Add a `test` stage that runs a placeholder test command and build it with `--target test`.
- Add a Compose service with a `healthcheck` that runs `["CMD", "dotnet", "InventoryApi.dll", "--healthcheck"]`.
- Use `dive` (open source) to look at the layers of the single-stage image and list the three largest.

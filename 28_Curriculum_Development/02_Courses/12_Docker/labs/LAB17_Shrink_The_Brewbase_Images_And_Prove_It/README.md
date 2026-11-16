# C12-LAB17: Shrink orders-api and inventory-api and prove it

## Objective

Reduce the size of the Brewbase `orders-api` image with three base-image strategies, **measure** each one (size, layers, vulnerabilities, cold pull time, start time) against a baseline, and write a recommendation that weighs size against debuggability and compatibility.

## Environment and cost

- Tier: local-containers. Cost: free, public images only, no accounts.
- Linux with Docker Engine 26 or newer (or Podman with `ENGINE=podman`), `curl`, `python3`. Optional: `trivy` (CVE counts), `dive` (layer view). Design target: Ubuntu 24.04. About 2 GB of free disk for the base images. Time: 90 to 120 minutes.
- The `.NET` `inventory-api` part is a **manual stretch** because the SDK image is large; it needs the lab 08 project.

## Status

Scripts are syntax-checked (`bash -n`). They have **not been run against a container engine**. The lab ships no measured numbers on purpose: every figure in your report must come from your own machine.

## Prerequisites

C12-L10 (layers and build cache), C12-L16 (compressed size and registries), the L17 lesson text.

## What you will build

A folder `~/c12-lab17` with a dependency-free Node stand-in (`app/server.js`, answering `/healthz` and `/orders`), one Dockerfile per variant in `dockerfiles/`, a `measure.sh` script and a `results.csv` table, plus `REPORT.md`.

## Steps

1. Create the folder and the baseline Dockerfile.

   ```bash
   bash setup.sh
   ```

   Expected: `setup: done. Working folder: /home/<you>/c12-lab17`.

2. Measure the baseline (`FROM node:22`, `COPY . .`).

   ```bash
   bash ~/c12-lab17/measure.sh baseline node:22
   ```

   Expected: one line such as `measured baseline: size=<bytes> bytes layers=<n> cve(critical/high)=<n or n/a> pull=<ms>ms start=<ms>ms health=ok`. It takes a while because the measurement removes and re-pulls the base image to get a cold pull.

3. Write three Dockerfiles in `~/c12-lab17/dockerfiles/`, **one base-image change each**, and copy only `package.json` and `server.js`:
   - `Dockerfile.slim` based on `node:22-slim`
   - `Dockerfile.alpine` based on `node:22-alpine`
   - `Dockerfile.distroless` based on `gcr.io/distroless/nodejs22-debian12:nonroot` (no shell; the entrypoint is already `node`)

   Run each as non-root. If the distroless tag does not exist for your date, find the current tag on the project page and use that.

4. Measure each variant: `bash ~/c12-lab17/measure.sh slim node:22-slim`, and so on, with the matching base image as the second argument.

5. Look inside one image with `dive c12lab17/orders-api:slim` (optional) and with `docker history`.

6. Write `~/c12-lab17/REPORT.md`: recommendation, one rejected alternative, trade-offs, and the limits of your measurement.

7. Check.

   ```bash
   bash check.sh
   ```

   Expected: `PASS` lines for each variant's size and health, the reduction target, and the report; `ALL CHECKS PASSED`.

## Validation

`check.sh` re-reads each image's size from the engine and compares it with `results.csv` within one percent, requires `health` to be `ok` for every row, requires at least four rows with a `baseline` row, requires the best reduction against the baseline to be 50 percent or more, and requires `REPORT.md` to have at least 80 words.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `measure.sh` stops at `docker build` | A Dockerfile is missing or misnamed | The file must be `dockerfiles/Dockerfile.<variant>` for the variant you pass |
| Distroless pull fails with `manifest unknown` | That tag does not exist now | Look up the current `nodejs` tag; use it in the Dockerfile and as the second argument |
| `health=fail` for distroless | `CMD` starts with `node` (the entrypoint already is `node`) | Use `CMD ["server.js"]` |
| `health=fail` for alpine | Port 18081 in use, or the app did not start | `docker logs c12lab17-alpine` before it is removed: run the container by hand |
| `cve_critical=n/a` | Trivy not installed | Install Trivy or keep `n/a` and say so in the report |
| Pull time is a few hundred ms | The base was pulled into a shared cache or a proxy sits in front | Say so in the report; the number is still yours but not a cold-network figure |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Removes the lab containers, the `c12lab17/orders-api` images and the folder. The public base images stay in your cache; `docker image prune -a` removes unused images.

## Stretch goals

- **inventory-api (.NET):** build a multi-stage image with the SDK image for `dotnet publish` and a chiseled ASP.NET runtime image for the final stage. Record size and start time. Try `-p:InvariantGlobalization=true` and note the effect.
- Add `--mount=type=cache` for package downloads and measure the rebuild time after a one-line source change.
- Run `CI=true dive` on each variant and compare efficiency scores.
- Re-run `measure.sh` a week later after the base images update, and compare CVE counts.

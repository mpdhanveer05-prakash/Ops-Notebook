# C12-L09 One bake file, two services, two architectures: reference solution and marking notes

`labs/LAB09_One_Bake_File_Two_Services_Two_Architectures/solution.sh` writes the files below and, with Docker, runs the whole procedure.

## docker-bake.hcl

```hcl
variable "REGISTRY" {
  default = "localhost:5001"
}

variable "TAG" {
  default = "lab"
}

group "default" {
  targets = ["orders-api", "inventory-api"]
}

target "_common" {
  platforms = ["linux/amd64", "linux/arm64"]
}

target "orders-api" {
  inherits   = ["_common"]
  context    = "./orders-api"
  dockerfile = "Dockerfile"
  tags       = ["${REGISTRY}/orders-api:${TAG}"]
}

target "inventory-api" {
  inherits   = ["_common"]
  context    = "./inventory-api"
  dockerfile = "Dockerfile"
  tags       = ["${REGISTRY}/inventory-api:${TAG}"]
}
```

## lint/Dockerfile (fixed)

```dockerfile
FROM node:26-alpine AS base
LABEL org.opencontainers.image.authors="brewbase <dev@example.invalid>"
ENV APP_HOME=/app
WORKDIR /app
COPY package.json $APP_HOME/
RUN echo "installing"
CMD ["node", "server.js"]
```

The six seeded problems and their fixes: lowercase `as` becomes `AS` (`FromAsCasing`); `MAINTAINER` becomes a `LABEL` (`MaintainerDeprecated`); `ENV APP_HOME /app` becomes `ENV APP_HOME=/app` (`LegacyKeyValueFormat`); `WORKDIR app` becomes `WORKDIR /app` (`WorkdirRelativePath`); `$APP_DIR` and `$TARGET_ENV` are not defined, so use the defined `$APP_HOME` and remove the undefined variable (`UndefinedVar`); `CMD node server.js` becomes exec form (`JSONArgsRecommended`).

## Procedure with Docker

1. Registry: `docker run -d --name c12-lab09-registry -p 127.0.0.1:5001:5000 registry:2`.
2. Emulators: `docker run --privileged --rm tonistiigi/binfmt --install arm64,amd64`.
3. Builder: `docker buildx create --name c12-lab09-builder --driver docker-container --driver-opt network=host --use`, then `docker buildx inspect --bootstrap`.
4. Timings: `docker buildx build --platform linux/arm64 --no-cache -f inventory-api/Dockerfile.emulated inventory-api` and the same with `-f inventory-api/Dockerfile`, each under `time`. (On an arm64 host use `linux/amd64`.)
5. Publish: `docker buildx bake --push`.
6. Verify: `docker buildx imagetools inspect localhost:5001/orders-api:lab` and the same for `inventory-api`; both must list `linux/amd64` and `linux/arm64`. Run `docker build --check lint`.

## Marking notes

- `results.csv` must contain the learner's **own** measured numbers. There is no reference time. The expectation worth marking is the explanation: in the emulated build the SDK stage (compiler) runs under QEMU; in the cross-compiled build it runs natively and only produces `arm64` output. A learner whose cross-compiled build is not faster should be asked what differed (cache state, network, emulator registration) rather than marked down.
- When `solution.sh` runs without Docker, `results.csv` holds placeholder values prefixed with a line `ILLUSTRATIVE VALUES, NOT MEASURED`. They exist only so the structure check can run. Do not accept them as a learner's result.
- Accept any valid HCL organisation: variables with other names, a `docker-compose.yaml`-based bake, or per-target `platforms` instead of `inherits` if the learner explains why (but the `inherits` check in `check.sh` will then report a failure that the reviewer can waive).
- Verification status: the shell scripts were syntax-checked and the static checks (bake file text, cross-compile pattern, the six lint patterns, results structure) were run offline; the bake file was **not** parsed by Buildx, and none of the Docker commands, the QEMU registration, the registry push or `docker build --check` were run, because Docker was not installed on the authoring machine. Rule names should be confirmed against the learner's Buildx version.

---
id: C08-L14
title: "Building and releasing static binaries"
course: C08
module: C08-M6
type: hands-on
level: intermediate
duration: 150
lab_id: C08-LAB14
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

Shipping a Go tool used to mean "here is a zip with a binary and a README". Modern infrastructure teams expect more: a versioned binary with an injected Git tag, checksums, multi-architecture builds, a minimal container image and a changelog. This lesson teaches you to produce all of that reliably with GoReleaser, and to understand the cross-compilation and reproducible-build mechanics underneath it.

The problem you will solve: take the C08-LAB12 webhook service and produce a GoReleaser snapshot that builds it for linux/amd64, linux/arm64, darwin/arm64 and windows/amd64, creates a multi-architecture distroless container image, injects the version at link time, and generates checksums — all locally without pushing anything.

## 2. Prerequisites

- C08-L12 (HTTP services and metrics) — the service you are releasing.
- C12 Docker and containers — FROM scratch and distroless base images, multi-arch builds.
- C11 CI/CD — releasing from CI is C11; this lesson covers the local build and GoReleaser configuration.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Cross-compile static binaries for several operating systems and architectures with CGO disabled.
2. Inject version, commit and build date at build time and expose them through a version command.
3. Produce reproducible, trimmed builds and minimal container images from scratch or distroless bases.
4. Automate releases with GoReleaser, including archives, checksums and a changelog.

## 4. Conceptual explanation

### Cross-compilation in Go

Go ships a cross-compiler in every installation. Set two environment variables and build:

```bash
GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -o tool-linux-arm64 .
```

| Variable | Values |
|---|---|
| `GOOS` | `linux`, `darwin`, `windows`, `freebsd` |
| `GOARCH` | `amd64`, `arm64`, `arm`, `s390x`, `mips64le` |
| `CGO_ENABLED` | `0` for a fully static binary; `1` to link C libraries |

`CGO_ENABLED=0` is the key flag for infrastructure tools. It disables the C bridge (cgo) and links everything from the Go standard library, producing a binary with no dependency on the target machine's libc.

### Key terms

| Term | Definition |
|---|---|
| **CGO** | Go's C interoperability bridge; disabled with `CGO_ENABLED=0` for static builds |
| **ldflags** | Linker flags passed to `go build -ldflags`; used to inject variable values |
| **-X flag** | An ldflags directive that sets a package-level variable: `-X 'main.version=v1.2.3'` |
| **-trimpath** | Removes source file paths from the binary, making builds reproducible across machines |
| **-s -w** | Strip debug info (`-s`) and DWARF tables (`-w`); reduces binary size, removes debugger support |
| **GoReleaser** | A tool that automates cross-compilation, packaging, checksums and changelog generation |
| **distroless** | Minimal container base images with only the OS root certificates and timezone data, no shell |
| **build ID** | A hash embedded in every Go binary by the linker; use `go version -m <binary>` to inspect it |
| **SBOM** | Software Bill of Materials; signing and SBOMs are covered in C21 |

### Why -trimpath matters

Without `-trimpath`, the binary contains absolute source paths from the build machine:
```
/home/builder/go/src/github.com/acme/tool/main.go
```
These paths differ between machines, making two builds of the same commit produce different binaries. `-trimpath` replaces them with module-relative paths, enabling reproducible builds.

### Distroless vs scratch

| Base | Size | Use when |
|---|---|---|
| `FROM scratch` | 0 bytes | Pure static binary with no external dependencies |
| `gcr.io/distroless/static` | ~2 MB | Need CA certificates for HTTPS or time zone data |
| `gcr.io/distroless/base` | ~20 MB | Need a subset of glibc (when cgo is unavoidable) |

The webhook service from C08-LAB12 makes HTTPS calls and needs CA certificates. Use `gcr.io/distroless/static`, not `FROM scratch`.

## 5. Architecture and working principles

```mermaid
%% (no standalone diagram for L14; the concept is in the GoReleaser config)
flowchart LR
    subgraph Source["Source + git tag"]
        src["Go source\n+ .goreleaser.yaml"]
        tag["git tag v1.2.3"]
    end
    subgraph GoReleaser["goreleaser release --snapshot"]
        build["go build\n(per GOOS/GOARCH matrix)\nCGO_ENABLED=0\n-trimpath\n-ldflags -X main.version=..."]
        archive["tar.gz / zip\n(per platform)"]
        checksum["checksums.txt\n(SHA-256)"]
        changelog["CHANGELOG.md"]
        image["docker buildx\n(multi-arch image)"]
    end
    subgraph Output["dist/"]
        bins["tool_linux_amd64\ntool_linux_arm64\ntool_darwin_arm64\ntool_windows_amd64.exe"]
        archives["tool_v1.2.3_linux_amd64.tar.gz\n..."]
        sums["checksums.txt"]
    end

    src --> build
    tag --> build
    build --> archive
    build --> checksum
    build --> changelog
    build --> image
    archive --> archives
    checksum --> sums
    build --> bins

    style bins fill:#2a9d8f,color:#fff
    style sums fill:#264653,color:#fff
```

*Figure 1: GoReleaser reads the source and git tag, compiles for each platform in the matrix with CGO disabled and trimpath enabled, injects the version via ldflags, packages archives, generates a checksum file and builds a multi-architecture container image.*

**Version injection:**

```go
// version.go
package main

import "fmt"

var (
    version   = "dev"   // set by -ldflags -X main.version=...
    commit    = "none"  // set by -ldflags -X main.commit=...
    buildDate = "unknown"
)

func printVersion() {
    fmt.Printf("version: %s\ncommit:  %s\nbuilt:   %s\n", version, commit, buildDate)
}
```

Build with injected values:
```bash
go build \
  -ldflags "-X main.version=$(git describe --tags) \
            -X main.commit=$(git rev-parse --short HEAD) \
            -X main.buildDate=$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  -trimpath \
  -o ./bin/tool .
```

## 6. Real-world engineering examples

**Kubernetes CLI plugins:** Every `kubectl` plugin is a static binary named `kubectl-<name>`. Teams cross-compile for linux/amd64 and darwin/arm64 (Apple Silicon), put the archives on a GitHub release, and reference them in a Krew plugin manifest.

**Terraform providers:** Every Terraform provider is cross-compiled by the Terraform registry CI using GoReleaser. The `.goreleaser.yaml` in the official provider template produces binaries for 5 platforms, signs them with cosign and uploads an SBOM.

**Brewbase toolchain:** The `brewctl` binary (from C08-LAB07 and C08-LAB12) is used by the ops team on their laptops (darwin/arm64 and linux/amd64) and in CI (linux/amd64). GoReleaser produces a single snapshot that covers all three with one command.

## 7. Technical demonstration

### Minimal GoReleaser configuration

```yaml
# .goreleaser.yaml
version: 2

before:
  hooks:
    - go mod tidy
    - go test ./...

builds:
  - id: webhook-service
    main: ./cmd/webhook-service
    binary: webhook-service
    env:
      - CGO_ENABLED=0
    flags:
      - -trimpath
    ldflags:
      - -s -w
      - -X main.version={{.Version}}
      - -X main.commit={{.Commit}}
      - -X main.buildDate={{.Date}}
    goos:
      - linux
      - darwin
      - windows
    goarch:
      - amd64
      - arm64

archives:
  - format: tar.gz
    format_overrides:
      - goos: windows
        format: zip
    name_template: "{{ .ProjectName }}_{{ .Version }}_{{ .Os }}_{{ .Arch }}"

checksum:
  name_template: "checksums.txt"
  algorithm: sha256

dockers:
  - image_templates:
      - "ghcr.io/example/webhook-service:{{ .Version }}-amd64"
    dockerfile: Dockerfile
    use: buildx
    build_flag_templates:
      - "--platform=linux/amd64"
  - image_templates:
      - "ghcr.io/example/webhook-service:{{ .Version }}-arm64"
    dockerfile: Dockerfile
    use: buildx
    build_flag_templates:
      - "--platform=linux/arm64"

docker_manifests:
  - name_template: "ghcr.io/example/webhook-service:{{ .Version }}"
    image_templates:
      - "ghcr.io/example/webhook-service:{{ .Version }}-amd64"
      - "ghcr.io/example/webhook-service:{{ .Version }}-arm64"

changelog:
  sort: asc
  filters:
    exclude:
      - "^docs:"
      - "^test:"
```

### Distroless Dockerfile

```dockerfile
FROM gcr.io/distroless/static:nonroot AS final
COPY webhook-service /webhook-service
USER nonroot:nonroot
ENTRYPOINT ["/webhook-service"]
```

Build the binary first (CGO disabled, linux/amd64), then copy into distroless:
```dockerfile
FROM golang:1.24-alpine AS builder
WORKDIR /src
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build \
    -trimpath \
    -ldflags "-s -w -X main.version=dev" \
    -o /webhook-service ./cmd/webhook-service

FROM gcr.io/distroless/static:nonroot
COPY --from=builder /webhook-service /webhook-service
USER nonroot:nonroot
ENTRYPOINT ["/webhook-service"]
```

### Local snapshot build

```bash
goreleaser release --snapshot --clean
ls dist/
```

`--snapshot` creates a full release artefact set without pushing to GitHub or requiring a Git tag.

## 8. Hands-on lab

**Lab: C08-LAB14 — Release the webhook service for four platforms**

See `labs/LAB14_Release_The_Webhook_Service_For_Four_Platforms/README.md`.

**Goal:** Configure GoReleaser for the C08-LAB12 service. Run a local snapshot. Verify each binary prints the injected version, the image runs as non-root and is under 15 MB, and checksums verify.

**Success criteria:**
- Each binary prints the injected version string on `--version`.
- The container image runs as non-root (`whoami` returns `nonroot`).
- Image size is under 15 MB.
- `sha256sum --check checksums.txt` passes for all archives.

## 9. Common mistakes and troubleshooting

**Binary still depends on libc**
Run `ldd ./binary` on Linux — if it lists `libc.so.6`, cgo is linked. Ensure `CGO_ENABLED=0` is set. Some packages (like `net`) may use cgo by default; force pure Go with the `netgo` build tag: `-tags netgo`.

**`-s -w` and what you lose**
Stripping debug info (`-s`) and DWARF tables (`-w`) makes the binary smaller but removes stack traces from crash dumps and prevents `dlv` attachment. For production binaries this is usually fine; for development keep debug info.

**`version` variable not set**
If the `-X` path is wrong (wrong package name or variable name), the variable stays at its zero value `"dev"`. Verify with `go tool nm ./binary | grep version`.

**GoReleaser fails with `git is in a dirty state`**
GoReleaser checks for uncommitted changes by default. Use `--snapshot` for local testing or commit/stash your changes before a real release.

**distroless image missing CA certificates**
`gcr.io/distroless/static` includes CA certificates. `FROM scratch` does not. If your binary makes HTTPS calls, use `gcr.io/distroless/static`, not scratch.

## 10. Best practices

1. **Always set `CGO_ENABLED=0` in release builds.** Pin it in `.goreleaser.yaml` under `env`.
2. **Always use `-trimpath`.** Required for reproducible builds; tiny cost, significant benefit.
3. **Inject version, commit and date at link time.** Users and support engineers need to know what they are running.
4. **Use distroless, not scratch, for services that call HTTPS.** scratch has no CA certificates.
5. **Run the container as non-root.** `USER nonroot:nonroot` in the final Dockerfile stage.
6. **Verify checksums in CI.** Add a step that runs `sha256sum --check checksums.txt` after downloading artefacts.

## 11. Knowledge check

> Answers are in `exercises/L14_answers.md`.

1. What does `CGO_ENABLED=0` do?
   - A) Disables garbage collection
   - B) Prevents the linker from including C libraries, producing a fully static binary
   - C) Skips the assembler step in the build pipeline
   - D) Forces the use of the Go scheduler instead of OS threads

2. You build a binary on a Mac for Linux and run `ldd ./binary` on Linux — it lists `libc.so.6`. What is the most likely cause?
   - A) You forgot `-trimpath`
   - B) `CGO_ENABLED` was not set to `0` during the build
   - C) You used `go run` instead of `go build`
   - D) The binary was not stripped with `-s -w`

3. What does `-X main.version=v1.2.3` in the `-ldflags` do?
   - A) Sets the Go language version the binary was compiled with
   - B) Sets the value of the `version` package-level variable in `package main` to `v1.2.3` at link time
   - C) Embeds `v1.2.3` as a build tag in the binary's metadata
   - D) Renames the output binary to `v1.2.3`

4. Which Dockerfile base image is correct for a static Go binary that makes HTTPS API calls?
   - A) `FROM scratch` — smallest possible image
   - B) `FROM gcr.io/distroless/static:nonroot` — includes CA certificates for HTTPS
   - C) `FROM ubuntu:24.04` — most compatible
   - D) `FROM golang:1.24-alpine` — includes the full toolchain

5. `goreleaser release --snapshot --clean` does NOT:
   - A) Build binaries for all configured platforms
   - B) Push anything to GitHub or require a Git tag
   - C) Create archives and checksums in `dist/`
   - D) Build the Docker images listed in `dockers:`

6. `-trimpath` removes:
   - A) Debug symbols from the binary
   - B) Absolute source file paths, making builds reproducible across machines
   - C) The DWARF debugging tables
   - D) Unused functions from the binary (dead code elimination)

7. You want to verify the downloaded binary was not tampered with. Which file from a GoReleaser release should you check against?
   - A) `go.sum`
   - B) `checksums.txt`
   - C) The `.goreleaser.yaml` configuration
   - D) The binary's build ID

8. A distroless image runs as root by default. How do you change this?
   - A) Set `ENV USER=nonroot` in the Dockerfile
   - B) Add `USER nonroot:nonroot` before the `ENTRYPOINT` in the final stage
   - C) Pass `--user nonroot` to `docker run`
   - D) Use `gcr.io/distroless/static:latest` instead of `gcr.io/distroless/static:nonroot`

## 12. Practical assignment

**Task:** Extend the GoReleaser configuration from the lab to also produce a `.rpm` package for `linux/amd64` using GoReleaser's `nfpms` block. The package should install the binary to `/usr/local/bin/webhook-service` and add a systemd service unit file from `packaging/webhook-service.service`.

**Acceptance criteria:**
- `goreleaser release --snapshot --clean` produces a `.rpm` in `dist/`.
- The `.rpm` can be installed with `rpm -i` on a Fedora container without errors.
- The systemd unit file is present at `/etc/systemd/system/webhook-service.service` after installation.
- The binary at `/usr/local/bin/webhook-service --version` prints the injected version.

See `exercises/L14_hints.md` for hints and `exercises/L14_solution.md` for the reference solution.

## 13. Lesson summary

Go cross-compiles static binaries with two environment variables (`GOOS`, `GOARCH`) and `CGO_ENABLED=0`. Build-time version injection uses `-ldflags "-X package.variable=value"` and `-trimpath` makes builds reproducible by removing absolute source paths. Container images for Go services should use `gcr.io/distroless/static:nonroot` as the final base — it includes CA certificates and runs as non-root, while remaining tiny. GoReleaser automates the full release pipeline: cross-compilation, archives, checksums, changelog and multi-arch images, all configurable in a single `.goreleaser.yaml`.

## 14. Further learning

- **GoReleaser documentation** (goreleaser.com) — full configuration reference.
- **C12 Docker and containers** — multi-arch builds, distroless images in depth.
- **C11 CI/CD** — automating GoReleaser releases from GitHub Actions or GitLab CI.
- **C21 Supply chain security** — signing binaries and SBOMs, the natural next step after GoReleaser.

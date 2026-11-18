# LAB14 — Release the webhook service for four platforms

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L14 Building and releasing static binaries  
**Tier:** local-containers | **Automation:** manual | **Duration:** ~75 min

## Goal

Take the webhook service from C08-LAB12 and produce a GoReleaser snapshot that:
1. Builds for `linux/amd64`, `linux/arm64`, `darwin/arm64` and `windows/amd64`
2. Injects version, commit and build date into each binary
3. Produces a multi-architecture distroless container image
4. Generates `checksums.txt` covering all archives

## Setup

```bash
# Install GoReleaser
go install github.com/goreleaser/goreleaser/v2@latest

# Tag the repo (GoReleaser needs a version)
git tag v0.1.0

# Start from the LAB12 source (or the provided starter)
cd labs/LAB14_Release_The_Webhook_Service_For_Four_Platforms/starter
```

## Steps

### 1. Add a version command

In `cmd/webhook-service/version.go`, declare:
```go
var (
    version   = "dev"
    commit    = "none"
    buildDate = "unknown"
)
```
Wire it to a `--version` flag in `main.go`.

### 2. Create .goreleaser.yaml

Use the template from the lesson. Key requirements:
- `CGO_ENABLED=0`, `-trimpath`, `-s -w` in every build
- `-X main.version={{.Version}}` etc. in `ldflags`
- `goos: [linux, darwin, windows]`, `goarch: [amd64, arm64]`
- `dockers` with two build templates (amd64, arm64) and a `docker_manifests` entry

### 3. Create a distroless Dockerfile

```dockerfile
FROM gcr.io/distroless/static:nonroot
COPY webhook-service /webhook-service
USER nonroot:nonroot
ENTRYPOINT ["/webhook-service"]
```

### 4. Run the snapshot

```bash
goreleaser release --snapshot --clean
```

## Verification

```bash
# Check each binary prints the version
./dist/webhook-service_linux_amd64_v1/webhook-service --version

# Verify non-root
docker run --rm ghcr.io/example/webhook-service:0.1.0-SNAPSHOT-amd64 whoami
# Expected: nonroot

# Check image size
docker image inspect ghcr.io/example/webhook-service:0.1.0-SNAPSHOT-amd64 \
  --format '{{.Size}}' | awk '{print $1/1024/1024 " MB"}'
# Expected: < 15 MB

# Verify checksums
cd dist && sha256sum --check checksums.txt
```

## Success criteria

- [ ] Four binaries present in `dist/`
- [ ] Each binary prints the injected version on `--version`
- [ ] Container image runs as `nonroot`
- [ ] Image size under 15 MB
- [ ] `sha256sum --check checksums.txt` passes
- [ ] `go vet ./...` is clean

## Hints

See `exercises/L14_hints.md` in the lessons directory.

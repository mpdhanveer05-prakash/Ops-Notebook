# LAB01: A Host-Info Tool in Go

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L01  
**Time budget:** 45 minutes  
**Tier:** local  
**Prerequisites:** Go installed, lesson C08-L01 read

## Goal

Create a Go module named `github.com/example/hostinfo` and write a program that prints hostname, OS, architecture, CPU count, Go version, and approximate free memory. Build a binary and confirm it runs without the Go toolchain on PATH.

## Setup

1. Install Go (see lesson C08-L01, section 7 for installation instructions).
2. Verify: `go version` should print a supported release.
3. Create a fresh working directory:
   ```bash
   mkdir ~/hostinfo && cd ~/hostinfo
   ```

## Steps

### Step 1 — Create the module

```bash
go mod init github.com/example/hostinfo
```

Verify `go.mod` was created and contains your module path.

### Step 2 — Write main.go

Create `main.go` with the following:
- Import `fmt`, `os`, `runtime`
- Collect hostname with `os.Hostname()`
- Print: Hostname, OS, Arch, CPUs, Go version
- Add memory using `runtime.MemStats` (call `runtime.ReadMemStats(&m)`, print `m.Sys/1024/1024` as free MB)

### Step 3 — Run with go run

```bash
go run .
```

You should see six lines of output.

### Step 4 — Check formatting and vet

```bash
gofmt -l .
go vet ./...
```

Both should produce no output. If `gofmt -l .` lists your file, run `gofmt -w .` and check again.

### Step 5 — Build a binary

```bash
go build -o hostinfo .
```

### Step 6 — Run the binary standalone

Copy the binary to `/tmp` and run it without Go in PATH:

```bash
cp hostinfo /tmp/hostinfo
# Remove Go from PATH temporarily to test
env -i PATH=/usr/bin:/bin /tmp/hostinfo
```

The binary should still print all six lines.

### Step 7 — Verify it is statically linked

```bash
file hostinfo
```

Expected (Linux):
```
hostinfo: ELF 64-bit LSB executable, x86-64, version 1 (SYSV), statically linked, ...
```

## Acceptance criteria

- [ ] `go vet ./...` exits 0 with no output
- [ ] `gofmt -l ./...` exits 0 with no output
- [ ] `./hostinfo` prints hostname, os, arch, cpus, go version, and free_memory_mb
- [ ] The binary runs from `/tmp/hostinfo` without Go on PATH
- [ ] `file ./hostinfo` shows `statically linked`

## Extension (optional)

Add a `--json` flag that outputs the same fields as a JSON object (see the practical assignment in the lesson).

## Troubleshooting

| Symptom | Fix |
|---|---|
| `go: command not found` | Add `/usr/local/go/bin` to PATH, then `source ~/.profile` |
| `no Go files in .` | Ensure `main.go` exists in the current directory |
| Binary is not statically linked | Make sure CGO_ENABLED is not set to 1; rebuild with `CGO_ENABLED=0 go build .` |
| `hostname: ...` error | Unusual in a normal VM; check `/etc/hostname` exists |

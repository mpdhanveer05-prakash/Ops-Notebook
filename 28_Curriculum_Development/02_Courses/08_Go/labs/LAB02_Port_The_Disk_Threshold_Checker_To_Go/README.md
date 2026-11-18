# LAB02: Port the Disk Threshold Checker to Go

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L02  
**Time budget:** 60 minutes  
**Tier:** local  
**Prerequisites:** C08-L02 read; Go installed

## Goal

Re-implement the C05 disk and load threshold checker in Go using `syscall.Statfs`. The Go binary must produce identical exit codes to the Python version for the same inputs.

## Steps

### Step 1 — Set up the module

```bash
mkdir ~/diskcheck && cd ~/diskcheck
go mod init github.com/example/diskcheck
```

### Step 2 — Implement checkDisk

Create `main.go` with a `checkDisk(path string, warn, crit int) (string, int)` function using `syscall.Statfs`.

Compute:
```
total = stat.Blocks * uint64(stat.Bsize)
avail = stat.Bavail * uint64(stat.Bsize)
pct   = (total - avail) * 100 / total
```

Return exit code 0/1/2 for ok/warn/critical.

### Step 3 — Add flags

Parse `--path`, `--disk-warn` and `--disk-crit` using the `flag` package.

### Step 4 — Write tests

Create `main_test.go` with at least two tests:
- `TestCheckDiskHighThreshold`: call with warn=99, crit=100 → expect exit code 0
- `TestCheckDiskCritical`: call with warn=0, crit=0 → expect exit code 2

```bash
go test ./...
```

### Step 5 — Build and test manually

```bash
go build -o diskcheck .
./diskcheck --path=/ --disk-warn=80 --disk-crit=90
```

### Step 6 — Verify quality gates

```bash
go vet ./...
gofmt -l ./...
```

Both must produce no output.

## Acceptance criteria

- [ ] `./diskcheck` exits 0, 1, or 2 correctly for threshold combinations
- [ ] `go test ./...` passes with at least two test cases
- [ ] `go vet ./...` clean
- [ ] `gofmt -l ./...` clean

## Troubleshooting

| Symptom | Fix |
|---|---|
| `syscall.Statfs undefined` | Check GOOS is linux; use `golang.org/x/sys/unix` on macOS |
| Integer overflow in pct calculation | Keep arithmetic in uint64; only convert to int at the end |
| Test fails non-deterministically | Thresholds too close to actual disk usage; use 0/1 or 99/100 |

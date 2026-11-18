# L02 Practical Assignment — Reference Solution

## Key functions

```go
// checkDisk returns a message and exit code for a path.
func checkDisk(path string, warn, crit int) (string, int) {
    var stat syscall.Statfs_t
    if err := syscall.Statfs(path, &stat); err != nil {
        return fmt.Sprintf("UNKNOWN: %s: %v", path, err), 3
    }
    total := stat.Blocks * uint64(stat.Bsize)
    avail := stat.Bavail * uint64(stat.Bsize)
    pct := int((total - avail) * 100 / total)
    switch {
    case pct >= crit:
        return fmt.Sprintf("CRITICAL: %s %d%% used", path, pct), 2
    case pct >= warn:
        return fmt.Sprintf("WARNING: %s %d%% used", path, pct), 1
    default:
        return fmt.Sprintf("OK: %s %d%% used", path, pct), 0
    }
}

// checkLoadAvgValue checks a pre-read load value against a threshold.
func checkLoadAvgValue(load, warn float64) (string, int) {
    if load >= warn {
        return fmt.Sprintf("WARNING: load %.2f", load), 1
    }
    return fmt.Sprintf("OK: load %.2f", load), 0
}
```

## Test file

```go
func TestCheckDiskHighThreshold(t *testing.T) {
    _, code := checkDisk("/", 99, 100)
    if code != 0 {
        t.Errorf("want 0, got %d", code)
    }
}

func TestCheckLoadWarn(t *testing.T) {
    _, code := checkLoadAvgValue(3.5, 2.0)
    if code != 1 {
        t.Errorf("want 1, got %d", code)
    }
}

func TestCheckLoadOK(t *testing.T) {
    _, code := checkLoadAvgValue(0.5, 2.0)
    if code != 0 {
        t.Errorf("want 0, got %d", code)
    }
}
```

## Marking notes

| Criterion | Check |
|---|---|
| Four flags parsed | `--path`, `--disk-warn`, `--disk-crit`, `--load-warn` |
| Worst exit code returned | Test with crit disk + ok load → exit 2 |
| Tests pass | `go test ./...` exits 0 |
| go vet clean | No output |
| gofmt clean | No output |

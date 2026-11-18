# L06 Practical Assignment — Reference Solution

## Pure helper for testing

```go
// exitCode is extracted from checkDisk so it is testable without real disk access.
func exitCode(pct, warn, crit int) int {
    switch {
    case pct >= crit:
        return 2
    case pct >= warn:
        return 1
    default:
        return 0
    }
}
```

## Table-driven test

```go
func TestExitCode(t *testing.T) {
    cases := []struct {
        name string
        pct, warn, crit, want int
    }{
        {"ok",             70, 80, 90, 0},
        {"exactly warn",   80, 80, 90, 1},
        {"between",        85, 80, 90, 1},
        {"exactly crit",   90, 80, 90, 2},
        {"above crit",     95, 80, 90, 2},
        {"below warn",     79, 80, 90, 0},
    }
    for _, tc := range cases {
        t.Run(tc.name, func(t *testing.T) {
            if got := exitCode(tc.pct, tc.warn, tc.crit); got != tc.want {
                t.Errorf("exitCode(%d,%d,%d)=%d want %d", tc.pct, tc.warn, tc.crit, got, tc.want)
            }
        })
    }
}
```

## Benchmark

```go
func BenchmarkExitCode(b *testing.B) {
    for b.Loop() {
        exitCode(85, 80, 90)
    }
}
```

## Marking notes

| Criterion | Check |
|---|---|
| Table-driven test with ≥3 cases | t.Run used with descriptive names |
| Benchmark reports ns/op | `go test -bench=. -benchmem ./...` runs |
| -race -count=10 -shuffle=on passes | Consistent green across 10 runs |
| go vet clean | No output |
| gofmt clean | No output |

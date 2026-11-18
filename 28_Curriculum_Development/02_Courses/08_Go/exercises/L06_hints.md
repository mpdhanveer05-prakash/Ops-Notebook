# L06 Practical Assignment — Hints

## Task
Table-driven test for checkDisk, a benchmark, and passing -race -count=10 -shuffle=on.

<details>
<summary>Hint 1: Table-driven test structure</summary>

```go
func TestCheckDisk(t *testing.T) {
    cases := []struct {
        name string
        pct  int
        warn int
        crit int
        want int
    }{
        {"ok",       70, 80, 90, 0},
        {"warning",  85, 80, 90, 1},
        {"critical", 95, 80, 90, 2},
        {"exactly at warn", 80, 80, 90, 1},
    }
    for _, tc := range cases {
        t.Run(tc.name, func(t *testing.T) {
            _, code := checkDisk("/", tc.warn, tc.crit)
            // Note: real disk % may not match tc.pct — use a pure exitCode helper instead
            _ = code
        })
    }
}
```

If `checkDisk` calls `syscall.Statfs`, extract an `exitCode(pct, warn, crit int) int` helper and test that instead.
</details>

<details>
<summary>Hint 2: Benchmark structure</summary>

```go
func BenchmarkExitCode(b *testing.B) {
    for b.Loop() {
        exitCode(85, 80, 90)
    }
}
```

Run with: `go test -bench=BenchmarkExitCode -benchmem ./...`
</details>

<details>
<summary>Hint 3: Finding map order dependency</summary>

If a test iterates a map and builds a string, it will fail intermittently. Look for `for k, v := range someMap` that contributes to a string that is then compared with a fixed expected value. Fix by sorting the keys first.
</details>

<details>
<summary>Hint 4: Detecting and fixing a data race</summary>

```bash
go test -race ./...
```

Look for `DATA RACE` in the output. The race report shows which goroutines accessed the memory. Fix by adding `sync/atomic` for a counter, or `sync.Mutex` for a map.
</details>

<details>
<summary>Hint 5: Running the full check</summary>

```bash
# Run 10 times with shuffled order and race detector:
go test -race -count=10 -shuffle=on ./...
```

If this passes consistently (all 10 runs), you have fixed the flakiness.
</details>

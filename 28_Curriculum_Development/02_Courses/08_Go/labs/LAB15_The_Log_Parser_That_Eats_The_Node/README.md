# LAB15 — The log parser that eats the node

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L15 Profiling and performance tuning  
**Tier:** local | **Automation:** manual | **Duration:** ~90 min

## Scenario

The nightly Brewbase log-analysis job runs in a container with a 512 MB memory limit and a 5-minute timeout. It is currently getting OOM-killed on logs larger than 300 MB, and on a 1 GB test log it takes over 8 minutes before the OOM killer terminates it.

You have been given the broken source (`logparser/`) and a 1 GB test log generator. Your job: profile, find, fix and prove.

## Setup

```bash
# Install benchstat
go install golang.org/x/perf/cmd/benchstat@latest

# Generate the 1 GB test log
go run ./cmd/gen-testlog --size 1GiB --out /tmp/brewbase-audit.log

# Run the broken parser (expect it to OOM or time out)
time go run ./cmd/logparser --input /tmp/brewbase-audit.log --output /tmp/report.json
```

## Steps

### 1. Write a benchmark

Add `BenchmarkParseLine` to `logparser/parser_test.go` using the 10,000-line input from the hints.

### 2. Collect the initial profile

```bash
go test -bench=BenchmarkParseLine \
    -cpuprofile=cpu-before.out \
    -memprofile=mem-before.out \
    -count=10 -benchtime=3s \
    ./logparser/ > before.txt
```

### 3. Read the flame graph

```bash
go tool pprof -http=:8080 cpu-before.out
# Open http://localhost:8080 in your browser
# Click "Flame Graph" in the View menu
```

### 4. Fix fault 1: per-line regexp compilation

Find the `regexp.Compile` or `regexp.MustCompile` call inside a function. Move it to a package-level variable.

```bash
# Re-run benchmark after fix 1
go test -bench=BenchmarkParseLine -count=10 -benchtime=3s ./logparser/ > after-fix1.txt
benchstat before.txt after-fix1.txt
```

### 5. Fix fault 2: whole-file read

Find the `os.ReadFile` or `ioutil.ReadFile` call. Replace with `bufio.Scanner`.

```bash
go test -bench=BenchmarkParseLine -count=10 -benchtime=3s ./logparser/ > after-fix2.txt
benchstat after-fix1.txt after-fix2.txt
```

### 6. Fix fault 3: string concatenation

Find `result += ...` in a loop. Replace with `strings.Builder`.

```bash
go test -bench=BenchmarkParseLine -count=10 -benchtime=3s ./logparser/ > after-fix3.txt
benchstat after-fix2.txt after-fix3.txt
```

### 7. Final verification

```bash
# Run on the full 1 GB log
time go run ./cmd/logparser --input /tmp/brewbase-audit.log --output /tmp/report.json
# Target: under 30 seconds

# Check peak memory with pprof
go test -bench=BenchmarkParseLine -memprofile=mem-after.out -count=1 ./logparser/
go tool pprof -top mem-after.out
# Target: under 100 MB inuse_space
```

### 8. Write the performance note

Create `perf-note.md` with:
- Summary of each fault (cause + evidence)
- benchstat before/after for each fix
- Final runtime and memory numbers

## Success criteria

- [ ] Runtime on the 1 GB test log is under 30 seconds
- [ ] Peak memory under 100 MB
- [ ] `benchstat` shows p < 0.05 for each fix
- [ ] `perf-note.md` documents all three faults with evidence
- [ ] `go test -race ./...` passes on the fixed code

## Hints

See `exercises/L15_hints.md` in the lessons directory.

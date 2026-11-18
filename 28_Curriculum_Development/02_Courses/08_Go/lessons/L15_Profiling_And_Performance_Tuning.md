---
id: C08-L15
title: "Profiling and performance tuning"
course: C08
module: C08-M6
type: hands-on
level: advanced
duration: 150
lab_id: C08-LAB15
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

## 1. Lesson introduction

The nightly log-processing job takes 8 minutes and uses 2 GB of memory on a 500 MB log file. Someone says "just add more RAM". You say "let me profile it first". This lesson teaches you to find exactly where a Go tool spends its time and memory, fix the dominant cost with evidence, and prove the improvement with benchmarks before shipping the fix.

The problem you will solve: a provided Go log-processing tool takes minutes and over 2 GB of memory on a 1 GB log and gets OOM-killed in its container. You will profile it, find per-line regexp compilation, whole-file reads and string concatenation in a loop, fix them one at a time, and record the improvement with benchstat until runtime and peak memory meet the stated budget.

## 2. Prerequisites

- C08-L14 (releases and static binaries) — final lesson in the module sequence.
- C08-L06 (testing) — benchmarks are in the testing package.
- C08-L09 (goroutines) — goroutine profiles and leak detection.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Collect CPU, heap, allocation and goroutine profiles with pprof from tests and running services.
2. Read flame graphs and top views to locate the dominant cost.
3. Compare benchmark results statistically with benchstat before claiming an improvement.
4. Explain how `GOGC` and `GOMEMLIMIT` affect a tool running under a container memory limit.

## 4. Conceptual explanation

### The measurement loop

**Measure first. Never optimise by intuition.**

```
Write benchmark → Profile → Identify dominant cost → Fix one thing →
Re-run benchmark → Run benchstat → Document → Repeat if needed
```

Each iteration fixes one identified problem and measures the result. Fixing multiple things at once makes it impossible to know which change helped.

### Key terms

| Term | Definition |
|---|---|
| **pprof** | Go's profiling subsystem; collects CPU samples, heap allocations, goroutine stacks |
| **Flame graph** | A visualisation of the call stack sampled during profiling; wider bars = more time |
| **CPU profile** | Samples the call stack at ~100 Hz; shows where the CPU spends time |
| **Heap profile** | Snapshots live allocations; shows what is consuming memory right now |
| **Alloc profile** | Counts all allocations since process start; shows allocation hot spots |
| **Escape analysis** | The compiler's decision about whether a value lives on the heap or stack |
| **benchstat** | A tool that compares two sets of benchmark results with statistical significance |
| **GOGC** | The GC target percentage (default 100 = trigger GC when heap doubles) |
| **GOMEMLIMIT** | A soft limit on total Go runtime memory; added in Go 1.19; respects container cgroups |
| **sync.Pool** | A free-list for reusing allocated objects to reduce GC pressure |

### Common performance anti-patterns in Go tools

| Anti-pattern | Symptom | Fix |
|---|---|---|
| Regexp compiled inside a loop | High CPU in `regexp.Compile` | Compile once at package level with `regexp.MustCompile` |
| `os.ReadFile` on a 1 GB log | Sudden 1 GB heap spike | Use `bufio.Scanner` or `bufio.Reader` |
| String concatenation in a loop | High alloc count in string packages | Use `strings.Builder` or `bytes.Buffer` |
| Per-request JSON decoder | Many small allocations | Reuse `json.Decoder` or `sync.Pool` |
| Unbounded goroutines | Growing goroutine count | Use a worker pool with a bounded channel (C08-L09) |

### GOGC and GOMEMLIMIT under container limits

A Go process running in a container with a 512 MB memory limit can be OOM-killed if:
1. It allocates faster than GC can keep up (`GOGC=100` triggers too late)
2. It allocates a large object that temporarily exceeds the limit

```bash
# More aggressive GC (triggers at 50% heap growth instead of 100%)
GOGC=50 ./tool

# Hard ceiling on Go runtime memory (Go 1.19+)
GOMEMLIMIT=400MiB ./tool
```

`GOMEMLIMIT` is the right knob for container workloads. It tells the runtime "do not let Go's heap exceed 400 MiB, even if that means running GC constantly". Set it to ~90% of the container memory limit.

## 5. Architecture and working principles

```mermaid
%% (no standalone diagram for L15; pprof workflow is in the text)
flowchart LR
    subgraph Collect["Collect profiles"]
        bench["go test -bench . -cpuprofile cpu.out\n-memprofile mem.out"]
        http["import _ net/http/pprof\nGET /debug/pprof/heap"]
        signal["SIGUSR1 handler\nruntime.GoroutineProfile"]
    end
    subgraph Analyse["Analyse"]
        top["go tool pprof -top cpu.out\n(highest cumulative samples)"]
        flame["go tool pprof -http=:8080 cpu.out\n(flame graph in browser)"]
        list["go tool pprof -list=FunctionName cpu.out\n(annotated source)"]
    end
    subgraph Prove["Prove improvement"]
        b1["go test -bench=. -count=10 > before.txt"]
        b2["go test -bench=. -count=10 > after.txt"]
        bs["benchstat before.txt after.txt\n(statistical comparison)"]
    end

    bench --> top
    http --> flame
    signal --> list
    top --> b1
    flame --> b1
    b1 --> b2
    b2 --> bs

    style bs fill:#2a9d8f,color:#fff
```

*Figure 1: The profiling workflow. Profiles are collected from benchmarks or running services. go tool pprof analyses them in top, flame-graph or annotated source views. Improvements are verified with benchstat before/after comparisons.*

**Enabling pprof in a service:**

```go
import _ "net/http/pprof"

// In a goroutine, run a debug server on a non-public port
go func() {
    log.Println(http.ListenAndServe("127.0.0.1:6060", nil))
}()
```

This registers pprof handlers on the default mux. Access at:
- `http://localhost:6060/debug/pprof/` — index
- `http://localhost:6060/debug/pprof/heap?gc=1` — heap profile after a GC
- `http://localhost:6060/debug/pprof/goroutine?debug=2` — all goroutine stacks

**Never expose the pprof server on a public port.** It reveals internal function names and can be used to trigger unbounded memory reads.

## 6. Real-world engineering examples

**Kubernetes API server:** The API server exposes `/debug/pprof/` on port 10257 (the secure port, only accessible to cluster admins). When a cluster shows high API server CPU, SREs collect a 30-second CPU profile and look at the flame graph to find which handler is hot.

**Prometheus:** The node_exporter has a known historical issue where `strings.Builder` versus `+` concatenation in its text format writer caused 3x more allocations per scrape. The fix was a one-line change measured with benchstat before merging.

**Brewbase log worker:** The Python log worker from the Brewbase architecture processes Valkey audit logs. If the team ever rewrites it in Go (a natural step after C08), the first profiling run will almost certainly find `regexp.Compile` inside the hot path — the most common first-time Go performance bug.

## 7. Technical demonstration

### Collecting a CPU profile from a benchmark

```go
// logparser/parser_test.go
func BenchmarkParseLine(b *testing.B) {
    line := `2024-01-15T10:30:45Z INFO orders-api req_id=abc123 status=200 duration_ms=42`
    b.ResetTimer()
    for b.Loop() {
        _, _ = ParseLine(line)
    }
}
```

```bash
go test -bench=BenchmarkParseLine -cpuprofile=cpu.out -memprofile=mem.out -count=1 ./logparser/
go tool pprof -top cpu.out
```

Output (before fix):
```
Showing top 5 nodes out of 42
      flat  flat%   sum%        cum   cum%
     1.23s 61.50% 61.50%      1.23s 61.50%  regexp.(*Regexp).FindStringSubmatch
     0.45s 22.50% 84.00%      0.45s 22.50%  regexp.Compile
```

61% of CPU in `regexp.FindStringSubmatch` and 22% in `regexp.Compile` — a regexp is being compiled on every call. Fix:

```go
var lineRE = regexp.MustCompile(`^(\S+) (\w+) (\S+) (.+)$`)

func ParseLine(line string) (Record, error) {
    m := lineRE.FindStringSubmatch(line)
    // ...
}
```

### Reading a large file without loading it into memory

```go
// BEFORE — reads entire file into memory
data, err := os.ReadFile(path)
lines := strings.Split(string(data), "\n")

// AFTER — reads line by line
f, err := os.Open(path)
if err != nil { return err }
defer f.Close()

scanner := bufio.NewScanner(f)
const maxLine = 1 << 20 // 1 MB line buffer
scanner.Buffer(make([]byte, maxLine), maxLine)
for scanner.Scan() {
    processLine(scanner.Text())
}
return scanner.Err()
```

### Proving improvement with benchstat

```bash
# Run before fix (10 times for statistical stability)
go test -bench=BenchmarkParseLine -count=10 ./logparser/ > before.txt

# Apply fix, then:
go test -bench=BenchmarkParseLine -count=10 ./logparser/ > after.txt

# Compare
benchstat before.txt after.txt
```

Output:
```
                  │   before.txt   │            after.txt             │
                  │    sec/op      │    sec/op     vs base            │
ParseLine-8         892.3n ± 2%     45.1n ± 1%  -94.95% (p=0.000 n=10)
                  │    B/op        │    B/op       vs base            │
ParseLine-8         1.024Ki ± 0%    96.00 ± 0%  -90.63% (p=0.000 n=10)
```

A p-value of 0.000 and `-94.95%` is conclusive. The result section belongs in the performance note.

## 8. Hands-on lab

**Lab: C08-LAB15 — The log parser that eats the node**

See `labs/LAB15_The_Log_Parser_That_Eats_The_Node/README.md`.

**Goal:** Profile the provided broken parser, find all three performance faults, fix them one at a time, and produce a performance note with before/after benchstat output.

**Success criteria:**
- Runtime on the 1 GB test log is under the stated budget (provided in the lab).
- Peak memory is under 100 MB (from `/debug/pprof/heap` during the run).
- benchstat shows each fix's improvement with p < 0.05.
- Performance note (`perf-note.md`) includes benchstat output and explains each cause.

## 9. Common mistakes and troubleshooting

**Profile shows no samples**
The function you are profiling finishes too fast. Increase the input size or run `-benchtime=5s` to get enough samples.

**Flame graph shows only runtime functions**
You have `-s` (strip symbols) in your build flags. Remove them from test builds. Profiling stripped binaries produces useless flame graphs.

**benchstat shows `~` (not significant)**
Run more iterations (`-count=20`) or increase the input size so the benchmark takes at least 1 second per iteration.

**sync.Pool objects escaped to heap**
`sync.Pool` requires that the objects stored are not referenced outside the Pool's `Get`/`Put` cycle. If you store a pointer and keep a reference, the pool entry still escapes.

**GOMEMLIMIT causes constant GC**
If you set `GOMEMLIMIT` too close to the actual live set, the runtime spends all its time in GC. Leave headroom: set it to 80–90% of the container limit, not 100%.

## 10. Best practices

1. **Profile before optimising.** Intuition about performance is usually wrong in Go.
2. **Compile regexp at package level.** `regexp.MustCompile` runs once at startup, not per call.
3. **Stream large files with `bufio.Scanner`.** Never `os.ReadFile` on files that may be large.
4. **Build strings with `strings.Builder`.** Avoid `+=` in loops; it allocates a new string on each iteration.
5. **Use benchstat for comparisons.** A single benchmark run can be noisy; 10–20 runs with benchstat gives statistical confidence.
6. **Set `GOMEMLIMIT` in containers.** Set it to ~90% of the container memory limit to prevent OOM kills.
7. **Keep the pprof server on a non-public port.** `127.0.0.1:6060` only, never `0.0.0.0`.

## 11. Knowledge check

> Answers are in `exercises/L15_answers.md`.

1. A CPU profile flame graph shows `regexp.Compile` consuming 60% of CPU. What is the most likely cause?
   - A) The regexp pattern is too complex
   - B) `regexp.Compile` is being called inside a hot loop instead of once at package level
   - C) The Go version is too old to use the optimised regexp engine
   - D) The input strings are too long for the regexp engine

2. `GOMEMLIMIT=400MiB` tells the Go runtime to:
   - A) Refuse to allocate more than 400 MiB and panic
   - B) Trigger GC aggressively to try to keep the heap under 400 MiB
   - C) Kill the process when memory exceeds 400 MiB
   - D) Reserve 400 MiB of virtual address space

3. You run `benchstat before.txt after.txt` and see `~ (p=0.21)` for your benchmark. What does this mean?
   - A) The improvement is 21%, which is statistically significant
   - B) The difference is not statistically significant; run more iterations
   - C) The benchmark is broken and produced invalid results
   - D) benchstat requires at least 100 runs to give meaningful results

4. You import `_ "net/http/pprof"` in a service. What does this do?
   - A) Enables the Go garbage collector's debug mode
   - B) Registers pprof HTTP handlers on the default mux at `/debug/pprof/`
   - C) Automatically collects and sends profiles to a remote server
   - D) Adds a `--profile` flag to the binary

5. `bufio.Scanner` versus `os.ReadFile` for a 2 GB log file:
   - A) They use the same amount of memory; the difference is only speed
   - B) `bufio.Scanner` reads one line at a time, using a small fixed buffer; `os.ReadFile` loads the entire file
   - C) `os.ReadFile` is faster because it uses a single syscall
   - D) `bufio.Scanner` is only useful for network connections, not files

6. Which `go test` flag collects a heap profile during a benchmark run?
   - A) `-cpuprofile heap.out`
   - B) `-memprofile mem.out`
   - C) `-heapprofile heap.out`
   - D) `-pprof heap`

7. Escape analysis (`-gcflags=-m`) shows a value "escapes to heap". This means:
   - A) The value is allocated on the stack and freed when the function returns
   - B) The value is allocated on the heap and managed by the garbage collector
   - C) The value is allocated in a goroutine's private memory
   - D) The value is never freed (a memory leak)

8. You set `GOGC=25` on a tool that processes a large log file. Compared to `GOGC=100`:
   - A) The GC runs less frequently, reducing CPU overhead
   - B) The GC runs more frequently, keeping the heap smaller at the cost of more CPU
   - C) The heap limit is set to 25 MB
   - D) The GC is disabled below 25 MB of heap usage

## 12. Practical assignment

**Task:** Add a CPU and heap profile collection to the log parser tool using `net/http/pprof` on `127.0.0.1:6061`. Write a benchmark for `ParseLine` that runs against a generated 10,000-line input, collect the CPU profile during the benchmark, and use `go tool pprof -list=ParseLine` to show annotated source for the hot function. Document the top three allocation sites.

**Acceptance criteria:**
- `go test -bench=BenchmarkParseLine -cpuprofile=cpu.out -count=10 ./logparser/` completes without error.
- `go tool pprof -top cpu.out` shows meaningful output (not all runtime functions).
- `go tool pprof -list=ParseLine cpu.out` shows annotated source with line-level allocation counts.
- A `profile-analysis.md` file documents the top three allocation sites and their cumulative percentage.

See `exercises/L15_hints.md` for hints and `exercises/L15_solution.md` for the reference solution.

## 13. Lesson summary

Go performance work follows a strict loop: measure first with benchmarks and profiles, identify the dominant cost, fix one thing, re-measure, then compare with benchstat before claiming an improvement. The most common Go tool performance bugs are regexp compiled inside a loop, `os.ReadFile` on large files (use `bufio.Scanner`), and string concatenation with `+=` (use `strings.Builder`). The pprof tool reads CPU, heap and alloc profiles from benchmarks or running services; flame graphs and `pprof -top` locate the hot code. Under container memory limits, `GOMEMLIMIT` is the right knob: set it to ~90% of the container limit to prevent OOM kills without disabling GC.

## 14. Further learning

- **go tool pprof documentation** (pkg.go.dev/runtime/pprof) — profile types and collection.
- **Profiling Go Programs** (Go blog, go.dev/blog/pprof) — official worked example with flame graphs.
- **benchstat** (pkg.go.dev/golang.org/x/perf/cmd/benchstat) — statistical benchmark comparison.
- **GOGC and GOMEMLIMIT** (pkg.go.dev/runtime) — tuning the Go garbage collector.
- **C08-L06** — benchmarks and the race detector, the testing foundation for this lesson.

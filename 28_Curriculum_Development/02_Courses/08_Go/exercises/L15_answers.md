# L15 Knowledge Check — Answers

| Q | Answer | Explanation |
|---|---|---|
| 1 | **B** | `regexp.Compile` is expensive. If it appears in a flame graph's hot path, it is being called per input item instead of once at package level. |
| 2 | **B** | `GOMEMLIMIT` is a soft limit that makes the GC try harder to stay under the limit; it does not kill the process or refuse allocations. |
| 3 | **B** | `~` means the difference is not statistically significant. Run more iterations (`-count=20`) or use longer input to reduce noise. |
| 4 | **B** | The blank import triggers `init()` in `net/http/pprof`, which registers handlers on `http.DefaultServeMux`. |
| 5 | **B** | `bufio.Scanner` processes one line at a time with a small fixed buffer. `os.ReadFile` loads the entire file into memory. |
| 6 | **B** | `-memprofile mem.out` writes a heap profile after the benchmark. `-cpuprofile` is for CPU profiles. |
| 7 | **B** | Escaping to heap means the garbage collector is responsible for freeing the value; it lives beyond the function's stack frame. |
| 8 | **B** | Lower `GOGC` = more frequent GC cycles = smaller heap at the cost of higher CPU usage for GC work. |

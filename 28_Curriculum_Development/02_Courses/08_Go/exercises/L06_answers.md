# L06 Knowledge Check — Answers

## Question 1
**Correct answer: B** — It marks the function so that failure messages point to the caller, not the helper.

Without `t.Helper()`, when a test fails inside an assert helper, the error message points to the line inside the helper (e.g., `assert.go:12`), which is useless. `t.Helper()` tells the testing framework to report the failure at the line that called the helper, which is where the actual test logic is.

## Question 2
**Correct answer: B** — Capture the response written by an HTTP handler without making a real network connection.

`httptest.NewRecorder()` returns an `httptest.ResponseRecorder` that implements `http.ResponseWriter`. You pass it to a handler function directly. After the call, `recorder.Code` has the HTTP status and `recorder.Body` has the response body — no TCP connection needed.

## Question 3
**Correct answer: B** — Instruments memory accesses and reports concurrent reads/writes without synchronisation.

`-race` compiles and runs with the race detector enabled. At runtime, every memory read and write is tracked. If two goroutines access the same address and at least one write is not protected by a synchronisation primitive (mutex, channel, atomic), the detector reports the race with the goroutine stacks.

## Question 4
**Correct answer: B** — The benchmark made 3 heap allocations per loop iteration.

`-benchmem` enables memory allocation reporting. `B/op` is bytes allocated per operation; `allocs/op` is the number of distinct heap allocation calls per iteration. Reducing allocations often matters more than raw CPU time because allocations trigger the garbage collector.

## Question 5
**Correct answer: B** — The test has a dependency on global state or the order of test execution.

`-shuffle=on` randomises test order. A test that passes when run first but fails when run after another test has a dependency on global state modified by the previous test. `-count=50` amplifies the chance of encountering the bad ordering.

## Question 6
**Correct answer: B** — testdata/fuzz/FuzzFunctionName/

When `go test` running in fuzz mode finds an input that causes a failure, it writes the input to `testdata/fuzz/<FuzzFunctionName>/`. On subsequent `go test` runs (even without `-fuzz`), these saved inputs are always run as regression tests, ensuring the bug stays fixed.

## Question 7
**Correct answer: B** — t.Errorf marks the test failed and continues; t.Fatalf marks it failed and stops immediately.

Use `t.Fatalf` when subsequent code would panic or produce misleading results if the first check fails (e.g., `t.Fatalf("parse: %v", err)` before using the parsed value). Use `t.Errorf` when you want to report all failures in one test run.

## Question 8
**Correct answer: B** — Protect all reads and writes to the map with a sync.RWMutex.

Go's built-in map is not safe for concurrent use. The standard fix is a `sync.RWMutex`: call `mu.Lock()` before writing and `mu.RLock()` before reading. Alternatively, use `sync.Map` for certain access patterns. `//go:norace` suppresses the detector report without fixing the actual race, which is incorrect.

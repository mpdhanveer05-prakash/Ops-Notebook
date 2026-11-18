# L10 Knowledge Check — Answers

## Question 1
**Correct answer: B** — A context cancelled after 5 seconds and a cancel function that must be called.

`context.WithTimeout` returns a derived context that is automatically cancelled after the duration, plus a cancel function. The cancel function must always be called (typically with `defer cancel()`) to free the timer resources even if the timeout fires first.

## Question 2
**Correct answer: B** — A channel that is closed when the context is cancelled or times out.

`ctx.Done()` returns a `<-chan struct{}` that is closed (not sent on) when the context is done. Using it in a `select` statement lets goroutines react to cancellation without polling.

## Question 3
**Correct answer: B** — It records a cause error retrievable with context.Cause(ctx).

`context.WithCancelCause` returns a cancel function that accepts an error: `cancelCause(err)`. The cause is retrievable with `context.Cause(ctx)`, which is distinct from `ctx.Err()` (which only returns `Canceled`). This is useful when you need to propagate the reason for cancellation to callers.

## Question 4
**Correct answer: B** — The copy contains a stale lock state; go vet warns about copylocks.

A `sync.Mutex` must not be copied after first use. Its internal state tracks whether it is locked. Copying a locked mutex gives the copy an incorrect locked state. `go vet` detects this via the `copylocks` analyser: `assignment copies lock value`.

## Question 5
**Correct answer: B** — 1 time; the other 9 goroutines block until f completes.

`sync.Once.Do` executes `f` exactly once, regardless of how many goroutines call it simultaneously. The other callers block until `f` returns, ensuring they see the result of the initialisation before proceeding. If `f` panics, `Once` considers it complete and future calls are no-ops.

## Question 6
**Correct answer: B** — 10 events per second with a burst of 5.

`rate.Every(100*time.Millisecond)` is equivalent to `rate.Limit(10)` (10 per second). The second argument `5` is the burst size — the maximum number of events that can happen at once before the rate limit kicks in.

## Question 7
**Correct answer: B** — Count goroutines before and after the operation; a significant increase is a leak.

`runtime.NumGoroutine()` returns the current goroutine count. Comparing before and after (with a small sleep to let goroutines start and exit) is the standard way to detect leaks in tests. The goleak package (github.com/uber-go/goleak) automates this.

## Question 8
**Correct answer: B** — When ctx.Done() is closed (timeout or explicit cancel).

`http.NewRequestWithContext` associates the context with the request. The HTTP client's transport monitors the context. When it is cancelled (by timeout or explicit cancel), the transport closes the connection and returns `context.Canceled` or `context.DeadlineExceeded` from `Do`.

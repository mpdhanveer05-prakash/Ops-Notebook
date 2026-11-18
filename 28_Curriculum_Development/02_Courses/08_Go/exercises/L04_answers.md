# L04 Knowledge Check — Answers

## Question 1
**Correct answer: B** — Preserves the error chain so errors.Is and errors.As can inspect it.

`%w` calls `fmt.Errorf` with a wrapped error. The resulting error value implements `Unwrap() error`, which returns the original `err`. `errors.Is` and `errors.As` traverse this chain. `%v` only embeds the error's message string — the chain is broken.

## Question 2
**Correct answer: B** — `errors.Is(err, ErrTimeout)`

`err == ErrTimeout` fails because `err` is a new error wrapping `ErrTimeout`, not the same pointer. `errors.Is` traverses the unwrap chain and returns true when it finds `ErrTimeout`. `errors.As` is for type assertions, not value comparisons. `err.Error() == "timeout"` fails because the message is "check: timeout".

## Question 3
**Correct answer: B** — The program terminates unless the caller uses recover() in a defer.

A panic unwinds the goroutine's stack, running deferred functions. If no deferred function calls `recover()`, the panic propagates to the top of the goroutine and terminates the program with a stack trace. `recover()` only works inside a deferred function.

## Question 4
**Correct answer: C** — WARN

A slow-but-successful query is unexpected and worth noting, but it did not fail and does not require immediate action. WARN is for "something unusual happened; monitor it." DEBUG is too low (too verbose). INFO is for expected events. ERROR is for failures requiring operator response.

## Question 5
**Correct answer: B** — true — the interface value holds a non-nil type descriptor even though the pointer is nil.

An interface value in Go has two components: a type pointer and a data pointer. `return p` where `p` is `*MyError(nil)` returns an interface where the type is `*MyError` (non-nil) and the data pointer is nil. The interface itself is not nil. This is the classic "nil interface trap." Always return `nil` untyped to return a nil interface.

## Question 6
**Correct answer: B** — Any error in the chain can be assigned to the type of target.

`errors.As` traverses the error chain (using `Unwrap`) looking for an error whose type matches the type of `*target`. When found, it assigns that error to `target` and returns true. It is a type-based search, not a value comparison or string match.

## Question 7
**Correct answer: B** — Only in main(), after a run() function returns, so deferred cleanup in run() executes.

`os.Exit` bypasses all deferred functions. If you call it inside a function that has a `defer f.Close()`, the file is not closed. The idiomatic pattern is to put all logic in `run() int` (or `run() error`), use defer inside `run`, and call `os.Exit(run())` in `main`.

## Question 8
**Correct answer: B** — Use logger.With("service", name) to create a new logger with the attribute pre-set.

`slog.Logger.With` returns a new Logger that always includes the given attributes. This avoids repeating them in every call. The returned logger should be assigned to a package-level or struct-level variable and used for all subsequent logging.

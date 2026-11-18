# L09 Knowledge Check — Answers

## Question 1
**Correct answer: C** — The number of logical CPUs (container-aware since Go 1.25).

`runtime.GOMAXPROCS(0)` returns the current setting, which defaults to `runtime.NumCPU()`. Since Go 1.25, the runtime reads cgroup CPU quotas so a container limited to 2 CPUs gets GOMAXPROCS=2, not the host's 64. Earlier versions required the `automaxprocs` library to achieve this.

## Question 2
**Correct answer: C** — The send blocks until a receiver is ready.

An unbuffered channel has no capacity. A send on an unbuffered channel blocks the sending goroutine until another goroutine performs a matching receive. This is the synchronisation mechanism: both goroutines meet at the channel.

## Question 3
**Correct answer: B** — At most 20 goroutines in the group run concurrently.

`errgroup.SetLimit(N)` limits the number of goroutines that the group starts concurrently. If you call `g.Go` when 20 are already running, it blocks until one finishes. This bounds resource usage without managing a channel or semaphore manually.

## Question 4
**Correct answer: C** — Only the sender should close a channel; sending to a closed channel panics.

Receiving from a closed channel is always safe: it drains buffered values and then returns zero values with `ok=false`. Sending to a closed channel causes a panic. Since multiple goroutines may send to a channel, only the goroutine that owns the channel (the one that knows all sends are complete) should close it.

## Question 5
**Correct answer: C** — One is chosen at random.

When multiple `select` cases are ready simultaneously, Go picks one at random. This is intentional: it prevents systematic starvation of one channel and makes the program more fair under load.

## Question 6
**Correct answer: B** — The goroutine parks and releases the OS thread for other goroutines.

Go's runtime uses non-blocking I/O and netpoll internally. When a goroutine makes a network call, the runtime parks it (suspends without blocking an OS thread) and runs another goroutine on the same thread. This is why a Go HTTP server can handle thousands of concurrent connections with a small number of OS threads.

## Question 7
**Correct answer: C** — Drains remaining values, then exits the loop.

`for v := range ch` iterates until the channel is closed and empty. If there are buffered values, they are all received before the loop exits. If the channel is already closed and empty, the loop exits immediately.

## Question 8
**Correct answer: B** — Before the goroutine is started, in the launching goroutine.

`wg.Add(1)` must be called before `go func()` returns. If you call `Add` inside the goroutine, the calling goroutine might reach `wg.Wait()` before the new goroutine increments the counter, causing `Wait` to return early. Always call `Add` in the same goroutine that calls `go`.

# C05-L19 Concurrency for operations tasks: knowledge check answers

1. **c) `ProcessPoolExecutor` with one file per task.** Parsing in a pure-Python loop is CPU-bound, and the GIL prevents threads (a) from running Python code on several cores; `asyncio` (b) is also single-threaded and helps only while tasks wait. Processes each have their own interpreter and GIL, so eight workers can use eight cores. One file per task makes the work chunks coarse enough to outweigh the cost of starting workers and sending results. A bigger timeout (d) changes nothing about CPU time. (Measured in the lesson: 4 CPU-bound jobs took 4.19 s in a loop, 7.16 s in 4 threads and 1.88 s in 4 processes.)

2. **A health check waits; a parser computes.** While a thread waits for a network answer it releases the GIL, so other threads can send their own requests and many checks overlap; the wall time drops towards total work divided by the number of workers. A log parser is running Python bytecode all the time, and the GIL allows only one thread to do that at once, so the threads take turns on one core, and the switching adds overhead (7.16 s against 4.19 s in the demonstration). Separate processes have separate GILs and can use several cores.

3. **Sequential: 37 s; best case about 2 s.** The 116 normal endpoints take 116 x 0.25 = 29 s and the 4 hung ones 4 x 2 = 8 s, together 37 s. With a cap of 30 the total work divided by 30 is about 1.2 s, but no run can finish before its slowest task: a hung endpoint takes 2 s whatever you do. So the best possible time is about 2 s (assuming that the four hung requests start in the first wave, that nothing else limits throughput, and ignoring connection overhead). The cap of 30 is not the limit; the timeout is.

4. **`as_completed(..., timeout=)` only limits how long *you wait*; it does not cancel running threads.** A running thread cannot be interrupted from outside, so the tasks continue, and when the program leaves a `with ThreadPoolExecutor` block it waits for them to finish. The correct place for the real timeout is inside the task: an HTTP client timeout (`httpx.Timeout`), `subprocess.run(..., timeout=)` or a socket timeout, so the task itself gives up. The executor-level timeout is a safety net, not a control.

5. **Per-future error handling.**

   ```python
   from concurrent.futures import ThreadPoolExecutor, as_completed

   results = []
   with ThreadPoolExecutor(max_workers=20) as pool:
       futures = {pool.submit(check, host): host for host in hosts}
       for fut in as_completed(futures):
           host = futures[fut]
           try:
               results.append((host, fut.result()))
           except Exception as exc:
               results.append((host, f"error: {exc.__class__.__name__}: {exc}"))
   results.sort()
   ```

   `submit` keeps a future per host; `.result()` re-raises the task's exception inside the `try`, so a failure becomes a result and the loop continues. Using `pool.map` would raise the first exception when iterating and lose the rest.

6. **A blocking `requests.get` freezes the event loop.** While one coroutine is inside it, no other coroutine can run, so the "concurrent" checks happen one at a time and the semaphore is irrelevant. Fix 1: use an async client (`httpx.AsyncClient`) and `await client.get(url)`. Fix 2: keep the blocking library but run it in a worker thread: `await asyncio.to_thread(requests.get, url, timeout=5)` (the thread pool then limits the concurrency, so keep the semaphore too).

7. **Semaphore and httpx settings.**

   ```python
   import asyncio, httpx

   async def main(urls):
       sem = asyncio.Semaphore(20)
       limits = httpx.Limits(max_connections=20, max_keepalive_connections=20)
       async with httpx.AsyncClient(timeout=httpx.Timeout(1.0), limits=limits) as client:
           async def one(url):
               async with sem:
                   try:
                       return url, (await client.get(url)).status_code
                   except httpx.HTTPError as exc:
                       return url, exc.__class__.__name__
           async with asyncio.TaskGroup() as tg:
               tasks = [tg.create_task(one(u)) for u in urls]
       return [t.result() for t in tasks]
   ```

   The semaphore limits how many tasks are inside the request block; the client's `Limits` caps the connection pool; `Timeout(1.0)` gives each phase one second. Exceptions are caught inside `one`, so one failure cannot cancel the group.

8. **A concurrency cap (8) and a rate limit (10 starts per second).** The cap bounds how many requests are in flight; the rate limit bounds how many start each second. One is not enough: with only a cap of 8, fast responses (5 ms each) would let 8 workers issue about 1,600 requests per second; with only a rate limit of 10 per second, slow responses (several seconds each) could pile up dozens of requests in flight. Together they respect both limits.

9. **The exception escaped the task, so the `TaskGroup` cancelled all the others.** A `TaskGroup` is all-or-nothing: the first unhandled exception cancels the siblings and the group raises an `ExceptionGroup`. For a fleet check, catch exceptions inside the per-host coroutine and return a result such as `{"host": h, "ok": False, "reason": "timeout"}`; or use `asyncio.gather(*coros, return_exceptions=True)`, which returns exceptions as values and lets the other tasks finish.

10. **A useful summary contains:** (a) the counts (total, ok, failed, for example "182 of 200 healthy, 18 failed"); (b) the list of failed items with a stable reason each (`http 503`, `timeout`) so the operator can act; (c) the wall time and the settings used (concurrency, timeout), plus an ordering that is stable (sorted by host). Exit code convention: 0 when everything succeeded, 1 for partial failure (the check ran and found problems), and a different non-zero code (2 or 3, as in C05-L15) when the tool could not run at all.

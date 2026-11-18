# L11 Knowledge Check — Answers

| Q | Answer | Explanation |
|---|---|---|
| 1 | **B** | The zero-value `http.Client` has `Timeout: 0`, which means no timeout — the request waits forever. |
| 2 | **B** | Unclosed or unread response bodies prevent the TCP connection returning to the pool, leaking file descriptors. |
| 3 | **B** | A single package-level `&http.Client{Timeout: ..., Transport: &http.Transport{...}}` is the correct pattern. |
| 4 | **B** | `select` with `time.After` and `ctx.Done()` respects cancellation during the backoff delay. |
| 5 | **B** | `ResponseHeaderTimeout` is the time from finishing the request write until the first response header byte arrives. |
| 6 | **C** | Only retry POST when the API documentation explicitly guarantees idempotency; otherwise never retry POST. |
| 7 | **B** | `net/http/httptrace` provides timing hooks for DNS, dial, TLS handshake and first response byte. |
| 8 | **B** | `io.Copy(io.Discard, resp.Body)` reads the full body into nowhere, allowing the connection pool to reuse the TCP connection. |

# C07-L10 REST APIs and web requests: knowledge check answers

1. Choose `Invoke-WebRequest` when you need something other than the parsed body: (a) the **status code** on success, (b) a **response header**, such as `Link` for the next page, `Retry-After`, or the rate-limit counters, (c) the raw text or bytes (for example to check the encoding or to save a file), (d) to parse the JSON yourself after checking the status. Use `Invoke-RestMethod` when you only want the data.

2. Without `-ContentType`, PowerShell sends the string body as `application/x-www-form-urlencoded`, and the API accepts only JSON, so it answers 415 Unsupported Media Type. Fix: `-ContentType 'application/json'`. Credit also building the body with `ConvertTo-Json -Depth` instead of string concatenation. (The lab's mock returns exactly this 415; seen on Windows PowerShell 5.1.)

3. `$headers = @{ Authorization = "Bearer $token" }`. The value must be the word `Bearer`, a space, then the token; `@{ Authorization = $token }` sends just the token with no scheme, so the server does not recognise it as a bearer credential and answers 401.

4. In both versions: `[int]$_.Exception.Response.StatusCode` inside the `catch` (check that `$_.Exception.Response` is not `$null`, which means there was no HTTP answer, for example a refused connection). In 5.1 the exception is a `WebException` and you read the error body from `Response.GetResponseStream()`; in 7 it is an `HttpResponseException` and the body is in `$_.ErrorDetails.Message`. `-SkipHttpErrorCheck` and `-StatusCodeVariable` exist only in PowerShell 7: the first stops the cmdlet throwing on 4xx and 5xx, the second stores the status code in a variable so you can test it yourself.

5. Page numbers (`?page=2`, with `pages` or `total` in the body, and often `next_page`), cursors (an opaque `next_cursor` you send back), and `Link` headers with `rel="next"` (GitHub; `-FollowRelLink` in 7, regex parsing in 5.1). The loop: fetch a page, append the items, take the next page or cursor from the response, repeat until there is none; use a hard page limit; and compare the number collected (212) with the API's `total` and fail if they differ. Reading only page 1 gave 30 items; the total check (30 versus 212) would have failed the script loudly.

6. (1) Retry only transient failures: 429, 503, timeouts and connection errors (perhaps 500, 502, 504); never 400, 401, 403, 404 or 415. (2) Honour `Retry-After`: wait 5 seconds, within a cap such as 30. (3) Without the header, use exponential backoff (1, 2, 4 seconds), ideally with jitter. (4) Limit the attempts (3 or 4) and then fail with the URL, status and attempt count. (5) Retry safe requests (`GET`); a `POST` may already have created the record before the failure, so retry it only on 429 or 503 (the server did nothing) or when the API supports an idempotency key. Credit mentioning being a polite client and logging each retry.

7. Fault 1: the header is `@{ Authorization = $Token }`; it needs `"Bearer $Token"`. Fault 2: `-ErrorAction SilentlyContinue` hides the 401, `$resp` is `$null`, and the script goes on to write an empty report. Fix: send the right header, use `-ErrorAction Stop`, catch the error, throw a clear message on 401 and exit non-zero. Credit adding a check that the count equals the API's total, which would turn "Orders: 0" into a failure even if the 401 were missed.

8. Skipping validation removes the protection against someone intercepting or impersonating the server, so a bearer token or data sent over the connection could be read or altered; in 5.1 the global callback also affects every other connection in the session. Instead find out why validation fails (expired certificate, wrong host name, a private CA the machine does not trust, a TLS-inspecting proxy) and fix that: renew the certificate, correct the name, or import the CA certificate into the trust store.

9. `ConvertTo-Json` stops at depth 2 by default, so the array inside each order (`lines`) was flattened to an empty or string value with no error in Windows PowerShell 5.1 (a warning in 7). Fix: `ConvertTo-Json -Depth 10`. Prove it by reading the file back (`Get-Content -Raw | ConvertFrom-Json`) and checking a deep property such as `orders[0].lines[0].product.sku`, which the lab's `check.ps1` does.

10. For example:
    ```powershell
    catch {
        $resp   = $_.Exception.Response
        $status = if ($resp) { [int]$resp.StatusCode } else { 0 }
        $retry  = ($status -in 429, 503) -or ($status -eq 0)
        if (-not $retry -or $attempt -ge $MaxAttempts) { throw "HTTP $status from ${Uri}: $($_.Exception.Message)" }
        Start-Sleep -Seconds ([math]::Pow(2, $attempt - 1))
    }
    ```
    Credit: the null check on `Response`, status 0 for "no answer", an attempt limit, no retry of 4xx, and `${Uri}` written with braces before a colon.

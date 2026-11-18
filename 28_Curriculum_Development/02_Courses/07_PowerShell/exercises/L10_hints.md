# C07-L10 REST APIs and web requests: assignment hints

These hints cover the practical assignment (`Test-BrewApi.ps1`) and, at the end, the lab. Open one at a time, only after a real attempt.

<details>
<summary>Hint 1: the helper's contract</summary>

The helper takes a path, method, headers, body and content type and returns an object with `Status` (an integer) and `Text`. On success use `Invoke-WebRequest ... -UseBasicParsing -ErrorAction Stop` and return `[int]$r.StatusCode`. Splat the parameters in a hashtable (`@p`) so optional ones (`Body`, `ContentType`) are added only when given.
</details>

<details>
<summary>Hint 2: failed calls still have a status</summary>

In the `catch`, `$_.Exception.Response` is the HTTP response for 4xx and 5xx. Return `[int]$resp.StatusCode` from it. If `$resp` is `$null` there was no HTTP answer (connection refused or timeout); use `throw` (with no argument) to let that error surface instead of pretending it was a status.
</details>

<details>
<summary>Hint 3: the error body</summary>

On PowerShell 7 the body is in `$_.ErrorDetails.Message`. On Windows PowerShell 5.1 `ErrorDetails.Message` is empty and you read the stream: `$sr = New-Object System.IO.StreamReader($resp.GetResponseStream()); $sr.ReadToEnd()`. A test `$resp -is [System.Net.HttpWebResponse]` tells the two apart. The body is optional for the assignment; the status code is what you compare.
</details>

<details>
<summary>Hint 4: the cases as data</summary>

Keep the six cases in an array of hashtables (`Name`, `Expect`, and the arguments for the helper) and loop over them. Call the helper with splatting: `$a = $c.Args; Invoke-ApiRaw @a`. Build the result objects with `[pscustomobject]@{ Check = ...; Expected = ...; Actual = ...; Result = ... }` and show them with `Format-Table -AutoSize`.
</details>

<details>
<summary>Hint 5: the three tricky requests</summary>

The 415 case: send a valid JSON string as `-Body` but do not pass `-ContentType`. The 400 case: send `-ContentType 'application/json'` and a body with `"sku":"NOPE"`. The 201 case: a valid body with the content type. The valid body is `{"customer":"contract-test","lines":[{"sku":"MILK-OAT-1L","qty":1}]}`.
</details>

<details>
<summary>Hint 6: exit code and the token</summary>

Count the FAIL rows with `@($results | Where-Object Result -eq 'FAIL').Count`, print the summary, and `exit 1` when it is not zero. To test the exit code run the script in a child process (`powershell -NoProfile -File .\Test-BrewApi.ps1`) and read `$LASTEXITCODE`. Do not print `$Token` or the headers anywhere. Note that each valid POST adds an order, so counts in the mock grow; `POST /_reset` puts it back.
</details>

## Lab hints (C07-LAB10)

<details>
<summary>Lab hint 1: find the faults one at a time</summary>

After `setup.ps1`, run the script, then read `GET http://127.0.0.1:18780/_log` (no token needed): `foreach ($e in (Invoke-RestMethod http://127.0.0.1:18780/_log)) { $e }`. You will see a single request with status 401 and `bearer` false. Fix that, call `POST /_reset`, run again, read the log again. Repeat for every symptom.
</details>

<details>
<summary>Lab hint 2: the first fault</summary>

Look at the `$headers` line and at the `-ErrorAction` on the request. The header must be `"Bearer $Token"`. With `-ErrorAction Stop`, add a `try`/`catch` that throws a message containing `401` when the status is 401.
</details>

<details>
<summary>Lab hint 3: the page loop</summary>

The response has `next_page`, which is `$null` on the last page. Wrap the request in `do { ... $page = $r.next_page } while ($page)`, collect items in a `List[object]` and compare `$all.Count` with `$r.total`. Add a counter that stops the loop at 1000 pages.
</details>

<details>
<summary>Lab hint 4: the 429 and the depth</summary>

For the 429, catch the error, read `[int]$_.Exception.Response.StatusCode`, and if it is 429 wait for the `Retry-After` header (5.1: `$_.Exception.Response.Headers['Retry-After']`) or a doubling delay, then try the same page again, up to 4 attempts. Never retry the 401. For the depth, add `-Depth 10` to `ConvertTo-Json` and read the file back to check `orders[0].lines[0].product.sku`.
</details>

<details>
<summary>Lab hint 5: New-TestOrders.ps1</summary>

Build each body with `@{ customer = '...'; lines = @(@{ sku = '...'; qty = 2 }) } | ConvertTo-Json -Depth 5 -Compress`, send it with `-Method Post -Headers $headers -ContentType 'application/json' -Body $body`, and print the new order's `id`. Known SKUs are `BEAN-ETH-1KG`, `BEAN-COL-1KG`, `MILK-OAT-1L` and `CUP-12OZ-50`. Place three orders; `check.ps1` counts them in the request log.
</details>

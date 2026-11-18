# C07-LAB10 The daily orders report is empty

> Lesson: [C07-L10 REST APIs and web requests](../../lessons/L10_REST_APIs_And_Web_Requests.md) · Tier: `local` (mock API) · Cost: free · Troubleshooting scenario (starts broken) · About 120 minutes · Status: draft

## Objective

Write a script that places test orders on the Brewbase orders-api, then debug a daily report script that exits successfully but reports "Orders: 0" and, once partly fixed, partial or damaged data. Fix four faults (an unhandled 401, a missed second page, a JSON depth truncation and a 429 without retry) and prove every fix from the API's own request log.

## Environment and cost

Windows with Windows PowerShell 5.1 or PowerShell 7. No internet, accounts or paid services. `setup.ps1` starts a hidden PowerShell process that runs a **mock orders-api** on `127.0.0.1:18780` (loopback only, no admin rights). The real orders-api from the Compose stack (C12) can be used instead as a manual variant; the mock makes the lab runnable anywhere. Everything lives in `%TEMP%\c07-lab10` and is removed by `cleanup.ps1`, which also stops the mock.

The mock's token, `lab-token-not-a-secret`, is a fixed lab value. Never put a real token in a lab or a script.

## Prerequisites

C07-L10 read, in particular sections 4.3 to 4.5 and 7.

## Tools and versions

Windows PowerShell 5.1 or PowerShell 7. Authored and run on Windows PowerShell 5.1.26100; not run on PowerShell 7 (the retry function has a branch for PowerShell 7's header type that was not exercised).

## What you will build

```text
%TEMP%\c07-lab10\
  MockOrdersApi.ps1    the mock server (do not edit)
  Get-DailyReport.ps1  the broken report script (setup installs it; you fix it)
  New-TestOrders.ps1   you write this one
  out\                 report.json and summary.txt written by the report script
```

The mock answers:

| Request | Answer |
|---|---|
| `GET /orders?page=N&limit=M` | needs `Authorization: Bearer lab-token-not-a-secret`; `{page, pages, total, next_page, items[]}`; the **first** request for page 2 after a reset gets `429` with `Retry-After: 1` |
| `GET /orders/{id}` | one order or 404 |
| `POST /orders` | needs the bearer token and `Content-Type: application/json` (else 415); 201 with the new order; 400 for an invalid order |
| `GET /_log` | the request log: method, path, query, status, whether a valid bearer token was sent (no token needed) |
| `POST /_reset` | back to the 9 seeded orders and an empty log (no token needed) |

Seeded data: 9 orders (`ORD-2001` to `ORD-2009`), 4 per page, so 3 pages; each order has `lines[]` and each line a nested `product` object.

## Steps

1. **Set up.** From the lab folder:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   $env:BREWBASE_TOKEN = 'lab-token-not-a-secret'
   ```

2. **Place test orders.** Write `%TEMP%\c07-lab10\New-TestOrders.ps1` with parameters `-BaseUrl` (default `http://127.0.0.1:18780`) and `-Token` (default `$env:BREWBASE_TOKEN`). It must place three orders (for example one with one line and one with two), each built from a hashtable with `ConvertTo-Json -Depth 5`, sent with `-Method Post`, the bearer header and `-ContentType 'application/json'`, print each new order id, and exit non-zero with the status if a request fails. Valid SKUs: `BEAN-ETH-1KG`, `BEAN-COL-1KG`, `MILK-OAT-1L`, `CUP-12OZ-50`. Try it once without `-ContentType` to see the 415.

3. **See the symptom.** Reset the API and run the broken report:

   ```powershell
   cd $env:TEMP\c07-lab10
   Invoke-RestMethod http://127.0.0.1:18780/_reset -Method Post | Out-Null
   .\Get-DailyReport.ps1 -OutDir .\out
   Get-Content .\out\summary.txt
   foreach ($e in (Invoke-RestMethod http://127.0.0.1:18780/_log)) { $e }
   ```

   Expected: a red 401 error, then `Report written.`, a summary of `Orders: 0`, and a log with one `GET /orders` answered 401 with `bearer` false. (Use `foreach` to list the log: Windows PowerShell 5.1 returns the JSON array as one object.)

4. **Fix the faults one at a time**, resetting the API and re-reading the log after each:
   - **401:** the `Authorization` header is missing `Bearer `, and `-ErrorAction SilentlyContinue` hides the failure. Send the correct header, stop on errors, and make a 401 fail the script with a message that says 401 and does not retry.
   - **Second page:** after fixing the first fault the summary says `Orders: 4`. Loop over `next_page` until it is empty, with a page limit, and throw if the count collected differs from `total`.
   - **429:** with the loop in place, page 2 now gets rate-limited. Retry 429 and 503 up to four attempts, waiting `Retry-After` seconds (capped at 30) or 1, 2, 4 seconds. Never retry a 401 or other 4xx.
   - **Depth:** open `report.json`. The `lines` of every order are `""`. Add `-Depth 10` to `ConvertTo-Json`, and add a read-back check that `orders[0].lines[0].product.sku` survived.

5. **Check my work:**

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
   ```

   Expected: `All checks passed.` If you are stuck, `solution.ps1` installs the reference scripts; compare them with yours.

## Validation

`check.ps1` resets the mock before each scenario, runs your scripts in child processes and reads the request log:

| Scenario | Must happen |
|---|---|
| Report, right token | exit 0; `Orders: 9`, `Revenue: 354.60` and the units per SKU in `summary.txt`; `report.json` has 9 orders with `lines[0].product.sku` intact |
| Request log | every request carried the valid bearer token; pages 1, 2 and 3 were fetched with status 200; the single 429 was followed by a 200 for page 2; at most 6 requests in total |
| Report, wrong token | non-zero exit; the message contains `401`; the log shows exactly one 401 (no retry) |
| `New-TestOrders.ps1` | exists; exit 0; three POSTs, all 201 with a bearer token; the API then holds 12 orders; the report afterwards says `Orders: 12` |

It prints one `PASS` or `FAIL` line per check and exits 1 if any fail. It fails after setup (9 FAIL lines) and passes after `solution.ps1` (17 PASS lines).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL the mock orders-api is not running` | `setup.ps1` was not run, or the port is in use | Run `setup.ps1`; set `LAB_PORT` to another port for both setup and check |
| `Unable to connect to the remote server` | Mock stopped | Re-run `setup.ps1` (run `cleanup.ps1` first if a stale `mock.pid` remains) |
| Still 401 after your fix | Token not set in the session | `$env:BREWBASE_TOKEN = 'lab-token-not-a-secret'` or pass `-Token` |
| 415 on POST | Missing `-ContentType 'application/json'` | Add it |
| Page 2 never gets a 429 on the second run | The mock limits only the first page-2 request after a reset, so a repeat run without a reset sees none | `POST /_reset` between runs |
| `check.ps1` says the 429 was not retried | The script waited but did not repeat the same page | Retry the **same** URL |
| `.Count` of the log is 1 | 5.1 returns the JSON array as one object | `foreach ($e in $log) { $e }` |
| `cleanup.ps1` cannot delete the folder | Your console is inside it | `cd $env:TEMP` first |

## Cleanup

```powershell
cd $env:TEMP
powershell.exe -NoProfile -ExecutionPolicy Bypass -File <path-to-lab>\cleanup.ps1
```

Stops the mock server and deletes `%TEMP%\c07-lab10`.

## Stretch goals

- Add jitter to the backoff and make the number of attempts a parameter.
- Add an `-Since` parameter and make the script send it as a query filter instead of filtering locally.
- Write a Pester 5 test for the retry function with a mocked `Invoke-RestMethod` (preview of L13).
- Run the scripts against the real orders-api from the C12 Compose stack and note what differs.

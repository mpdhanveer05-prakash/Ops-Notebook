# C07-L04 Build a server inventory object model: reference solution and marking notes

`labs/LAB04_Build_A_Server_Inventory_Object_Model/solution.ps1` writes the reference `inventory.ps1`. It was run on Windows PowerShell 5.1: the empty starter fails (the function returns nothing), and the reference solution makes `check.ps1` print PASS for all 18 checks. It has not been run on PowerShell 7 or Linux.

## Expected results on `servers.txt`

| Item | Expected |
|---|---|
| Valid servers (7), in order | `db01` (2024-06-30), `build01` (2025-09-09), `api01`, `api02` (2025-11-15), `web01`, `web02` (2026-03-02), `monitor01` (2026-05-05) |
| Invalid lines (6) | line 7 `cache01` (address `10.0.6.300`); line 9 `queue01` (version `7.x` **and** commissioned `2026-02-30`); line 10 `worker01` (commissioned `2026-13-01`); line 13 `edge01` (address `10.1`); line 14 `rogue01` (role `toaster`); line 15 (no separators: wrong field count, no name) |
| Older than 7.6 | `api01`, `api02` (7.4.22) and `db01` (5.1.26100.9711): 3 servers |
| `Index['db01'].Version.Major` | 5 |
| `monitor01` address | IPv6 (`::1`, `InterNetworkV6`) |

## Reference design (summary)

- Read with `Get-Content -LiteralPath`; count lines; skip blank and `#` lines; `-split '\|'` and trim; five fields or invalid with reason `fields: ...`.
- Per line a `[System.Collections.Generic.List[string]]` of problems; `TryParse` for the address (after the four-parts rule), `[version]::TryParse`, `TryParseExact` with `InvariantCulture`, `-notin` for the role.
- Valid records are `[pscustomobject]` with typed properties, added to a `List[object]`; invalid ones carry `LineNumber`, `Name`, `Line`, `Reason`.
- `Sort-Object -Property Commissioned, Name`; an `[ordered]` index filled in sorted order; one `[pscustomobject]` returned.

Alternative designs are acceptable if the checker passes and the rules in the requirements hold: for instance `switch -Regex` to split, or a helper function per field.

## Model `notes.md`

> A plain cast `[ipaddress]'10.1'` succeeds and returns `10.0.0.1`, because .NET accepts the short form. For this data an address must have four parts or be IPv6, so the script checks the parts first and then uses `TryParse`. A cast only answers "can .NET read this text?", not "does this value satisfy my rule?". For culture: `Format-Table` printed a date as `30-06-2024 00:00:00` on my machine, a different culture would print it differently, so reports use `ToString('yyyy-MM-dd')`. `[int]` casts also round halves to even numbers, which matters if I ever convert quantities.

## Marking notes

| Requirement | Evidence | Typical shortfall |
|---|---|---|
| 1. One result object with three properties | `check.ps1` first check | Returns an array or several objects because of stray output |
| 2. Typed properties | `-is` checks | `Version` kept as string |
| 3. Sorting and ordered index | Order check; `GetType().Name` is `OrderedDictionary` | Plain hashtable; only sorted by name |
| 4. All problems reported | `queue01` mentions version and commissioned | Reject at the first failure |
| 5. Validation approach | Read the code: `TryParse`, parts check, `-in` | try/catch around casts; `10.1` accepted |
| 6. No `+=`, `$null` on the left | Style checks and review | `$result += ...`; `$x -eq $null` |
| 8. Note | Explains the `10.1` case and culture | Only restates the lesson |

A submission that returns the right counts by hard-coding names, or that uses `try/catch` around casts and accepts `10.1`, fails requirement 5 even if it passes most checks.

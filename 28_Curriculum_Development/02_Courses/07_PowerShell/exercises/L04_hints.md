# C07-L04 Build a server inventory object model: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: reading the lines</summary>

`foreach ($line in Get-Content -LiteralPath $Path)` with a counter `$lineNumber++` gives you line numbers. Trim the line; skip it if it is empty or starts with `#`. Split on `'\|'` (the bar is special in a regular expression, so escape it) and trim each field: `@($text -split '\|' | ForEach-Object { $_.Trim() })`. Wrap in `@()` so `.Count` is always valid.
</details>

<details>
<summary>Hint 2: five fields or not</summary>

If `$fields.Count -ne 5`, add an invalid record with `Name = $null`, the line text and a `Reason` that starts with the word `fields`, then `continue` to the next line. Otherwise unpack with `$name, $address, $versionText, $dateText, $role = $fields`.
</details>

<details>
<summary>Hint 3: validating each field with TryParse</summary>

Create `$problems = [System.Collections.Generic.List[string]]::new()` for every line. Address: it must contain `:` or split into exactly 4 parts on `.`, **and** `[ipaddress]::TryParse($address, [ref]$ip)` must be true. Version: `[version]::TryParse($versionText, [ref]$version)`. Date: `[datetime]::TryParseExact($dateText, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$date)`; declare `$date = [datetime]::MinValue` first. Role: `$role -notin $roles`. Add one message per failed check, using the words `address`, `version`, `commissioned` and `role` in the message.
</details>

<details>
<summary>Hint 4: building the records</summary>

When `$problems.Count -eq 0`, add `[pscustomobject]@{ Name = [string]$name; Address = [ipaddress]$ip; Version = [version]$version; Commissioned = [datetime]$date; Role = [string]$role }` to a `[System.Collections.Generic.List[object]]`. Otherwise add an invalid record with `LineNumber`, `Name`, `Line` and `Reason = ($problems -join '; ')`, then `continue`.
</details>

<details>
<summary>Hint 5: sorting, index and return</summary>

`$sorted = @($valid | Sort-Object -Property Commissioned, Name)`. `$index = [ordered]@{}` then `foreach ($s in $sorted) { $index[$s.Name] = $s }`. The last line of the function is `[pscustomobject]@{ Servers = $sorted; Invalid = @($invalid); Index = $index }`. Do not use `return` inside the foreach loop, and do not let stray output (such as the result of `.Add()` on an ArrayList, which returns an index) pollute the function's output.
</details>

<details>
<summary>Hint 6: a check says Index is not an [ordered] dictionary</summary>

`@{}` creates a plain hashtable; use `[ordered]@{}`. Check with `$inv.Index.GetType().Name`: it must say `OrderedDictionary`. Also make sure you add to it in the sorted order.
</details>

<details>
<summary>Hint 7: the note</summary>

Quote `[ipaddress]'10.1'` and its result `10.0.0.1`, and say that a cast reports only "can .NET read this?", while your data rule is "is this a full address?". For culture: `Format-Table` printed the date as `30-06-2024 00:00:00` on one machine; another culture prints it differently, so the script formats with `ToString('yyyy-MM-dd')`.
</details>

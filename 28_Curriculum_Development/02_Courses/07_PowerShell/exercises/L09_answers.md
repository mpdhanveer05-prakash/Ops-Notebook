# C07-L09 Structured data and text: knowledge check answers

1. The order is `100`, `20`, `9`. `Import-Csv` returns every value as a string, so `Sort-Object` compares text character by character: `'1'` sorts before `'2'`, which sorts before `'9'`. Fix: cast while sorting, `Sort-Object { [int]$_.qty }`, or cast once when reading the file with a calculated property or `ForEach-Object`. (Verified on Windows PowerShell 5.1.) Credit the "convert at the edge" idea.

2. `ConvertTo-Json` only descends 2 levels by default (`-Depth 2`). Anything deeper is flattened to its string form, `@{email=a@b.example}`, without an error. Windows PowerShell 5.1 does this silently; PowerShell 7 prints a warning but still truncates. Fix: `ConvertTo-Json -Depth 10` (or as deep as the data goes, maximum 100) and test the round trip by reading the file back and checking a deep value.

3. In 5.1: `Export-Csv -NoTypeInformation` exists and is needed; `ConvertFrom-String` exists (and is not in 7). `ConvertFrom-Json -AsHashtable` does not exist in 5.1 (PowerShell 6 and later only). `ConvertFrom-Yaml` exists in neither version; it comes from the powershell-yaml module. For a script that must run on both: keep `[pscustomobject]` access instead of `-AsHashtable`, always write `-NoTypeInformation`, avoid `ConvertFrom-String`, and install and import the YAML module explicitly if you need YAML (or declare `#Requires -Version 7` if you really need 7-only features).

4. For example:
   ```powershell
   $s = 'reservation failed order=ORD-1004 sku=BEAN-COL-1KG requested=5'
   if ($s -match 'order=(?<order>\S+) .*requested=(?<req>\d+)') {
       $order = $Matches.order
       $qty   = [int]$Matches.req
   }
   ```
   Credit: named groups, `\d+` for the number, a cast to `[int]` because captures are strings, and `-match` used on a single string.

5. Likely causes: (a) the pattern does not anchor on `WARN` or `reservation failed`, so it also matches the two `INFO reservation ok` lines (confirm with `Select-String -Pattern 'WARN'`, which returns 4, and by printing the matching lines); (b) `[regex]::Matches` on the whole file counts `sku=` occurrences in INFO lines, or a line matches twice because the pattern is unanchored (confirm by printing `.Value` of every match); (c) the same failure was counted from two files or read twice. The common lesson: anchor on a distinctive word and compare the count with a number you can see.

6. `-Property Sku` compares only the SKU, so it finds which SKUs exist on one side only. `-Property Sku, Qty` compares the pair, so it reports every row whose SKU or quantity is not identical on both sides. `<=` means the object exists only in the reference (first) collection; `=>` only in the difference (second). A SKU whose quantity changed is a different `(Sku, Qty)` pair on each side, so it appears once as `<=` with the old value and once as `=>` with the new one.

7. YAML has a long, intricate specification and there is no YAML parser in the .NET base library, so PowerShell ships no YAML cmdlets; the community module powershell-yaml (a wrapper around YamlDotNet) provides `ConvertFrom-Yaml` and `ConvertTo-Yaml`. Two precautions (any two): pin the version you tested with `-RequiredVersion`; review the module and its publisher before installing, since it runs with your permissions; round-trip and diff a file to catch type changes (values such as `no` or `1.10`); install it explicitly in CI rather than assuming it is present.

8. XPath: `//item[@incoming > 0]`. PowerShell: `(Select-Xml -Path .\supplier.xml -XPath '//item[@incoming > 0]').Node | ForEach-Object sku`. Credit noting that the elements are in `.Node` and that `incoming` is text but XPath converts it for the comparison.

9. The replacement is in double quotes, so PowerShell expands `$3`, `$2` and `$1` as (unset) variables before `-replace` sees them; the replacement becomes `//` and the command prints `//`. Use single quotes: `'$3/$2/$1'`, which prints `14/11/2026`.

10. For example: (1) read both files with `Get-Content -Raw | ConvertFrom-Json`, failing clearly on invalid JSON; (2) flatten each to path/value rows with a recursive function; (3) index each by path in a hashtable and walk the union of paths, classifying each as Added, Removed or Changed by comparing the real values; (4) when emitting a row, replace the value with `***` if the path matches `password` (after the comparison, so changes are still detected), then export to CSV or HTML. Credit comparing before masking.

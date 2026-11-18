# C07-L02 Discovery and the object pipeline: knowledge check answers

1. **b) `Get-Member`.** It lists the type, properties and methods of the objects piped into it. `Get-Help` shows documentation, `Get-Command` finds commands and `Get-Verb` lists approved verbs.

2. **b) ByValue to `-InputObject`.** `Stop-Process` has an `-InputObject` parameter of type `Process[]` that accepts pipeline input by value, so the whole process object binds there. (`-Name` also accepts input by property name, but ByValue is tried first.) (c) is wrong because nothing is parsed from text, and (d) is wrong because the object carries its own ID.

3. `Format-Table` does not return processes; it returns formatting objects (`FormatStartData` and friends) meant for the host to draw columns. `Export-Csv` receives those objects and writes their properties (`ClassId...`, `pageHeaderEntry`), not names and IDs. Write `Get-Process | Select-Object Name, Id | Export-Csv p.csv -NoTypeInformation`. Credit for the rule: format last, and only for display.

4. It prints `bca`, then `abc`. `ConvertFrom-Csv` returns every value as a string, so the first sort compares the **text** `9`, `10` and `100`: character by character, `10` and `100` start with `1`, which sorts before `9`, giving 10, 100, 9, and the names `b`, `c`, `a`. The second sort casts each value to `[int]` inside the script block, so it sorts numerically: 9, 10, 100, names `a`, `b`, `c`.

5. `Import-Csv` produces objects with one property, `Svc`. `Get-Service` accepts the whole object by value for `-Name`, but PowerShell cannot use an object as a service name, so it converts it to text: `@{Svc=Spooler}`, which is how an object with one property displays as a string. No service has that name. Two fixes (any two): (a) `Import-Csv services.csv | Select-Object -ExpandProperty Svc | Get-Service` passes plain strings; (b) `Import-Csv services.csv | Select-Object @{ Name = 'Name'; Expression = { $_.Svc } } | Get-Service` renames the property so ByPropertyName matches; (c) `Import-Csv services.csv | ForEach-Object { Get-Service -Name $_.Svc }`; (d) rename the CSV column to `Name`.

6. ```powershell
   Get-ChildItem logs -Recurse -File | Sort-Object Length -Descending | Select-Object -First 3 -ExpandProperty Name
   Get-ChildItem logs -Recurse -File | Sort-Object Length -Descending | Select-Object -First 3 Name, @{ Name = 'MB'; Expression = { [math]::Round($_.Length / 1MB, 1) } }
   ```
   `-ExpandProperty Name` is what turns objects into plain strings. For the fixture, the first returns `access-2026-11-01.log`, `access-2026-11-02.log` and `worker-2026-11-02.log`. (The MB column shows 0.1, 0 and 0 for the fixture because the files are small; the pattern is the point.)

7. **1104.75.** 42 x 18.50 = 777.00; 6 x 19.00 = 114.00; 15 x 14.25 = 213.75; the sum is 1104.75. Pipeline: `Import-Csv inventory.csv | Where-Object Category -eq 'Beans' | ForEach-Object { [int]$_.Qty * [double]$_.UnitPrice } | Measure-Object -Sum` and read `.Sum` (this returned 1104.75 on the authoring machine). The casts are essential because the CSV values are text.

8. The first version applies `-Filter *.log` inside the file system provider, so objects for non-log files are never created, and then `Where-Object` examines only the logs. The second creates an object for every file, sorts them all, and only then discards most of them. `Sort-Object` must see **all** its input before it can emit the first object, so it holds everything in memory (so does `Group-Object`); `Where-Object` and `Select-Object -First` stream. Rule: filter left, sort after.

9. Say the verb and noun (`Stop`, `Service`). `Get-Command -Verb Stop -Noun Service` finds `Stop-Service`. `Get-Help Stop-Service -Examples` shows usage (run `Update-Help` first if help is missing). Safe first run: `Stop-Service -Name Spooler -WhatIf` prints what would happen and changes nothing. To really do it you need an elevated session, and you should check dependent services first (`Get-Service Spooler -DependentServices`). Credit for `-WhatIf` and for noting that the real run needs administrator rights.

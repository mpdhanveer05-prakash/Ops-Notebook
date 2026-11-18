# C07-L20 Practical assignment hints

**Hint 1 — refusing drive roots.** Use `[System.IO.Path]::GetPathRoot($Path)` and compare it to `$Path.TrimEnd('\','/')`. If they are equal, the path is a drive root; throw before any further code runs. Test this in a Pester `It` block with `{ Remove-BrewTempData -Path 'C:\' -Confirm:$false } | Should -Throw`.

**Hint 2 — reading configuration safely.** Use `$PSBoundParameters.ContainsKey('TempPath')` to decide whether to read the value from config. If the caller passed it, use the caller's value; otherwise call `Get-BrewConfig` and read `.TempDataPath`. Document the precedence in the function's comment-based help.

**Hint 3 — `-WhatIf` test.** Create 10 files older than the retention window with `[System.IO.File]::SetLastWriteTime(path, [DateTime]::UtcNow.AddDays(-15))`. Call `Remove-BrewTempData -WhatIf`. Assert that the 10 files still exist and that `Should -Invoke Start-Sleep` was not called (or simply check the file count). This proves `-WhatIf` gates the deletion.

**Hint 4 — log assertion.** Set `$env:BREWOPS_LOG` to a temporary path before the test call and clear it after. After the call, `Get-Content $env:BREWOPS_LOG` and use `ConvertFrom-Json` on each line; check that at least one line's `corrId` matches `$script:CorrelationId` and that lines for each deleted file appear.

**Hint 5 — idempotence test.** Call `Remove-BrewTempData` twice on a directory with 2 old files. First call: summary line says 2 deleted. Second call: summary line says 0 deletions. Assert that the second log summary has `deletedCount = 0`.

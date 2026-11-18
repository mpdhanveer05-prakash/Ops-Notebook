# C07-L13 Testing with Pester and static analysis: knowledge check answers

1. **b.** Pester 5 executes the file in a discovery phase (to find the blocks) and then runs the tests; a variable set outside `BeforeAll`/`BeforeEach` exists during discovery but is not available when the `It` body runs. Fix: define it in `BeforeAll`.

2. **b) `Should -BeExactly`.** `-Be` compares strings case-insensitively, so `'Brew'` equals `'brew'` there. `-Match` is a case-insensitive regex match by default and `-Contain` is for collections, so neither fails here.

3. Discovery runs the file to find `Describe`/`Context`/`It` blocks, executing code outside the blocks and registering tests without running their bodies. The run phase then executes `BeforeAll`, the `It` bodies and `AfterAll`. `Import-Module` of the module under test (and any helper definitions) belongs in `BeforeAll`, so it exists when the tests run. Credit mentioning that `-ForEach` data is the exception because it must exist during discovery.

4. The function runs in the module's scope, so a mock created in the test's scope is not the command it resolves. Fix: `Mock Invoke-RestMethod { ... } -ModuleName BrewOps`. Assert with `Should -Invoke Invoke-RestMethod -ModuleName BrewOps -Times 1 -Exactly` (add `-ParameterFilter { $Uri -like '*/healthz' }` to check the arguments).

5. In `BeforeAll`/`It`, create two files under `$TestDrive` and set `LastWriteTime` to 3 days and 20 days ago (`(Get-Item $f).LastWriteTime = (Get-Date).AddDays(-20)`). Run the function with `-WhatIf` and assert both files still exist (`Test-Path`). Run it without `-WhatIf` and assert the old file is gone and the recent file remains. Credit using `Join-Path $TestDrive` rather than hard-coded paths.

6. Any four of: hard-coded `\` separators (use `Join-Path`/`Split-Path`); file-name case mismatches (use the exact name and test on Linux); aliases like `ls`/`cat` (use `Get-ChildItem`/`Get-Content`); Windows-only cmdlets like `Get-WmiObject` or `Get-EventLog` (branch on platform or use .NET, e.g. `RuntimeInformation`); `$IsWindows` missing in 5.1 (`$IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop'`); Windows-only environment variables like `COMPUTERNAME` or `USERPROFILE` (use `[Environment]::MachineName`, `$HOME`); CRLF line endings or BOM issues (normalise to LF, specify `-Encoding`).

7. Model answer:

   ```powershell
   # PSScriptAnalyzerSettings.psd1
   @{
       Severity     = @('Error', 'Warning')
       IncludeRules = @('PSAvoidUsingCmdletAliases', 'PSAvoidUsingWriteHost', 'PSUseApprovedVerbs', 'PSUseCompatibleSyntax')
       Rules        = @{ PSUseCompatibleSyntax = @{ Enable = $true; TargetVersions = @('5.1', '7.2') } }
   }
   ```

   ```powershell
   Invoke-ScriptAnalyzer -Path .\BrewOps -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
   ```

8. Model answer:

   ```powershell
   $config = New-PesterConfiguration
   $config.Run.Path               = '.\tests'
   $config.Run.PassThru           = $true
   $config.TestResult.Enabled     = $true
   $config.TestResult.OutputFormat = 'JUnitXml'
   $config.TestResult.OutputPath  = 'results.xml'
   $config.CodeCoverage.Enabled   = $true
   $config.CodeCoverage.Path      = '.\BrewOps\Public'
   $result = Invoke-Pester -Configuration $config
   exit $result.FailedCount
   ```

   Marking: JUnit format, coverage path and a failing exit code (either `Run.Exit = $true` or exiting on `FailedCount`).

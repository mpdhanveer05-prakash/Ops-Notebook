# Pester 5 syntax (Should -Be). On Pester 3.x the lab's check.ps1 runs a converted temporary copy.
# Written to avoid assertions that do not exist in every Pester version; see the lesson.

Describe 'BrewOps module' {
    BeforeAll {
        $repoRoot = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $repoRoot 'src/BrewOps/BrewOps.psd1') -Force
    }

    Context 'Get-BrewConfig' {
        It 'returns defaults when the file does not exist' {
            $c = Get-BrewConfig -Path (Join-Path $TestDrive 'missing.psd1')
            $c.MinFreePercent | Should -Be 10
            $c.KeepDays | Should -Be 14
        }
        It 'lets the file override a default' {
            Set-Content -LiteralPath (Join-Path $TestDrive 'c.psd1') -Value "@{ KeepDays = 30 }"
            (Get-BrewConfig -Path (Join-Path $TestDrive 'c.psd1')).KeepDays | Should -Be 30
        }
    }

    Context 'Get-BrewHealth' {
        It 'reports OK when free space is above the minimum' {
            Mock -ModuleName BrewOps Get-BrewDiskInfo { [pscustomobject]@{ Root = 'X:\'; FreePercent = 40 } }
            (Get-BrewHealth -MinFreePercent 10 | Select-Object -First 1).Status | Should -Be 'OK'
        }
        It 'reports Warning between half the minimum and the minimum' {
            Mock -ModuleName BrewOps Get-BrewDiskInfo { [pscustomobject]@{ Root = 'X:\'; FreePercent = 7 } }
            (Get-BrewHealth -MinFreePercent 10 | Select-Object -First 1).Status | Should -Be 'Warning'
        }
        It 'reports Critical below half the minimum' {
            Mock -ModuleName BrewOps Get-BrewDiskInfo { [pscustomobject]@{ Root = 'X:\'; FreePercent = 2 } }
            (Get-BrewHealth -MinFreePercent 10 | Select-Object -First 1).Status | Should -Be 'Critical'
        }
        It 'uses the configured minimum when none is given' {
            Mock -ModuleName BrewOps Get-BrewDiskInfo { [pscustomobject]@{ Root = 'X:\'; FreePercent = 9 } }
            (Get-BrewHealth | Select-Object -First 1).Status | Should -Be 'Warning'
        }
        It 'adds an Endpoint check when -Url answers 200' {
            Mock -ModuleName BrewOps Get-BrewDiskInfo { [pscustomobject]@{ Root = 'X:\'; FreePercent = 40 } }
            Mock -ModuleName BrewOps Invoke-WebRequest { [pscustomobject]@{ StatusCode = 200 } }
            $r = @(Get-BrewHealth -Url 'http://localhost:3000/healthz')
            $r.Count | Should -Be 2
            $r[1].Check | Should -Be 'Endpoint'
            $r[1].Status | Should -Be 'OK'
        }
        It 'reports Critical, not an exception, when the endpoint never answers' {
            Mock -ModuleName BrewOps Get-BrewDiskInfo { [pscustomobject]@{ Root = 'X:\'; FreePercent = 40 } }
            Mock -ModuleName BrewOps Invoke-WebRequest { throw 'connection refused' }
            Mock -ModuleName BrewOps Start-Sleep { }
            $r = @(Get-BrewHealth -Url 'http://localhost:3000/healthz')
            $r[1].Status | Should -Be 'Critical'
        }
    }

    Context 'Get-BrewDiskInfo (real)' {
        It 'returns a percentage between 0 and 100' {
            $d = InModuleScope BrewOps { Get-BrewDiskInfo }
            ($d.FreePercent -ge 0 -and $d.FreePercent -le 100) | Should -Be $true
        }
    }

    Context 'Invoke-BrewRetry and Write-BrewLog' {
        It 'retries and then succeeds' {
            Mock -ModuleName BrewOps Start-Sleep { }
            $script:calls = 0
            $r = InModuleScope BrewOps { $script:n = 0; Invoke-BrewRetry -MaxAttempts 3 -ScriptBlock { $script:n++; if ($script:n -lt 3) { throw 'flaky' }; 'done' } }
            $r | Should -Be 'done'
        }
        It 'rethrows after the last attempt' {
            Mock -ModuleName BrewOps Start-Sleep { }
            { InModuleScope BrewOps { Invoke-BrewRetry -MaxAttempts 2 -ScriptBlock { throw 'always' } } } | Should -Throw
        }
        It 'writes a JSON line with a correlation ID when BREWOPS_LOG is set' {
            $log = Join-Path $TestDrive 'log.jsonl'
            $env:BREWOPS_LOG = $log
            try { InModuleScope BrewOps { Write-BrewLog -Message 'hello' -Data @{ a = 1 } } } finally { Remove-Item Env:\BREWOPS_LOG }
            $line = (Get-Content -LiteralPath $log -Raw) | ConvertFrom-Json
            $line.message | Should -Be 'hello'
            $line.correlationId.Length | Should -Be 8
        }
    }

    Context 'New-BrewReport' {
        It 'writes a report and summarises the worst status' {
            $items = @(
                [pscustomobject]@{ Check = 'a'; Status = 'OK' },
                [pscustomobject]@{ Check = 'b'; Status = 'Critical' })
            $r = $items | New-BrewReport -OutputDir (Join-Path $TestDrive 'rep')
            $r.Overall | Should -Be 'Critical'
            $r.Path | Should -Exist
            ((Get-Content -LiteralPath $r.Path -Raw) | ConvertFrom-Json).overall | Should -Be 'Critical'
        }
        It 'writes nothing with -WhatIf' {
            $null = [pscustomobject]@{ Check = 'a'; Status = 'OK' } | New-BrewReport -OutputDir (Join-Path $TestDrive 'rep2') -WhatIf
            (Test-Path (Join-Path $TestDrive 'rep2')) | Should -Be $false
        }
    }

    Context 'New-BrewUser' {
        It 'creates a user once and reports AlreadyExists the second time' {
            $dir = Join-Path $TestDrive 'users.json'
            (New-BrewUser -UserName 'ana.silva' -Role barista -DirectoryPath $dir).Status | Should -Be 'Created'
            (New-BrewUser -UserName 'ana.silva' -Role barista -DirectoryPath $dir).Status | Should -Be 'AlreadyExists'
            @((Get-Content -LiteralPath $dir -Raw) | ConvertFrom-Json | ForEach-Object { $_ }).Count | Should -Be 1
        }
        It 'does not create the file with -WhatIf' {
            $dir = Join-Path $TestDrive 'users-whatif.json'
            (New-BrewUser -UserName 'bo.chen' -Role ops -DirectoryPath $dir -WhatIf).Status | Should -Be 'WhatIf'
            (Test-Path $dir) | Should -Be $false
        }
        It 'rejects an invalid user name' {
            { New-BrewUser -UserName 'X' -Role ops -DirectoryPath (Join-Path $TestDrive 'u3.json') } | Should -Throw
        }
        It 'keeps both users when two are added' {
            $dir = Join-Path $TestDrive 'users2.json'
            $null = New-BrewUser -UserName 'cy.park' -Role manager -DirectoryPath $dir
            $null = New-BrewUser -UserName 'di.wu' -Role ops -DirectoryPath $dir
            @((Get-Content -LiteralPath $dir -Raw) | ConvertFrom-Json | ForEach-Object { $_ }).Count | Should -Be 2
        }
    }

    Context 'Remove-BrewTempData' {
        BeforeEach {
            $script:dir = Join-Path $TestDrive ('tmp' + [guid]::NewGuid().ToString('N').Substring(0, 6))
            New-Item -ItemType Directory -Path $script:dir | Out-Null
            Set-Content -LiteralPath (Join-Path $script:dir 'old.log') -Value 'x'
            (Get-Item -LiteralPath (Join-Path $script:dir 'old.log')).LastWriteTime = (Get-Date).AddDays(-40)
            Set-Content -LiteralPath (Join-Path $script:dir 'new.log') -Value 'x'
        }
        It 'removes only old files' {
            $r = @(Remove-BrewTempData -Path $script:dir -OlderThanDays 30)
            $r.Count | Should -Be 1
            $r[0].Status | Should -Be 'Removed'
            (Test-Path (Join-Path $script:dir 'old.log')) | Should -Be $false
            (Test-Path (Join-Path $script:dir 'new.log')) | Should -Be $true
        }
        It 'deletes nothing with -WhatIf' {
            $r = @(Remove-BrewTempData -Path $script:dir -OlderThanDays 30 -WhatIf)
            $r[0].Status | Should -Be 'WouldRemove'
            (Test-Path (Join-Path $script:dir 'old.log')) | Should -Be $true
        }
        It 'refuses a missing folder' {
            { Remove-BrewTempData -Path (Join-Path $TestDrive 'nope') } | Should -Throw
        }
        It 'refuses a drive root' {
            { Remove-BrewTempData -Path ([IO.Path]::GetPathRoot($TestDrive)) } | Should -Throw
        }
    }
}

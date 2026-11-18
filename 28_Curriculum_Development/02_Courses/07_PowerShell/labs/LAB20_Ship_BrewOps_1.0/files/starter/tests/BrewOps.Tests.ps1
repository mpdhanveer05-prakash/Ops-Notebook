# Starter tests: only Get-BrewConfig and Get-BrewHealth are covered. Extend this file (or add files) to reach 70 percent coverage.
# Pester 5 syntax (Should -Be). Use only assertions that exist in Pester 3.x too: Be, BeExactly, Match, Exist, Throw, Not.

Describe 'BrewOps module (starter)' {
    BeforeAll {
        $repoRoot = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $repoRoot 'src/BrewOps/BrewOps.psd1') -Force
    }

    Context 'Get-BrewConfig' {
        It 'returns defaults when the file does not exist' {
            $c = Get-BrewConfig -Path (Join-Path $TestDrive 'missing.psd1')
            $c.MinFreePercent | Should -Be 10
        }
    }

    Context 'Get-BrewHealth' {
        It 'reports OK when free space is above the minimum' {
            Mock -ModuleName BrewOps Get-BrewDiskInfo { [pscustomobject]@{ Root = 'X:\'; FreePercent = 40 } }
            (Get-BrewHealth -MinFreePercent 10 | Select-Object -First 1).Status | Should -Be 'OK'
        }
    }
}

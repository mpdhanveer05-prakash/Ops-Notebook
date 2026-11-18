# Pester 5 tests for BrewOpsPorts (reference solution for C07-LAB13).
BeforeAll {
    $moduleDir = Join-Path (Join-Path $PSScriptRoot '..') 'BrewOpsPorts'
    Import-Module (Join-Path $moduleDir 'BrewOpsPorts.psd1') -Force
}

Describe 'BrewOpsPorts' {
    Context 'Get-BrewLogFiles' {
        It 'lists only .log files' {
            New-Item -ItemType File -Path (Join-Path $TestDrive 'a.log') | Out-Null
            New-Item -ItemType File -Path (Join-Path $TestDrive 'b.log') | Out-Null
            New-Item -ItemType File -Path (Join-Path $TestDrive 'c.txt') | Out-Null
            $names = Get-BrewLogFiles -Directory $TestDrive
            $names | Should -HaveCount 2
            $names | Should -Contain 'a.log'
        }
    }
    Context 'Get-BrewLogErrorCount' {
        It 'counts lines containing ERROR' {
            $log = Join-Path $TestDrive 'orders.log'
            Set-Content -Path $log -Value @('INFO start', 'ERROR db timeout', 'INFO ok', 'ERROR queue full')
            Get-BrewLogErrorCount -Path $log | Should -Be 2
        }
        It 'returns 0 for a clean log' {
            $log = Join-Path $TestDrive 'clean.log'
            Set-Content -Path $log -Value @('INFO start', 'INFO ok')
            Get-BrewLogErrorCount -Path $log | Should -Be 0
        }
    }
    Context 'Get-BrewHostInfo' {
        It 'returns an OS description and a machine name' {
            $info = Get-BrewHostInfo
            $info.OS | Should -Not -BeNullOrEmpty
            $info.Name | Should -Not -BeNullOrEmpty
        }
    }
    Context 'Get-BrewConfigPath' {
        It 'builds the path with the platform separator' {
            $expected = Join-Path (Join-Path 'root' 'config') 'brewops.json'
            Get-BrewConfigPath -Root 'root' | Should -BeExactly $expected
        }
    }
    Context 'Get-BrewFileLabel' {
        It 'slugs the file name' {
            Get-BrewFileLabel -Path (Join-Path 'logs' 'Brew Orders.log') | Should -BeExactly 'brew-orders'
        }
    }
    Context 'Get-BrewDefault' {
        It 'reads a value from the data file' {
            Get-BrewDefault -Name 'ApiPort' | Should -Be 3000
        }
        It 'throws for a missing data file (mocked path)' {
            Mock Get-Content { throw 'boom' } -ModuleName BrewOpsPorts
            { Get-BrewDefault -Name 'ApiPort' } | Should -Throw
            Should -Invoke Get-Content -ModuleName BrewOpsPorts -Times 1 -Exactly
        }
    }
}

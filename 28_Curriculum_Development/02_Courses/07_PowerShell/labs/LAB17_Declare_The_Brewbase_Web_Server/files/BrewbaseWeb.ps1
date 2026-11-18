#Requires -Version 5.1
# DSC 1.1 configuration (Windows PowerShell 5.1): the Brewbase web server.
# Compile (no administrator needed):   . .\BrewbaseWeb.ps1; BrewbaseWeb -OutputPath .\mof
# Apply (elevated, on a Windows Server VM):  Start-DscConfiguration -Path .\mof -Wait -Verbose -Force
Configuration BrewbaseWeb {
    param(
        [string]$SiteRoot = 'C:\inetpub\brewbase',
        [int]$Port = 8080
    )
    Import-DscResource -ModuleName PSDesiredStateConfiguration

    Node 'localhost' {
        WindowsFeature IIS {
            Name   = 'Web-Server'
            Ensure = 'Present'
        }
        File SiteFolder {
            DestinationPath = $SiteRoot
            Type            = 'Directory'
            Ensure          = 'Present'
        }
        File IndexPage {
            DestinationPath = (Join-Path $SiteRoot 'index.html')
            Contents        = '<h1>Brewbase</h1>'
            Ensure          = 'Present'
            DependsOn       = '[File]SiteFolder'
        }
        # The in-box Script resource creates the site and binding using the WebAdministration module.
        Script BrewbaseSite {
            DependsOn  = '[WindowsFeature]IIS', '[File]SiteFolder'
            GetScript  = {
                Import-Module WebAdministration
                $s = Get-Website -Name 'Brewbase' -ErrorAction SilentlyContinue
                @{ Result = $(if ($s) { "$($s.Name) $($s.State)" } else { 'absent' }) }
            }
            TestScript = {
                Import-Module WebAdministration
                $b = Get-WebBinding -Name 'Brewbase' -ErrorAction SilentlyContinue
                [bool]($b -and $b.bindingInformation -eq "*:$($using:Port):")
            }
            SetScript  = {
                Import-Module WebAdministration
                if (Get-Website -Name 'Brewbase' -ErrorAction SilentlyContinue) { Remove-Website -Name 'Brewbase' }
                New-Website -Name 'Brewbase' -Port $using:Port -PhysicalPath $using:SiteRoot | Out-Null
            }
        }
    }
}

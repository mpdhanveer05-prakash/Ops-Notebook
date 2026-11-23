# L20 Knowledge Check — Answers

1. An idempotent script produces the same result whether it is run once or many times. If a resource already exists (e.g. the IIS role is already installed), the script skips that step without throwing an error. This means you can safely re-run the build script after a configuration drift or partial failure, and it will only apply the missing or incorrect settings.

2. `Get-WindowsFeature -Name Web-Server`. Check the `Installed` property: `if (-not (Get-WindowsFeature Web-Server).Installed) { Install-WindowsFeature ... }`. For other resources: `Test-Path` for files/directories, `Get-Service` for services, `Get-WebAppPool` for IIS pools, `Get-NetFirewallRule` for firewall rules.

3. `-WhatIf`. All cmdlets that modify state support `-WhatIf` (they implement ShouldProcess). It prints what the cmdlet would do (e.g. "What if: Performing the operation 'Install-WindowsFeature' on target 'Web-Server'") without making any changes. Use it for a dry run before the first real execution. Pass it through to inner functions: `function Set-Something { param([switch]$WhatIf) cmdlet ... -WhatIf:$WhatIf }`.

4. `Register-ScheduledTask`. Full example: `Register-ScheduledTask -TaskName "BrewInventory-LogArchive" -Action (New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-File C:\Scripts\Archive-IISLogs.ps1") -Trigger (New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At "03:00") -Principal (New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount)`.

5. An imperative build script describes the steps to reach the desired state: "install IIS, create directory, create app pool." A DSC configuration describes the desired end state declaratively: "IIS should be Present, the directory should Exist, the service should be Stopped." DSC resources handle the checking and applying internally. DSC supports continuous enforcement (`Test-DscConfiguration` to audit drift, `Start-DscConfiguration -Force` to re-apply). For one-time builds, a well-written imperative script is simpler; for continuous drift detection, DSC adds value.

6. `Start-Transcript -Path "C:\Logs\build.log"`. This records all subsequent commands and their output to the file. Stop recording with `Stop-Transcript`. Use in build scripts at the top to create an auditable log. The transcript includes timestamps, PowerShell version, and the script's output. To append to an existing log: `Start-Transcript -Path "C:\Logs\build.log" -Append`.

7. `Node`. In a DSC configuration block: `Node "APP01" { ... }` or `Node $ComputerName { ... }`. The Node block contains all DSC resources that apply to that computer. When you compile the configuration, one MOF file is generated per Node block. The MOF is named `<NodeName>.mof` and placed in the output directory.

8. `Start-DscConfiguration -Path "C:\DSC\BrewAppServer" -Wait -Verbose -Force`. The `-Path` is the directory containing the MOF files. `-Wait` blocks the shell until the configuration is applied (without it, the job runs in the background). `-Verbose` shows each resource being applied. `-Force` applies even if the configuration was previously applied. After applying, audit drift: `Test-DscConfiguration -Path "C:\DSC\BrewAppServer"` returns True if everything matches, False if any resource has drifted.

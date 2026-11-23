# L18 Knowledge Check — Answers

1. LTSC: Long-Term Servicing Channel. Windows Server 2025 LTSC has a 10-year support lifecycle: 5 years of mainstream support (security + non-security fixes, new features) followed by 5 years of extended support (security fixes only). End-of-support date for Windows Server 2025: October 2034. LTSC releases do not receive regular feature updates between major versions.

2. A cumulative update (CU) contains all security and quality fixes from previous updates for that product. Each monthly CU supersedes all earlier CUs. This means: to fully patch a fresh Windows Server installation, you only need to install the latest CU — not all previous CUs in sequence. This simplifies patching scripts and reduces the time and risk of update application, especially when building new servers from an older ISO.

3. The PSWindowsUpdate module. It is a community module available on the PowerShell Gallery. Install: `Install-Module -Name PSWindowsUpdate -Force`. Key cmdlets: `Get-WindowsUpdate` (list available), `Install-WindowsUpdate` (download and install), `Get-WUHistory` (view update history), `Get-WUInstalledUpdate` (list installed updates).

4. `Get-WindowsUpdate`. Lists all available updates including KB numbers, titles, sizes, and whether a reboot is required. Add `-Category Security` to filter for security updates only. Add `-KBArticleID KB5034439` to check for a specific KB.

5. `Get-HotFix` or `Get-CimInstance -ClassName Win32_QuickFixEngineering`. `Get-HotFix` returns installed patches with HotFixID, InstalledOn, and InstalledBy. For remote machines: `Get-HotFix -ComputerName APP01` or via remoting. Sort by install date: `Get-HotFix | Sort-Object InstalledOn -Descending`.

6. Quality update deferral creates a delay between when Microsoft releases a cumulative update and when it is offered to your servers. During the deferral period, you can install the update on dev/test servers, verify no regressions, then let it apply to production after the deferral expires. For example, a 7-day deferral means production servers receive the Patch Tuesday update on the following Tuesday, giving a week of post-release soak time.

7. `Win32_QuickFixEngineering`. Query: `Get-CimInstance -ClassName Win32_QuickFixEngineering | Select-Object HotFixID, InstalledOn, InstalledBy`. Each row is one installed hotfix/update. For fleet audit: `Invoke-Command -ComputerName $servers -ScriptBlock { Get-CimInstance Win32_QuickFixEngineering | Sort-Object InstalledOn -Descending | Select-Object -First 1 }`.

8. Check the registry key `HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired` — if it exists, a reboot is pending. With PSWindowsUpdate: `Get-WURebootStatus`. With `Test-Path`: `Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired"`. For remote fleet check: `Invoke-Command -ComputerName $servers -ScriptBlock { Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired" }`.

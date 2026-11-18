# C07-L01 Two PowerShells and a cross-platform setup: knowledge check answers

1. **c) It ships with Windows and receives security fixes but no new features.** (a) is wrong because it is Windows only, (b) because it runs on the .NET Framework, and (d) because 5.1 is the Desktop edition; PowerShell 7 is the Core edition.

2. **c) It stays, side by side, and keeps running Windows PowerShell 5.1.** PowerShell 7 installs its own `pwsh` program in its own folder. Nothing that calls `powershell.exe` changes.

3. The statement mixes up installing and switching. Scheduled tasks run whatever command line they contain, and most existing tasks call `powershell.exe`, which is Windows PowerShell 5.1 whatever else is installed. To check, open the task's action (Task Scheduler, or `Get-ScheduledTask -TaskName <name> | Select-Object -ExpandProperty Actions`) and read the `Execute` and `Arguments` values, or make the script write `$PSVersionTable.PSVersion` to its log. To move a task you change the action to `pwsh -File <script>` and test it. Credit also noting that PowerShell 7 does not replace 5.1.

4. In Windows PowerShell 5.1 build 5.1.26100.9711:
   - `Desktop`
   - `False` (the major version is 5)
   - `False` (version 5.1 is lower than 10.0 when compared as versions)
   - `True`, because the operands are **text**: text comparison goes character by character and `'5'` sorts after `'1'`, so the text `5.1...` is "greater" than `10.0`. This is the trap: always cast to `[version]`, or compare `.Major` as a number.

5. Installing PowerShell 7 does not help because `Get-WmiObject` queries Windows management classes (`Win32_OperatingSystem`) that do not exist on Linux; and PowerShell 7 does not contain `Get-WmiObject` anyway. The fix: put the Windows-only code behind a platform check, use `Get-CimInstance -ClassName Win32_OperatingSystem` on Windows (it works in 5.1 and 7), and on other platforms read `[System.Runtime.InteropServices.RuntimeInformation]::OSDescription` (or `/etc/os-release`). One line for clearer failure: `#Requires -Version 7.0` at the top of the script so an old host stops at once, and a platform guard such as `if (-not $IsWindows) { ... }` with a message. Note that `$IsWindows` is not defined in 5.1; use `$PSVersionTable.PSEdition -eq 'Desktop'` as well.

6. Use `Import-Module <name> -UseWindowsPowerShell` (Windows only). PowerShell 7 starts a hidden Windows PowerShell 5.1 process, loads the module there, and creates proxy commands in your session that send each call to that process, similar to remoting. Limitation: results come back **deserialised**, so they have the properties but not the methods, and the calls are slower than in-process ones. Credit also: some modules cannot be used at all, and the layer is a bridge, not a design.

7. 10 November to 16 November is **6 days** ago. In the next two weeks: find every place the old line is pinned (images, build agents, scheduled tasks, runbooks), test the scripts on the current LTS release, upgrade in a controlled order (non-production first), record the new exact version, and set a reminder for the next LTS end date. A good answer says to test before switching, not just to install.

8. ```powershell
   if (-not (Test-Path -LiteralPath $PROFILE)) { New-Item -ItemType File -Path $PROFILE -Force | Out-Null }
   code $PROFILE
   ```
   The guard is needed because `New-Item -Force` on an existing file empties it, which would erase a profile you already have. `-Force` is there to create missing folders in the path.

9. Windows PowerShell 5.1 and PowerShell 7 have separate profile files in separate folders (`Documents\WindowsPowerShell` for 5.1, `Documents\PowerShell` for 7 on Windows). The 7 profile is not read by `powershell.exe`. Print `$PROFILE` in the shell you actually use (in `powershell.exe`, then in `pwsh`) to see the two paths, and put the change in the right file (or in both).

# L18 Knowledge Check — Hints

1. LTSC is the abbreviation for the channel type. It is the opposite of "frequent updates." The lifecycle has two phases: mainstream and extended. Each is 5 years.

2. "Cumulative" means each update includes all the previous ones. What does this mean for the number of updates you need to install on a fresh server?

3. The module name combines the Windows tool name and "Update." It is available on the PowerShell Gallery.

4. The cmdlet starts with Get- and ends with the Windows tool name. It lists what is available, not what is installed.

5. This classic PowerShell cmdlet has "Fix" in its name, suggesting patches/fixes. The equivalent CIM class has "QuickFix" and "Engineering" in its name.

6. A deferral creates a window between release and installation. What can you do during that window before the update reaches production?

7. The WMI/CIM class name contains "QuickFix" and "Engineering" — these are the Windows terms for patches.

8. When an update requires a reboot, Windows marks a specific registry path. The path is under WindowsUpdate → Auto Update. What specific key marks a pending reboot?

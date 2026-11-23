# L01 Knowledge Check — Solutions

These solutions expand on the answers with the reasoning expected in an exam or interview setting.

1. **Kernel mode and user mode.** Kernel mode runs with unrestricted CPU access; a faulty driver that causes a bugcheck (BSOD) in kernel mode halts the entire machine. User-mode processes are isolated — a crash in one process (say, a misbehaving application) is caught by the OS, the process is terminated, and other processes continue.

2. **Automatic, Automatic (Delayed Start), Manual, Disabled.** Automatic starts at boot during the SCM initialisation phase. Delayed Start fires 60–120 seconds later to avoid congesting boot. Manual starts only when triggered by another service or by an administrator. Disabled prevents the service from starting at all.

3. **Standard: 2 VM licences per server; Datacenter: unlimited VMs.** Both editions are identical in terms of Windows Server features. The only differences are VM rights, Storage Spaces Direct availability, and price. Choose Datacenter for hypervisors running many VMs; Standard for dedicated physical roles.

4. **Server Core removes the Windows graphical shell** (Explorer, Task Manager GUI, most control panels). Without the shell there is less code loaded, fewer listening ports, a smaller set of installed components to patch, and no GUI attack surface. Domain controllers are accessed remotely (PowerShell remoting, RSAT, WAC) so the GUI is unnecessary.

5. **LTSC = 5 years mainstream + 5 years extended = 10 years total.** During mainstream support Microsoft adds features and fixes bugs. During extended support only security updates are released. After extended support ends, no patches of any kind are issued and running the OS violates most security and compliance frameworks.

6. **`Get-WindowsFeature | Where-Object Installed -eq $true`** The pipeline filter selects only features and role services that are currently installed. Without the filter, the cmdlet lists all available features whether installed or not.

7. **`slmgr /dlv`** prints the licence type, channel, partial product key, and — for evaluation licences — the remaining evaluation period in days. Use it to confirm how many days remain before the evaluation expires and the server begins periodic shutdowns.

8. **HKLM stores hardware, service, and system-wide application settings.** HKCU stores preferences for the currently logged-on user. A registry path like `HKLM:\SYSTEM\CurrentControlSet\Services\` contains every service's configuration. `HKCU:\Software\Microsoft\Windows\CurrentVersion\Run` contains per-user autorun entries.

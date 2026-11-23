# L01 Knowledge Check — Answers

1. **What two modes does Windows separate code execution into, and which one can crash the system?**
   Kernel mode and user mode. A crash in kernel mode (e.g. a driver bug) causes a blue screen (bugcheck). A crash in user mode affects only that process; the kernel and other processes survive.

2. **Name three startup types available to a Windows service.**
   Automatic (starts at boot), Automatic (Delayed Start) (starts shortly after boot to reduce boot time contention), Manual (starts on demand or when another service requires it), and Disabled (cannot be started). Any three of these four qualify.

3. **What is the difference between Windows Server Standard and Datacenter editions?**
   Standard includes licences for two Hyper-V virtual machines. Datacenter allows unlimited Hyper-V VMs on the licensed host and adds Storage Spaces Direct and other hyperscale features. Both are licensed per physical core plus a CAL per connecting user or device.

4. **What does "Server Core" mean and why is it preferred for domain controllers?**
   Server Core is a Windows Server installation option with no desktop shell (no Explorer, no Start menu). It is preferred for domain controllers because it has a smaller attack surface, fewer services listening for network connections, a reduced patch footprint, and faster restarts.

5. **What does the Long-Term Servicing Channel (LTSC) mean for support lifecycle?**
   LTSC releases receive five years of mainstream support (new features, bug fixes, security updates) followed by five years of extended support (security updates only). After the extended support end date, the product receives no security patches and must not be used in production.

6. **Which PowerShell cmdlet lists all installed Windows Server roles?**
   `Get-WindowsFeature | Where-Object Installed -eq $true` lists all installed features including roles and role services.

7. **What command verifies the remaining evaluation days on a Windows Server installation?**
   `slmgr /dlv` run from an elevated command prompt shows the licence type, edition, and evaluation expiry date.

8. **Name two registry hives and describe what each stores.**
   HKEY_LOCAL_MACHINE (HKLM) stores system-wide settings including hardware configuration, installed software, and service parameters. HKEY_CURRENT_USER (HKCU) stores per-user settings for the currently logged-on user, such as desktop preferences and per-user application settings.

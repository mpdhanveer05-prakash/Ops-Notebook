# L01 Knowledge Check — Hints

1. Think about which layer handles hardware directly and what happens when it fails catastrophically.

2. Open Services.msc on any Windows machine and right-click a service. Look at the Startup type dropdown.

3. The difference comes down to how many Hyper-V VMs each licence covers on the host.

4. "Core" refers to removing the graphical shell. Think about what that removes from an attacker's perspective.

5. LTSC gives two support phases. Count five years from the release date twice.

6. The Get-WindowsFeature cmdlet is the PowerShell equivalent of the Server Manager roles and features view.

7. `slmgr` is the Software Licence Manager. The `/dlv` switch displays the licence details.

8. The two most important hives are the machine-wide one and the per-user one. Their abbreviations give away their scope: HKLM (Local Machine) and HKCU (Current User).

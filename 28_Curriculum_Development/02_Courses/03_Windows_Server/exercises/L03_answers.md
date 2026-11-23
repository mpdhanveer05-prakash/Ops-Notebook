# L03 Knowledge Check — Answers

1. **What transport protocol does Windows Admin Center use to reach Server Core machines?**
   WinRM (Windows Remote Management) using WS-Management over HTTP port 5985 or HTTPS port 5986. WAC acts as a gateway: the browser connects to WAC over HTTPS, and WAC connects to the target server over WinRM.

2. **How do you install RSAT tools on Windows 11?**
   Via Settings → System → Optional features → Add an optional feature (search for "RSAT"), or with PowerShell: `Add-WindowsCapability -Online -Name "Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0"`. Each RSAT component is a separate optional feature.

3. **What PowerShell cmdlet installs a Windows role or feature on a remote server?**
   `Install-WindowsFeature -Name <feature> -ComputerName <server> -IncludeManagementTools`

4. **What is the difference between Server Manager and Windows Admin Center?**
   Server Manager is a traditional Windows desktop application, installed with RSAT, that shows a dashboard for multiple servers. Windows Admin Center is a web application running as an HTTPS service; it is accessed from any browser and offers extensible role-specific management tools. WAC is the actively developed replacement; Server Manager is in maintenance mode.

5. **What does "Features on Demand" mean in the context of RSAT?**
   Features on Demand are optional Windows capabilities not installed by default but available from Windows Update or a local source. RSAT components are delivered as Features on Demand: you install only the tools you need (AD, DNS, DHCP, etc.) rather than a monolithic package.

6. **What command verifies which RSAT features are currently installed on Windows 11?**
   `Get-WindowsCapability -Online -Name RSAT* | Where-Object State -eq Installed`

7. **Why is WAC installed on APP01 (Desktop Experience) rather than on a Server Core machine?**
   WAC can run on Server Core as a service, but the installation wizard and certificate management are easier on a Desktop Experience server. In the lab, APP01 is the designated management server; installing WAC there follows the best practice of separating the management plane from the managed servers (the DCs).

8. **What port does WinRM use for HTTP transport by default?**
   Port 5985. HTTPS transport uses port 5986. In a domain environment, WinRM in a domain uses Kerberos authentication; outside a domain, NTLM or certificate authentication is used.
